//
//  Interlock.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 8/16/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import Foundation

/// Observable transmit-interlock configuration and status.
///
/// Radio status updates populate the fields on the main actor. The static
/// `set` helper constructs command text but does not send it.
@MainActor
@Observable
public final class Interlock {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  public init() {}

  // ----------------------------------------------------------------------------
  // MARK: - Public Static command methods

  /* ----- from FlexApi -----
   "interlock acc_tx_delay=" + _txACCDelay
   "interlock acc_tx_enabled=" + Convert.ToByte(_txACCEnabled)
   "interlock acc_txreq_enable=" + Convert.ToByte(_txreqACCEnabled)
   "interlock acc_txreq_polarity=" + Convert.ToByte(_txreqACCPolarity)
   "interlock rca_txreq_enable=" + Convert.ToByte(_txreqRCAEnabled)
   "interlock rca_txreq_polarity=" + Convert.ToByte(_txreqRCAPolarity)
   "interlock timeout=" + _interlockTimeout
   "interlock tx_delay=" + _delayTX
   "interlock tx1_enabled=" + Convert.ToByte(_tx1Enabled)
   "interlock tx2_enabled=" + Convert.ToByte(_tx2Enabled)
   "interlock tx3_enabled=" + Convert.ToByte(_tx3Enabled)
   "interlock tx1_delay=" + _tx1Delay
   "interlock tx2_delay=" + _tx2Delay
   "interlock tx3_delay=" + _tx3Delay
   */

  /// Builds an interlock command. The supplied ID is currently unused.
  public static func set(id: Int, property: Property, value: String) -> String {
    "interlock \(property.rawValue)=\(value)"
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public parse method
  
  /// Parse status message
  /// - Parameter properties:       a KeyValuesArray
  /// Applies interlock status key/value pairs.
  ///
  /// Unknown keys are logged and skipped. Numeric conversion failures become
  /// zero; the first parse call logs initialization.
  public func parse(_ properties: KeyValuesArray) {
    // NO, process each key/value pair, <key=value>
    for property in properties {
      // Check for Unknown Keys
      guard let token = Interlock.Property(rawValue: property.key)  else {
        // log it and ignore the Key
        apiLog(.propertyWarning, "Interlock: unknown property, \(property.key) = \(property.value)", property.key) 
        continue
      }
      self.apply(property: token, value: property.value)
    }
    // is it initialized?
    if _initialized == false {
      // NO, it is now
      _initialized = true
      apiLog(.debug, "Interlock: initialized") 
    }
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Methods
  
  /// Apply a single property value
  /// - Parameters:
  ///   - property: Property enum value
  ///   - value: String to apply
  private func apply(property: Interlock.Property, value: String) {
    switch property {
      
    case .accTxEnabled:     accTxEnabled = value.bValue
    case .accTxDelay:       accTxDelay = value.iValue
    case .accTxReqEnabled:  accTxReqEnabled = value.bValue
    case .accTxReqPolarity: accTxReqPolarity = value.bValue
    case .amplifier:        amplifier = value
    case .rcaTxReqEnabled:  rcaTxReqEnabled = value.bValue
    case .rcaTxReqPolarity: rcaTxReqPolarity = value.bValue
    case .reason:           reason = value
    case .source:           source = value
    case .state:            state = value
    case .timeout:          timeout = value.iValue
    case .txAllowed:        txAllowed = value.bValue
    case .txClientHandle:   txClientHandle = value.handle ?? 0
    case .tuneTxSuppress:   tuneTxSuppress = value.bValue
    case .txDelay:          txDelay = value.iValue
    case .tx1Delay:         tx1Delay = value.iValue
    case .tx1Enabled:       tx1Enabled = value.bValue
    case .tx2Delay:         tx2Delay = value.iValue
    case .tx2Enabled:       tx2Enabled = value.bValue
    case .tx3Delay:         tx3Delay = value.iValue
    case .tx3Enabled:       tx3Enabled = value.bValue
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  public var accTxEnabled = false
  public var accTxDelay = 0
  public var accTxReqEnabled = false
  public var accTxReqPolarity = false
  public var amplifier = ""
  public var rcaTxReqEnabled = false
  public var rcaTxReqPolarity = false
  public var reason = ""
  public var source = ""
  public var state = ""
  public var timeout = 0
  public var txAllowed = false
  public var txClientHandle: UInt32 = 0
  public var tuneTxSuppress = false
  public var txDelay = 0
  public var tx1Enabled = false
  public var tx1Delay = 0
  public var tx2Enabled = false
  public var tx2Delay = 0
  public var tx3Enabled = false
  public var tx3Delay = 0

  /// Status property names and their wire-protocol keys.
  public enum Property: String {
    case accTxEnabled       = "acc_tx_enabled"
    case accTxDelay         = "acc_tx_delay"
    case accTxReqEnabled    = "acc_txreq_enable"
    case accTxReqPolarity   = "acc_txreq_polarity"
    case amplifier
    case rcaTxReqEnabled    = "rca_txreq_enable"
    case rcaTxReqPolarity   = "rca_txreq_polarity"
    case reason
    case source
    case state
    case timeout
    case txAllowed          = "tx_allowed"
    case txClientHandle     = "tx_client_handle"
    case tuneTxSuppress     = "tune_tx_suppress"
    case txDelay            = "tx_delay"
    case tx1Enabled         = "tx1_enabled"
    case tx1Delay           = "tx1_delay"
    case tx2Enabled         = "tx2_enabled"
    case tx2Delay           = "tx2_delay"
    case tx3Enabled         = "tx3_enabled"
    case tx3Delay           = "tx3_delay"
  }
  public enum States: String {
    case receive            = "RECEIVE"
    case ready              = "READY"
    case notReady           = "NOT_READY"
    case pttRequested       = "PTT_REQUESTED"
    case transmitting       = "TRANSMITTING"
    case txFault            = "TX_FAULT"
    case timeout            = "TIMEOUT"
    case stuckInput         = "STUCK_INPUT"
    case unKeyRequested     = "UNKEY_REQUESTED"
  }
  public enum PttSources: String {
    case software           = "SW"
    case mic                = "MIC"
    case acc                = "ACC"
    case rca                = "RCA"
  }
  public enum Reasons: String {
    case rcaTxRequest       = "RCA_TXREQ"
    case accTxRequest       = "ACC_TXREQ"
    case badMode            = "BAD_MODE"
    case tooFar             = "TOO_FAR"
    case outOfBand          = "OUT_OF_BAND"
    case paRange            = "PA_RANGE"
    case clientTxInhibit    = "CLIENT_TX_INHIBIT"
    case xvtrRxOnly         = "XVTR_RX_OLY"
  }
  
  private var _initialized = false
}
