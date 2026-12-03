//
//  Logging.swift
//
//
//  Created by Douglas Adams on 6/27/24.
//

import Foundation
import os

// ----------------------------------------------------------------------------
// MARK: - Logger Extension

/// Severity and routing choices accepted by ``apiLog(_:_:_:)``.
///
/// The raw strings are the case names. Property warnings use warning severity
/// and are deduplicated by key by the shared logger.
public enum LogLevel: String, Codable {
  /// Diagnostic information.
  case debug
  /// Informational message.
  case info
  /// Warning that also produces a warning notification.
  case warning
  /// Key-deduplicated warning that also produces a warning notification.
  case propertyWarning
  /// Error that also produces an error notification.
  case error
}

/// Schedules a message for the shared API logger.
///
/// This function creates an unstructured task and returns without waiting for
/// the log entry or any notification. Calls are not a synchronization point;
/// their processing order is not guaranteed to match the order of invocation.
/// To wait for a specific operation, call the corresponding method on
/// ``ApiLog/shared`` with `await`.
///
/// - Parameters:
///   - level: The severity and routing choice.
///   - message: The message passed to the system logger and, for warning or
///     error levels, included in the notification's ``AlertInfo`` object.
///   - key: Deduplication key for `propertyWarning`; ignored by other levels.
///     It defaults to an empty string, so property warnings using the default
///     all share the same key.
public func apiLog(_ level: LogLevel, _ message: String, _ key: String = "") {
  switch level {
  case .debug: Task { await ApiLog.shared.debug(message) }
  case .info: Task { await ApiLog.shared.info(message) }
  case .warning:  Task { await ApiLog.shared.warning(message) }
  case .propertyWarning: Task { await ApiLog.shared.propertyWarning(message, key) }
  case .error: Task { await ApiLog.shared.error(message) }
  }
}

extension Notification.Name {
  /// Posted by the shared logger for warnings and first-seen property warnings.
  ///
  /// The notification object is an ``AlertInfo`` containing a title and the
  /// logged message. No `userInfo` is supplied.
  public static let logAlertWarning = Notification.Name("LogAlertWarning")
  /// Posted by the shared logger for error messages.
  ///
  /// The notification object is an ``AlertInfo`` containing a title and the
  /// logged message. No `userInfo` is supplied.
  public static let logAlertError = Notification.Name("LogAlertError")
}

/// The package's shared, actor-isolated system logger.
///
/// Entries use subsystem `net.k3tzr.ApiPackage` and category `Package`.
/// Debug and informational messages are logged only. Warnings and errors also
/// post notifications through `NotificationCenter.default`.
///
/// Property warnings are recorded and emitted only on the first call for each
/// key during the lifetime of this actor. Keys are shared across all callers;
/// subsequent messages with the same key are ignored. The actor provides no
/// operation to clear that record.
///
/// Notifications are posted synchronously while the actor handles the log
/// operation. Posting is not explicitly dispatched to the main actor, so
/// observers that update UI must arrange their own main-actor delivery.
public actor ApiLog: LoggingActor {
  private let _logger: Logger

  private var _messageIssues: [String: String] = [:]
    
  /// The package-wide logger instance.
  public static let shared = ApiLog()
  
  private init() {
    _logger = Logger(subsystem: "net.k3tzr.ApiPackage", category: "Package")
  }
  
  /// Writes a debug-level message to the system logger.
  ///
  /// - Parameter message: The message to log.
  public func debug(_ message: String) async {
    _logger.debug("\(message)")
  }
  
  /// Writes an informational message to the system logger.
  ///
  /// - Parameter message: The message to log.
  public func info(_ message: String) async {
    _logger.info("\(message)")
  }
  
  /// Logs a warning and posts the `logAlertWarning` notification.
  ///
  /// The notification object is an ``AlertInfo`` whose title identifies a
  /// warning and whose message is the supplied text.
  ///
  /// - Parameter message: The warning text.
  public func warning(_ message: String) async {
    _logger.warning("\(message)")
    NotificationCenter.default.post(
      name: Notification.Name.logAlertWarning,
      object: AlertInfo("A Warning has been logged", message)
    )
  }
  
  /// Logs and announces the first property warning for a key.
  ///
  /// Later calls with the same key do nothing, even if their message differs.
  /// The first message is retained for ``fetchIssues()``, logged at warning
  /// level, and posted in an `AlertInfo` object with the warning notification.
  ///
  /// - Parameters:
  ///   - message: The warning text to retain and report.
  ///   - key: The key used to deduplicate property warnings.
  public func propertyWarning(_ message: String, _ key: String) async {
    // only report first instance
    if _messageIssues[key] != nil { return }
    _messageIssues[key] = message
    _logger.warning("\(message)")
    NotificationCenter.default.post(
      name: Notification.Name.logAlertWarning,
      object: AlertInfo("A Property Warning has been logged", message)
    )
  }

  /// Logs an error and posts the error notification.
  ///
  /// The notification object is an ``AlertInfo`` whose title identifies an
  /// error and whose message is the supplied text.
  ///
  /// - Parameter message: The error text.
  public func error(_ message: String) async {
    _logger.error("\(message)")
    NotificationCenter.default.post(
      name: Notification.Name.logAlertError,
      object: AlertInfo("An Error has been logged", message)
    )
  }
  
  /// Returns a snapshot of first-seen property warning messages by key.
  ///
  /// The dictionary includes only property warnings, not ordinary warnings or
  /// errors. Calling this method does not clear the stored messages.
  public func fetchIssues() -> [String: String] {
    _messageIssues
  }
}

//extension ApiLog {
//  public static func debug(_ message: String) async {
//    await shared.debug(message)
//  }
//  public static func info(_ message: String) async {
//    await shared.info(message)
//  }
//  public static func warning(_ message: String) async {
//    await shared.warning(message)
//  }
//  public static func propertyWarning(_ message: String, _ key: String) async {
//    await shared.propertyWarning(key, message)
//  }
//  public static func error(_ message: String) async {
//    await shared.error(message)
//  }
//}


/// Asynchronous logging operations used by the API.
///
/// Implementations define their own storage, notification, and filtering
/// behavior. ``ApiLog`` supplies the package's shared implementation.
public protocol LoggingActor {
  /// Records a diagnostic message.
  func debug(_ message: String) async
  /// Records an informational message.
  func info(_ message: String) async
  /// Records a warning message.
  func warning(_ message: String) async
  /// Records a property warning associated with a key.
  func propertyWarning(_ message: String, _ key: String) async
  /// Records an error message.
  func error(_ message: String) async
}
