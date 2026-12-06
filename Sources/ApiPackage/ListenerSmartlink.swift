//
//  SLListener.swift
//  ApiExplorer
//
//  Created by Douglas Adams on 2/2/25.
//

import CoreFoundation
import Foundation
import SwiftUI

import Network

/// Extracts the expiration and picture claims used by the listener.
///
/// Parsing requires three dot-separated parts and JSON objects in the first
/// two Base64URL-decoded parts. The signature part is not verified. Expiration
/// accepts a numeric claim or a numeric string; missing, nonnumeric, and
/// Boolean values are treated as absent.
private struct SmartlinkTokenClaims {
  let expiration: TimeInterval?
  let picture: String?

  /// Parses a token's header and claims, returning nil for malformed input.
  init?(_ token: String) {
    let parts = token.components(separatedBy: ".")
    guard parts.count == 3,
          Self.jsonObject(parts[0]) != nil,
          let claims = Self.jsonObject(parts[1]) else { return nil }

    if let value = claims["exp"] as? String {
      expiration = TimeInterval(value)
    } else if let value = claims["exp"] as? NSNumber,
              CFGetTypeID(value) != CFBooleanGetTypeID() {
      expiration = value.doubleValue
    } else {
      expiration = nil
    }
    picture = claims["picture"] as? String
  }

  /// Whether a parsed expiration is at or before the current time.
  ///
  /// A missing or unparseable expiration is treated as unexpired.
  var expired: Bool {
    guard let expiration else { return false }
    return expiration <= Date().timeIntervalSince1970
  }

  /// Decodes one Base64URL component as a JSON object.
  ///
  /// Padding is added as needed, and the underlying Base64 decoder ignores
  /// unknown characters.
  private static func jsonObject(_ part: String) -> [String: Any]? {
    var base64 = part.replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    let padding = (4 - base64.utf8.count % 4) % 4
    base64 += String(repeating: "=", count: padding)
    guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
          let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
    return json as? [String: Any]
  }
}

/// Authentication endpoints and request parameters used for SmartLink tokens.
///
/// These values configure token requests; the listener's SmartLink service
/// host and port are configured separately in the listener.
public struct SmartlinkAuthConfig: Sendable {
  /// Authentication-domain URL.
  public let domain: URL
  /// Client identifier sent in token requests.
  public let clientId: String
  /// Endpoint used for username and password authentication.
  public let authenticateURL: URL
  /// Endpoint used for refresh-token exchange.
  public let delegationURL: URL
  /// Authentication connection name sent in credential requests.
  public let connection: String
  /// Device identifier sent in credential requests.
  public let device: String
  /// Scope requested by authentication and refresh requests.
  public let scope: String

  /// Built-in SmartLink authentication configuration.
  public static let production = SmartlinkAuthConfig(
    domain: URL(string: "https://frtest.auth0.com/")!,
    clientId: "4Y9fEIIsVYyQo5u6jr7yBWc4lV5ugC2m",
    authenticateURL: URL(string: "https://frtest.auth0.com/oauth/ro")!,
    delegationURL: URL(string: "https://frtest.auth0.com/delegation")!,
    connection: "Username-Password-Authentication",
    device: "any",
    scope: "openid offline_access email picture"
  )
}

/// SmartLink connection and validation error values.
public enum ListenerError: String, Error {
  /// A connect-ready response lacked the information needed for a WAN handle.
  case wanConnect = "WanConnect Failed"
  /// WAN validation failed.
  case wanValidation = "WanValidation Failed"
}

/// Authenticates with SmartLink and manages its TLS service connection.
///
/// Obtain tokens with ``requestTokens(_:_:)`` or
/// ``requestIdToken(refreshToken:)``, then initiate the service connection
/// with ``connect(_:)``. Once TLS is ready, the listener registers the
/// application, starts a periodic ping, and reads newline-delimited ASCII
/// messages. Radio-list messages are forwarded to the associated ``ApiModel``,
/// and test results update that model's SmartLink test result.
///
/// The listener is main-actor isolated. Network callbacks schedule their
/// processing on the main actor. ``stop()`` cancels the connection and ping
/// timer, but does not resolve a pending radio-connect continuation.
@MainActor
public final class ListenerSmartlink: NSObject, ObservableObject {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  /// Creates a listener without starting authentication or a connection.
  ///
  /// - Parameters:
  ///   - apiModel: Model that receives radio discovery information and test
  ///     results.
  ///   - authConfig: Endpoints and parameters for token requests.
  ///   - timeout: Service-connection timeout in seconds. Token requests use
  ///     the URL session's own configuration.
  public init(_ apiModel: ApiModel, authConfig: SmartlinkAuthConfig = .production, timeout: Double = 5.0) {
    _apiModel = apiModel
    _authConfig = authConfig

    super.init()

    _appName = (Bundle.main.infoDictionary?["CFBundleName"] as? String) ?? "ApiPackage"
    _timeout = timeout

  }

  // ----------------------------------------------------------------------------
  // MARK: - Public methods

  //  public func start(_ tokens: Tokens) async -> Tokens? {
  //      return connect(tokens)
  //  }

  //  public func start(refreshToken: String) async -> Tokens? {
  //    if let idToken = await requestIdToken(refreshToken: refreshToken) {
  //      apiLog(.debug, "Smartlink Listener: IdToken obtained from refresh token")
  //      return connect(using: Tokens(idToken, refreshToken))
  //    }
  //    apiLog(.debug, "Smartlink Listener: Failed to obtain IdToken from refresh token")
  //    return nil
  //  }

  // Start listening given a User / Pwd
  // - Parameters:
  //   - user:           user value
  //   - pwd:            user password
  //  func start(_ user: String, _ pwd: String) async -> Tokens? {
  //    if let tokens = await requestTokens(user: user, pwd: pwd) {
  //      apiLog(.debug, "Smartlink Listener: IdToken obtained from login credentials")
  //      return connect(using: tokens)
  //    }
  //    apiLog(.debug, "Smartlink Listener: Failed to obtain IdToken from login credentials")
  //    return nil
  //  }

  /// Cancels the SmartLink service connection and stops periodic pings.
  ///
  /// Buffered input is discarded and the state becomes disconnected. This
  /// method does not wait for cancellation to finish or resume a pending
  /// ``smartlinkConnect(for:holePunchPort:)`` request.
  public func stop() {
    _state = .stopping
    _pingTimer?.cancel()
    _pingTimer = nil
    _tcpSocket?.cancel()
    _tcpSocket = nil
    _receiveBuffer.removeAll()
    apiLog(.debug, "Smartlink Listener: STOPPED")
    _state = .disconnected
  }

  /// Requests a SmartLink connection to a radio and waits for its WAN handle.
  ///
  /// This sends an application-connect command and suspends until a
  /// connect-ready message supplies a handle and serial, or reports missing
  /// fields. The listener stores only one pending continuation: a concurrent
  /// request replaces it. There is no timeout here, and stopping or losing the
  /// service connection does not resume the pending request.
  ///
  /// - Parameters:
  ///   - serial: Radio serial number.
  ///   - holePunchPort: Negotiated hole-punch port sent with the request.
  /// - Returns: The WAN handle reported by the service.
  /// - Throws: ``ListenerError/wanConnect`` if the connect-ready message
  ///   does not provide the required values.
  public func smartlinkConnect(for serial: String, holePunchPort: Int) async throws -> String {

    return try await withCheckedThrowingContinuation { continuation in
      _awaitWanHandle = continuation
      apiLog(.debug, "Smartlink Listener: Connect sent to serial <\(serial)>")
      // send a command to SmartLink to request a connection to the specified Radio
      sendTlsCommand("application connect serial=\(serial) hole_punch_port=\(holePunchPort)")
    }
  }

  /// Sends a request to disconnect users from a SmartLink radio.
  ///
  /// The command is sent asynchronously and no reply is awaited.
  ///
  /// - Parameter serial: Radio serial number.
  public func smartlinkDisconnect(for serial: String) {
    apiLog(.debug, "Smartlink Listener: Disconnect sent to serial <\(serial)>")
    // send a command to SmartLink to request disconnection from the specified Radio
    sendTlsCommand("application disconnect_users serial=\(serial)")
  }

  /// Sends a request to disconnect one client from a SmartLink radio.
  ///
  /// The command is sent asynchronously and no reply is awaited.
  ///
  /// - Parameters:
  ///   - serial: Radio serial number.
  ///   - handle: Client handle included in the command as hexadecimal text.
  public func smartlinkDisconnectClient(for serial: String, handle: UInt32) {
    apiLog(.debug, "Smartlink Listener: Disconnect sent to serial <\(serial)> handle <\(handle.hex)>")
    // send a command to SmartLink to request disconnection from the specified Radio
    sendTlsCommand("application disconnect_users serial=\(serial) handle=\(handle.hex)")
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private methods

  /// Initiates an IPv4 TLS connection to the SmartLink service.
  ///
  /// Any prior connection is cancelled and buffered input is cleared. When
  /// the new connection becomes ready, the listener starts pinging, sends an
  /// application-registration command using the supplied ID token, and begins
  /// reading messages. A still-connecting connection is stopped after the
  /// configured timeout; later failures are logged and stop the listener.
  ///
  /// - Parameter tokens: Tokens whose ID token is used for registration.
  /// - Returns: Whether connection initiation was scheduled. A true result
  ///   does not mean TLS or application registration has succeeded.
  public func connect(_ tokens: Tokens) -> Bool {
    _currentTokens = tokens
    _state = .connecting
    _tcpSocket?.cancel()
    _receiveBuffer.removeAll()
    guard let port = NWEndpoint.Port(rawValue: kSmartlinkPort) else { return false }
    let parameters = NWParameters.tls
    (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
    let connection = NWConnection(host: NWEndpoint.Host(kSmartlinkHost), port: port, using: parameters)
    _tcpSocket = connection
    connection.stateUpdateHandler = { [weak self, weak connection] state in
      Task { @MainActor [weak self, weak connection] in
        guard let self, let connection, self._tcpSocket === connection else { return }
        switch state {
        case .ready:
          self._state = .ready
          self.startPinging()
          if let appName = self._appName, let token = self._currentTokens?.idToken {
            self.sendTlsCommand("application register name=\(appName) platform=\(self.kPlatform) token=\(token)")
          }
          self.readData()
        case .failed(let error):
          apiLog(.error, "Smartlink Listener: connection failed: \(error)")
          self.stop()
        case .cancelled:
          self._state = .disconnected
        default:
          break
        }
      }
    }
    connection.start(queue: _socketQ)
    let timeout = _timeout
    Task { @MainActor [weak self, weak connection] in
      try? await Task.sleep(for: .seconds(timeout))
      guard let self, let connection, self._tcpSocket === connection, self._state == .connecting else { return }
      apiLog(.error, "Smartlink Listener: connection timed out")
      self.stop()
    }
    return true
  }

  /// Receives chunks from the current connection and dispatches complete lines.
  ///
  /// Partial lines remain buffered across receives. Complete ASCII lines are
  /// parsed on the main actor; non-ASCII lines are discarded. Completion or
  /// an error stops the listener, and callbacks from replaced connections are
  /// ignored.
  private func readData() {
    guard let connection = _tcpSocket else { return }
    connection.receive(
      minimumIncompleteLength: 1, maximumLength: 65536
    ) { [weak self, weak connection] data, _, complete, error in
      Task { @MainActor [weak self, weak connection] in
        guard let self, let connection, self._tcpSocket === connection else { return }
        if let data {
          self._receiveBuffer.append(data)
          while let end = self._receiveBuffer.firstIndex(of: 10) {
            let line = self._receiveBuffer.prefix(through: end)
            if let message = String(data: line, encoding: .ascii) {
              self.parseVitaPayload(message)
            }
            self._receiveBuffer.removeSubrange(...end)
          }
        }
        if complete || error != nil {
          if let error { apiLog(.error, "Smartlink Listener: receive failed: \(error)") }
          self.stop()
        } else {
          self.readData()
        }
      }
    }
  }

  /// Requests a SmartLink connectivity test for a radio.
  ///
  /// Results are processed asynchronously and stored in the API model.
  ///
  /// - Parameter serialNumber: Serial number of the radio to test.
  public func sendSmartlinkTest(for serialNumber: String) {
    // insure that the WanServer is connected to SmartLink
    apiLog(.info, "Smartlink Listener:, smartLink test initiated to serial <\(serialNumber)>")

    // send a command to SmartLink to test the connection for the specified Radio
    sendTlsCommand("application test_connection serial=\(serialNumber)", timeout: _timeout)
  }

  /// Sends a UTF-8 command terminated by a newline on the current connection.
  ///
  /// A non-ready state produces a warning but does not prevent a send if a
  /// connection exists. Send errors are logged asynchronously. The `timeout`
  /// and `tag` parameters are currently not used by the implementation.
  ///
  /// - Parameters:
  ///   - cmd: Command text without its newline.
  ///   - timeout: Currently unused timeout argument.
  ///   - tag: Currently unused command tag.
  private func sendTlsCommand(_ cmd: String, timeout: TimeInterval = 5.0, tag: Int = 1) {
    if _state != .ready {
      apiLog(.warning, "Smartlink Listener: sending TLS command while state=\(_state)")
    }
    // send the specified command to the SmartLink server using TLS
    let command = cmd + "\n"
    _tcpSocket?.send(content: Data(command.utf8), completion: .contentProcessed { error in
      if let error { apiLog(.error, "Smartlink Listener: send failed: \(error)") }
    })
  }

  /// Starts a ten-second repeating timer that schedules pings on the main actor.
  ///
  /// If a timer already exists, this method leaves it unchanged.
  private func startPinging() {
    if _pingTimer != nil { return }
    // create the timer's dispatch source
    _pingTimer = DispatchSource.makeTimerSource(queue: .main)

    // Setup the timer
    _pingTimer?.schedule(deadline: .now() + .seconds(10), repeating: .seconds(10))

    // set the event handler
    _pingTimer?.setEventHandler { [weak self] in
      self?.sendTlsCommand("ping from client", timeout: -1)
    }
    // start the timer
    _pingTimer?.resume()
    apiLog(.debug, "Smartlink Listener: STARTED pinging")
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties

  private enum ConnectionState { case disconnected, connecting, tlsSecuring, ready, stopping }

  private var _authConfig: SmartlinkAuthConfig
  private var _state: ConnectionState = .disconnected

  private var _appName: String?
  private var _awaitWanHandle: CheckedContinuation<String, Error>?
  private var _callsign: String?
  private var _currentTokens: Tokens?
  private var _domain: String?
  private var _firstName: String?
  private var _host: String?
  private var _lastName: String?
  private let _apiModel: ApiModel!
  private var _pingTimer: DispatchSourceTimer?
  private var _platform: String?
  private var _previousIdToken: IdToken?
  private var _publicIp: String?
  private var _pwd: String?
  private var _serial: String?
  private var _smartlinkImage: Image?
  private let _socketQ = DispatchQueue(label: "WanListener.socketQ")
  private var _tcpSocket: NWConnection?
  private var _receiveBuffer = Data()
  private var _timeout = 0.0                // seconds
  private var _user: String?
  private var wanHandle: String?

  private let kSmartlinkHost = "smartlink.flexradio.com"
  private let kSmartlinkPort: UInt16 = 443
  private let kPlatform = "macOS"

  private let kApplicationJson    = "application/json"
  private let kHttpHeaderField    = "content-type"
  private let kHttpPost           = "POST"
  private let kGrantType          = "password"
  private let kGrantTypeRefresh   = "urn:ietf:params:oauth:grant-type:jwt-bearer"

  private let kKeyClientId        = "client_id"       // dictionary keys
  private let kKeyConnection      = "connection"
  private let kKeyDevice          = "device"
  private let kKeyGrantType       = "grant_type"
  private let kKeyIdToken         = "id_token"
  private let kKeyPassword        = "password"
  private let kKeyRefreshToken    = "refresh_token"
  private let kKeyScope           = "scope"
  private let kKeyTarget          = "target"
  private let kKeyUserName        = "username"

  private let kDefaultPicture     = "person.fill"
}

// ----------------------------------------------------------------------------
// MARK: - ListenerSmartlink extension - Smartlink authentication

extension ListenerSmartlink {

  private struct TokenResponse: Decodable {
    let idToken: String?
    let refreshToken: String?

    // swiftlint:disable:next nesting
    enum CodingKeys: String, CodingKey {
      case idToken = "id_token"
      case refreshToken = "refresh_token"
    }
  }

  private struct TokenHTTPError: Error {
    let statusCode: Int
  }

  /// Requests an ID token and refresh token using a username and password.
  ///
  /// The configured authentication endpoint receives a JSON POST. A result is
  /// returned only when it includes both a refresh token and an ID token that
  /// passes ``isValid(_:)``. A valid ID token also triggers an asynchronous
  /// picture update, even if the response lacks a refresh token. Request,
  /// decoding, and response errors are logged and return nil.
  ///
  /// - Parameters:
  ///   - user: Account username.
  ///   - password: Account password.
  /// - Returns: The token pair, or nil if it could not be obtained.
  public func requestTokens(_ user: String, _ password: String) async -> Tokens? {
    let url = _authConfig.authenticateURL
    // build the request
    var request = URLRequest(url: url)
    request.httpMethod = kHttpPost
    request.addValue(kApplicationJson, forHTTPHeaderField: kHttpHeaderField)

    // add the body data & perform the request
    if let data = createTokensBodyData(user: user, password: password) {
      request.httpBody = data

      do {
        let result: TokenResponse = try await performRequest(request)
        if let id = result.idToken, isValid(id) {
          updateClaims(from: id)
          if let refresh = result.refreshToken {
            return Tokens(id, refresh)
          }
        }
        return nil
      } catch {
        apiLog(.error, "Smartlink Listener: Token request failed <\(error)>")
        return nil
      }
    }
    // invalid Id Token or request failure
    return nil
  }

  /// Exchanges a refresh token for an ID token and retains any rotated refresh token.
  public func refreshTokens(_ refreshToken: String) async -> Tokens? {
    var request = URLRequest(url: _authConfig.delegationURL)
    request.httpMethod = kHttpPost
    request.addValue(kApplicationJson, forHTTPHeaderField: kHttpHeaderField)
    guard let data = createRefreshTokenBodyData(for: refreshToken) else { return nil }
    request.httpBody = data
    do {
      let result: TokenResponse = try await performRequest(request)
      guard let id = result.idToken else {
        apiLog(.info, "Smartlink Listener: Refresh response did not contain an ID token")
        return nil
      }
      guard isValid(id) else {
        apiLog(.info, "Smartlink Listener: Refresh response contained an invalid or expired ID token")
        return nil
      }
      updateClaims(from: id)
      return Tokens(id, result.refreshToken ?? refreshToken)
    } catch let error as TokenHTTPError {
      apiLog(.info, "Smartlink Listener: IdToken refresh failed with HTTP status <\(error.statusCode)>")
      return nil
    } catch {
      apiLog(.info, "Smartlink Listener: IdToken refresh failed <\(error.localizedDescription)>")
      return nil
    }
  }

  /// Requests an ID token using a refresh token.
  public func requestIdToken(refreshToken: String) async -> IdToken? {
    await refreshTokens(refreshToken)?.idToken
  }

  /// Checks whether an ID token can be parsed and is not expired.
  ///
  /// This is an expiration and format check only: it does not verify the
  /// signature, issuer, audience, or other claims. A missing or unparseable
  /// expiration claim is treated as unexpired.
  ///
  /// - Parameter idToken: Encoded token to inspect.
  /// - Returns: True when the token parses and is not considered expired.
  public func isValid(_ idToken: IdToken?) -> Bool {
    if let token = idToken, let claims = SmartlinkTokenClaims(token) {
      return !claims.expired
    }
    return false
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private methods

  /// Performs a URL request and decodes its JSON response.
  ///
  /// HTTP responses outside the 2xx range report their status code.
  ///
  /// - Parameter request: The request to send with the shared URL session.
  /// - Returns: A decoded response value.
  private func performRequest<T: Decodable>(_ request: URLRequest) async throws -> T {
    let (responseData, response) = try await URLSession.shared.data(for: request)
    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
      throw TokenHTTPError(statusCode: http.statusCode)
    }
    return try JSONDecoder().decode(T.self, from: responseData)
  }

  /// Create the Body Data for obtaining an Id Token give a Refresh Token
  /// - Returns:                    the Data (if created)
  private func createRefreshTokenBodyData(for refreshToken: String) -> Data? {
    var dict = [String: String]()

    dict[kKeyClientId]      = _authConfig.clientId
    dict[kKeyGrantType]     = kGrantTypeRefresh
    dict[kKeyRefreshToken]  = refreshToken
    dict[kKeyScope]         = _authConfig.scope

    return serialize(dict)
  }

  /// Create the Body Data for obtaining an Id Token given a User Id / Password
  /// - Returns:                    the Data (if created)
  private func createTokensBodyData(user: String, password: String) -> Data? {
    var dict = [String: String]()

    dict[kKeyClientId]      = _authConfig.clientId
    dict[kKeyConnection]    = _authConfig.connection
    dict[kKeyDevice]        = _authConfig.device
    dict[kKeyGrantType]     = kGrantType
    dict[kKeyPassword]      = password
    dict[kKeyScope]         = _authConfig.scope
    dict[kKeyUserName]      = user

    return serialize(dict)
  }

  /// Convert a JSON dictionary to a Data
  /// - Parameter dict:   the dictionary
  /// - Returns:          a Data
  private func serialize(_ dict: [String: String]) -> Data? {
    // try to serialize the data
    return try? JSONSerialization.data(withJSONObject: dict)
  }

  /// Schedules an update of the stored image from a token's picture claim.
  ///
  /// An absent or unusable picture falls back to a system image. This method
  /// does not update an email property.
  ///
  /// - Parameter idToken: Encoded token containing the optional picture claim.
  private func updateClaims(from idToken: IdToken?) {
    if let idToken = idToken, let claims = SmartlinkTokenClaims(idToken) {
      Task { [weak self] in
        guard let self else { return }
        let image = await self.getImage(claims.picture)
        await MainActor.run { self._smartlinkImage = image }
      }
    }
  }

  private func getImage(_ claimString: String?) async -> Image {
    guard let urlString = claimString, let url = URL(string: urlString) else {
      return Image(systemName: kDefaultPicture)
    }

    do {
      let (data, _) = try await URLSession.shared.data(from: url)
      if let image = imageFromData(data) {
        return image
      } else {
        return Image(systemName: kDefaultPicture)
      }

    } catch {
      apiLog(.error, "Smartlink Listener: Error loading image <\(error)>")
    }
    return Image(systemName: kDefaultPicture)
  }

  func imageFromData(_ data: Data) -> Image? {
#if os(macOS)
    if let nsImage = NSImage(data: data) {
      return Image(nsImage: nsImage)
    }
#else
    if let uiImage = UIImage(data: data) {
      return Image(uiImage: uiImage)
    }
#endif
    return nil
  }

}

// ----------------------------------------------------------------------------
// MARK: - ListenerSmartlink extension - Smartlink data Parsing

extension ListenerSmartlink {

  /// Parses a newline-delimited SmartLink service message.
  ///
  /// Application and radio messages are routed to their respective parsers;
  /// `Received` messages are ignored. Unknown or malformed prefixes are
  /// logged. Despite the method name, the input is service text.
  ///
  /// - Parameter text: One received message line.
  func parseVitaPayload(_ text: String) {
    enum Property: String {
      case application
      case radio
      case received = "Received"
    }
    let msg = text.trimmingCharacters(in: .whitespacesAndNewlines)

    let properties = msg.keyValuesArray()
    guard let first = properties.first, let token = Property(rawValue: first.key) else {
      // log it
      apiLog(.warning, "Smartlink Listener: unknown or malformed message property <\(msg)>")
      return
    }
    // which primary message type?
    switch token {

    case .application:    parseApplication(Array(properties.dropFirst()))
    case .radio:          parseRadio(Array(properties.dropFirst()), msg: msg)
    case .received:       break   // ignore message on Test connection
    }
  }

  // ------------------------------------------------------------------------------
  // MARK: - Private methods

  /// Parse a received "application" message
  /// - Parameter properties:        message KeyValue pairs
  private func parseApplication(_ properties: KeyValuesArray) {
    enum Property: String {
      case info
      case registrationInvalid = "registration_invalid"
      case userSettings        = "user_settings"
    }

    guard let first = properties.first, let token = Property(rawValue: first.key) else {
      apiLog(.warning, "Smartlink Listener: unknown application property <\(properties.first?.key ?? "")>")
      return
    }
    switch token {

    case .info:                     parseApplicationInfo(Array(properties.dropFirst()))
    case .registrationInvalid:      parseRegistrationInvalid(properties)
    case .userSettings:             parseUserSettings(Array(properties.dropFirst()))
    }
  }

  /// Parse a received "radio" message
  /// - Parameter msg:        the message (after the primary type)
  private func parseRadio(_ properties: KeyValuesArray, msg: String) {
    enum Property: String {
      case connectReady   = "connect_ready"
      case list
      case testConnection = "test_connection"
    }

    guard let first = properties.first, let token = Property(rawValue: first.key) else {
      apiLog(.warning, "Smartlink Listener: unknown radio property <\(properties.first?.key ?? "")>")
      return
    }
    // which secondary message type?
    switch token {

    case .connectReady:
      parseRadioConnectReady(Array(properties.dropFirst()))
    case .list:               parseRadioList(msg.dropFirst(11))
    case .testConnection:     parseTestConnectionResults(Array(properties.dropFirst()))
    }
  }

  /// Parse a received "application" message
  /// - Parameter properties:         a KeyValuesArray
  private func parseApplicationInfo(_ properties: KeyValuesArray) {
    enum Property: String {
      case publicIp = "public_ip"
    }

    apiLog(.debug, "Smartlink Listener: ApplicationInfo received")

    // process each key/value pair, <key=value>
    for property in properties {
      guard let token = Property(rawValue: property.key) else {
        apiLog(.warning, "Smartlink Listener: unknown info property <\(property.key)>")
        continue
      }
      switch token {

      case .publicIp:       _publicIp = property.value
      }
      if _publicIp != nil {
        // stream it

        // NOTE:
        //        Task {
        //        _listenerModel.statusUpdate(WanStatus(.publicIp, _firstName! + " " + _lastName!,
        //                                              _callsign!, _serial, wanHandle, _publicIp))
        //        }
      }
    }
  }

  /// Respond to an Invalid registration
  /// - Parameter msg:                the message text
  private func parseRegistrationInvalid(_ properties: KeyValuesArray) {
    let detail = properties.count == 3 ? "<\(properties[2].key)>" : "<>"
    apiLog(.warning, "Smartlink Listener: invalid registration \(detail)")
  }

  /// Parse a received "user settings" message
  /// - Parameter properties:         a KeyValuesArray
  private func parseUserSettings(_ properties: KeyValuesArray) {
    enum Property: String {
      case callsign
      case firstName    = "first_name"
      case lastName     = "last_name"
    }

    apiLog(.debug, "Smartlink Listener: UserSettings received")

    // process each key/value pair, <key=value>
    for property in properties {
      guard let token = Property(rawValue: property.key) else {
        apiLog(.warning, "Smartlink Listener: unknown user setting <\(property.key)>")
        continue
      }
      switch token {

      case .callsign:       _callsign = property.value
      case .firstName:      _firstName = property.value
      case .lastName:       _lastName = property.value
      }
    }

    if _firstName != nil && _lastName != nil && _callsign != nil {
      // NOTE:
      //      Task {
      //      _listenerModel.statusUpdate(WanStatus(.settings, _firstName! + " " + _lastName!,
      //                                            _callsign!, _serial, wanHandle, _publicIp))
      //      }
    }
  }

  /// Parse a received "connect ready" message
  /// - Parameter properties:         a KeyValuesArray
  private func parseRadioConnectReady(_ properties: KeyValuesArray) {
    enum Property: String {
      case handle
      case serial
    }

    apiLog(.debug, "Smartlink Listener: ConnectReady received")

    for property in properties {
      guard let token = Property(rawValue: property.key) else {
        apiLog(.warning, "Smartlink Listener: unknown connect property, \(property.key)")
        continue
      }
      switch token {

      case .handle:         wanHandle = property.value
      case .serial:         _serial = property.value
      }
    }
    if let wanHandle = wanHandle, _serial != nil {
      _awaitWanHandle?.resume(returning: wanHandle)
    } else {
      _awaitWanHandle?.resume(throwing: ListenerError.wanConnect)
    }
    _awaitWanHandle = nil
  }

  /// Processes the pipe-separated radio list from a service message.
  ///
  /// Each nonempty entry is parsed locally and its original key/value pairs
  /// are passed to the API model as SmartLink discovery information. The
  /// inferred port and local-interface values are passed to the model.
  ///
  /// - Parameter msg: Radio-list text after the message prefix.
  private func parseRadioList(_ msg: String.SubSequence) {
    // Several radios are possible, separate list into its components
    let radioMessages = msg.components(separatedBy: "|")

    for message in radioMessages where !message.isEmpty {
      let properties = message.keyValuesArray()
      var packet = Packet(.smartlink, properties)
      var publicTlsPortToUse: Int?
      var publicUdpPortToUse: Int?

      // Prefer manually defined forwarded ports if available
      if let tlsPort = packet.publicTlsPort, let udpPort = packet.publicUdpPort {
        publicTlsPortToUse = tlsPort
        publicUdpPortToUse = udpPort
        packet.isPortForwardOn = true
      } else if packet.upnpSupported,
                let tlsPort = packet.publicUpnpTlsPort,
                let udpPort = packet.publicUpnpUdpPort {
        publicTlsPortToUse = tlsPort
        publicUdpPortToUse = udpPort
        packet.isPortForwardOn = false
      }

      if !packet.upnpSupported && !packet.isPortForwardOn {
        // swiftlint:disable:next todo
        // TODO: Check NAT for preserve_ports — necessary for hole punching
        packet.requiresHolePunch = true
      }

      packet.publicTlsPort = publicTlsPortToUse
      packet.publicUdpPort = publicUdpPortToUse

      if case let .hostPort(host, _) = _tcpSocket?.currentPath?.localEndpoint {
        packet.localInterfaceIP = "\(host)"
      }

      // Process the packet
      _apiModel?.process(packet, properties, nil)

      // Log the parsed packet
      let nickname = packet.nickname
      apiLog(.debug, "Smartlink Listener: Radio <\(nickname)> parsed")
    }
  }

  /// Parses connectivity test properties and schedules model updates.
  ///
  /// A snapshot of the partially populated result is scheduled after each
  /// recognized property. The final parsed result determines the logged
  /// success or failure message.
  ///
  /// - Parameter properties: Test-result key/value pairs.
  private func parseTestConnectionResults(_ properties: KeyValuesArray) {
    enum Property: String {
      case forwardTcpPortWorking = "forward_tcp_port_working"
      case forwardUdpPortWorking = "forward_udp_port_working"
      case natSupportsHolePunch  = "nat_supports_hole_punch"
      case radioSerial           = "serial"
      case upnpTcpPortWorking    = "upnp_tcp_port_working"
      case upnpUdpPortWorking    = "upnp_udp_port_working"
    }

    var result = SmartlinkTestResult()

    // process each key/value pair, <key=value>
    for property in properties {
      guard let token = Property(rawValue: property.key) else {
        apiLog(.warning, "Smartlink Listener: unknown testConnection property <\(property.key)>")
        continue
      }

      switch token {

      case .forwardTcpPortWorking:      result.forwardTcpPortWorking = property.value.tValue
      case .forwardUdpPortWorking:      result.forwardUdpPortWorking = property.value.tValue
      case .natSupportsHolePunch:       result.natSupportsHolePunch = property.value.tValue
      case .radioSerial:                result.radioSerial = property.value
      case .upnpTcpPortWorking:         result.upnpTcpPortWorking = property.value.tValue
      case .upnpUdpPortWorking:         result.upnpUdpPortWorking = property.value.tValue
      }

      Task { [newResult = result] in
        await MainActor.run {
          _apiModel.smartlinkTestResult = newResult
        }
      }
    }
    // log the result
    if result.success {
      apiLog(.info, "Smartlink Listener: Test <SUCCESS>")
    } else {
      apiLog(.info, "Smartlink Listener: Test <FAILURE>")
    }
  }
}
// swiftlint:disable:this file_length
