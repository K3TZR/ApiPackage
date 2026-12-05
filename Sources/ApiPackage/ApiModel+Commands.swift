//
//  ApiModel+Commands.swift
//
//
//  Created by Douglas Adams on 5/25/23.
//

import Foundation

extension ApiModel {

  // ----------------------------------------------------------------------------
  // MARK: - Public Request methods

  public func setMtuLimit(_ size: Int, replyhandler: ReplyHandler? = nil) {
    sendTcp("client set enforce_network_mtu=1 network_mtu=\(size)")
  }

  public func setLowBandwidthDax(_ enable: Bool, replyhandler: ReplyHandler? = nil) {
    sendTcp("client set send_reduced_bw_dax=\(enable.as1or0)")
  }

  public func requestAntennaList(replyHandler: ReplyHandler? = nil) {
    sendTcp("ant list", replyHandler: replyHandler )
  }

  public func setCwKeyImmediate(state: Bool, replyHandler: ReplyHandler? = nil) {
    sendTcp("cw key immediate" + " \(state.as1or0)", replyHandler: replyHandler)
  }

  // ----------------------------------------------------------------------------
  // MARK: - Amplifier methods

  public func amplifierRequest(
    ip ipAddress: String, port: Int, model: String, serialNumber: String,
    antennaPairs: String, replyhandler: ReplyHandler? = nil
  ) {
    // swiftlint:disable:next todo
    // TODO: add request code
  }

  public func amplifierSet(_ id: UInt32, _ property: Amplifier.Property, _ value: String) {
    //    amplifiers[id]?.parse([(property.rawValue, value)])
    // swiftlint:disable:next todo
    // FIXME: add send code
  }

  // ----------------------------------------------------------------------------
  // MARK: - Atu methods

  public func atuSet(_ property: Atu.Property, _ value: String) {
    guard property == .enabled || property == .memoriesEnabled else { return }
    atu.parse([(property.rawValue, value)])
    switch property {
    case .enabled:            sendTcp("atu \(value == "1" ? "start": "bypass")")
    case .memoriesEnabled:    sendTcp("atu set \(property.rawValue)=\(value)")
    default:                  break
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - BandSetting methods

  public func bandSettingRequest(_ channel: String, replyhandler: ReplyHandler? = nil) {
    // swiftlint:disable:next todo
    // FIXME: need information
  }

  public func bandSettingRemove(_ id: UInt32, replyhandler: ReplyHandler? = nil) {
    // swiftlint:disable:next todo
    // TODO: test this

    // tell the Radio to remove a Stream
    sendTcp("transmit band remove " + "\(id)")

    // notify all observers
    //    NC.post(.bandSettingWillBeRemoved, object: self as Any?)
  }

  public func bandSettingSet(_ id: UInt32, _ property: BandSetting.Property, _ value: String) {
    //    bandSettings[id]?.parse([(property.rawValue, value)])
    //    switch property {
    //    case .inhibit, .hwAlcEnabled, .rfPower, .tunePower:
    //      sendTcp("transmit bandset \(id) \(property.rawValue)=\(value)")
    //    case .accTxEnabled, .accTxReqEnabled, .rcaTxReqEnabled, .tx1Enabled, .tx2Enabled, .tx3Enabled:
    //      sendTcp("interlock bandset \(id) \(property.rawValue)=\(value)")
    //    case .name:
    //      break
    //    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - CWX methods

  public func cwxSet(_ property: Cwx.Property, _ value: String) {
    cwx.parse([(property.rawValue, value)])
    sendTcp("cwx \(property.rawValue) \(value)")
  }

  // ----------------------------------------------------------------------------
  // MARK: - Equalizer methods

  public func equalizerInfo(_ eqType: String, replyHandler: ReplyHandler? = nil) {
    // ask the Radio for an Equalizer's settings
    sendTcp("eq " + eqType + " info", replyHandler: replyHandler)
  }

  public func equalizerSet(_ id: String, _ property: Equalizer.Property, _ propertyValue: String) {
    let propertyName: String

    if let index = equalizers.firstIndex(where: { $0.id == id }) {
      equalizers[index].parse([(property.rawValue, propertyValue)])

      // is there an alternate property REQUIRED when sending to the radio?
      if let alternate = Equalizer.AlternateProperty(rawValue: property.rawValue) {
        // YES
        propertyName = alternate.rawValue
      } else {
        // NO
        propertyName = property.rawValue
      }
      sendTcp("eq \(id) \(propertyName)=\(propertyValue)")
    }
  }

  public func equalizerFlat(_ id: String) {
    sendTcp("eq \(id) \(Equalizer.AlternateProperty.hz63.rawValue)=0")
    sendTcp("eq \(id) \(Equalizer.AlternateProperty.hz125.rawValue)=0")
    sendTcp("eq \(id) \(Equalizer.AlternateProperty.hz250.rawValue)=0")
    sendTcp("eq \(id) \(Equalizer.AlternateProperty.hz500.rawValue)=0")
    sendTcp("eq \(id) \(Equalizer.AlternateProperty.hz1000.rawValue)=0")
    sendTcp("eq \(id) \(Equalizer.AlternateProperty.hz2000.rawValue)=0")
    sendTcp("eq \(id) \(Equalizer.AlternateProperty.hz4000.rawValue)=0")
    sendTcp("eq \(id) \(Equalizer.AlternateProperty.hz8000.rawValue)=0")
  }

  // ----------------------------------------------------------------------------
  // MARK: - Memory methods

  public func memorySet(_ id: UInt32, _ property: Memory.Property, _ value: String) {
    //    memories[id]?.parse([(property.rawValue, value)])
    //    switch property {
    //    case .apply, .remove:   sendTcp("memory \(property.rawValue) \(id)")
    //    case .create:           sendTcp("memory create")
    //    default:                sendTcp("memory set \(id) \(property.rawValue)=\(value)")
    //    }
    //    sendTcp("memory set \(id) \(property.rawValue)=\(value)")
  }

  // ----------------------------------------------------------------------------
  // MARK: - Panadapter methods

  public func panadapterRemove(_ id: UInt32, replyHandler: ReplyHandler? = nil) {
    sendTcp("display panafall remove \(id)", replyHandler: replyHandler)
  }

  public func panadapterRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("display panafall create x=50, y=50", replyHandler: replyHandler)
  }

  public func panadapterRfGainList(_ streamId: UInt32, replyHandler: ReplyHandler? = nil) {
    sendTcp("display pan rfgain_info \(streamId.hex)", replyHandler: replyHandler)
  }

  public func panadapterSet(_ id: UInt32, _ property: Panadapter.Property, _ value: String) {

    //    if property == .rxAnt { adjustedValue = apiModel.stdAntennaName(value) }

    //    switch property {
    //    case .band:
    //      if value == "WWV" { adjustedValue = "33"}
    //      if value == "GEN" { adjustedValue = "34"}
    //    default: break
    //    }
    //    panadapters[id]?.parse([(property.rawValue, adjustedValue)])
    //    sendTcp("display pan set \(id.hex) \(property.rawValue)=\(value)")
  }

  //  public enum ZoomType {
  //    case band
  //    case minus
  //    case plus
  //    case segment
  //  }

  //  public func panadapterZoom(_ id: UInt32, _ type: ZoomType) {
  //
  //    switch type {
  //    case .band:
  //      print("zoom to band")
  //
  //    case .minus:
  //      if bandwidth * 2 > maxBw {
  //        // TOO Wide, make the bandwidth maximum value
  //        panadapterSet(id, .bandwidth, maxBw.hzToMhz)
  //
  //      } else {
  //        // OK, make the bandwidth twice its current value
  //        panadapterSet(id, .bandwidth, (bandwidth * 2).hzToMhz)
  //      }
  //
  //    case .plus:
  //      if bandwidth / 2 < minBw {
  //        // TOO Narrow, make the bandwidth minimum value
  //        panadapterSet(id, .bandwidth, minBw.hzToMhz)
  //
  //      } else {
  //        // OK, make the bandwidth half its current value
  //        panadapterSet(id, .bandwidth, (bandwidth / 2).hzToMhz)
  //      }
  //
  //    case .segment:
  //      print("zoom to segment")
  //    }
  //  }

  // ----------------------------------------------------------------------------
  // MARK: - Profile methods

  public func displayProfileRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("profile display info", replyHandler: replyHandler)
  }

  public func globalProfileRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("profile global info", replyHandler: replyHandler)
  }

  public func micProfileRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("profile mic info", replyHandler: replyHandler)
  }

  public func txProfileRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("profile tx info", replyHandler: replyHandler)
  }

  public func profileSet(_ id: String, _ cmd: String, _ profileName: String) {
    guard id == "mic" || id == "tx" || id == "global" else { return }
    guard cmd == "load" || cmd == "reset" || cmd == "delete" || cmd == "create" else { return }
    sendTcp("profile \(id) \(cmd) \"\(profileName)\"")
  }

  // ----------------------------------------------------------------------------
  // MARK: - Radio methods

  public func set(_ property: Radio.Property, _ value: String = "") {
    if let radio {
      radio.parse([(property.rawValue, value)])
      send(property, value)
    }
  }

  public func setFilter(_ type: Radio.Property, _ property: Radio.Property, _ value: String) {
    if let radio {
      guard type == .cw || type == .voice || type == .digital else { return }
      radio.parse([(type.rawValue, "")])
      radio.parse([(property.rawValue, value)])
      sendTcp("radio filter_sharpness \(type.rawValue) \(property.rawValue)=\(value)")
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Send methods

  private func send(_ property: Radio.Property, _ value: String) {
    switch property {
    case .autoSave, .binauralRxEnabled, .calFreq, .diversityAllowed, .enforcePrivateIpEnabled,
        .externalPaAllowed, .freqErrorPpb, .fullDuplexEnabled, .maxInternalPaPower, .multiflexEnabled,
        .muteLocalAudio, .remoteOnEnabled, .rttyMark, .snapTuneEnabled, .tnfsEnabled,
        .toneBurst1750:
      sendTcp("radio set \(property.rawValue)=\(value)")
    case .backlight, .callsign, .gps, .name, .reboot, .screensaver:
      sendTcp("radio \(property.rawValue) \(value)")
    case .calibrate:
      sendTcp("radio pll_start")
    case .lineoutgain, .lineoutmute, .headphonegain, .headphonemute:
      sendTcp("mixer \(property.rawValue) \(value)")
    case .addressType:
      // swiftlint:disable:next todo
      break   // FIXME:

      // not sendable
    case .cwDecodeAvailable, .debugFakePaOvertemp, .debugFakePaSwrFault, .dns, .iaruRegion,
        .alpha, .atuPresent, .bandPersistenceEnabled, .chassisSerial, .daxIqAvailable,
        .daxIqCapacity, .flexControlEnabled, .frontSpeakerMute, .gateway, .gnss, .headphoneGain, .headphoneMute,
        .ipAddress, .lineoutGain, .lineoutMute, .location, .lowLatencyDigital, .macAddress,
        .model, .netmask, .nickname, .numberOfScus, .numberOfSlices, .numberOfTx, .options,
        .panadapters, .pllDone, .radioAuthenticated, .region, .serverConnected, .slices,
        .softwareVersion, .cw, .digital, .voice, .autoLevel, .level, .filterSharpness,
        .staticNetParams, .oscillator, .staticGateway, .staticIp, .staticMask, .extPresent,
        .gpsdoPresent, .locked, .setting, .state, .tcxoPresent,
        .fpgaMb, .picDecpu, .psocMbTrx, .psocMbPa100, .smartSdrMB,
        .antList, .micList, .uptime:
      break
    }
  }

  public func infoRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("info", replyHandler: replyHandler )
  }

  public func licenseRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("license refresh", replyHandler: replyHandler)
  }

  public func lowBandwidthConnectRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("client low_bw_connect", replyHandler: replyHandler)
  }

  public func micListRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("mic list", replyHandler: replyHandler )
  }

  public func staticNetParamsReset(replyHandler: ReplyHandler? = nil) {
    sendTcp("radio static_net_params" + " reset", replyHandler: replyHandler)
  }

  public func staticNetParamsSet(replyHandler: ReplyHandler? = nil) {
    //    sendTcp("radio static_net_params" + " ip=\(staticIp) gateway=\(staticGateway) netmask=\(staticMask)")
  }
  public func persistenceOffRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("client program start_persistence off", replyHandler: replyHandler)
  }

  public func reebootRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("radio reboot", replyHandler: replyHandler)
  }

  public func uptimeRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("radio uptime", replyHandler: replyHandler )
  }

  public func versionRequest(replyHandler: ReplyHandler? = nil) {
    sendTcp("version", replyHandler: replyHandler )
  }

  // ----------------------------------------------------------------------------
  // MARK: - RemoteRxAudio methods

  public func remoteRxAudioRequest(compressed: Bool = true, replyHandler: ReplyHandler? = nil) {
    sendTcp(RemoteRxAudio.create(compressed: compressed))
  }

  public func remoteRxAudioRemove(replyHandler: ReplyHandler? = nil) {
    if let id = remoteRxAudio?.id {
      sendTcp(RemoteRxAudio.remove(id))
    }
  }

}
