import Foundation

extension ApiModel {
  // ----------------------------------------------------------------------------
  // MARK: - Slice methods

  public func sliceAdd(
    panadapterId: UInt32? = nil, mode: String = "", frequency: Hz = 0, rxAntenna: String = "",
    usePersistence: Bool = false, replyHandler: ReplyHandler? = nil
  ) {
    sendTcp(
      Slice.add(panadapterId: panadapterId, mode: mode, frequency: frequency,
                rxAntenna: rxAntenna, usePersistence: usePersistence),
      replyHandler: replyHandler
    )
  }
  public func sliceRemove(_ id: UInt32, replyHandler: ReplyHandler? = nil) {
    sendTcp(Slice.remove(id: id), replyHandler: replyHandler)
  }
  public func sliceSet(_ id: UInt32, _ property: Slice.Property, _ value: String) {
    //    var adjustedValue = value

    //    if property == .rxAnt { adjustedValue = apiModel.stdAntennaName(value) }
    //    if property == .txAnt { adjustedValue = apiModel.stdAntennaName(value) }

    //    slices[id]?.parse([(property.rawValue, value)])
    //    switch property {
    //    case .filterLow:
    //      sendTcp("filt \(id) filterLow=\(value)")
    //    case .filterHigh:
    //      sendTcp("filt \(id) filterHigh=\(value)")
    //    case .frequency:
    //      sendTcp("slice tune \(id) \(value) " + "autopan" + "=\(slices[id]?.autoPan.as1or0 ?? "0")")
    //    case .locked:
    //      sendTcp("slice \(value == "0" ? "unlock" : "lock" ) \(id)")
    //    case .audioGain, .audioLevel:
    //      sendTcp("slice set \(id) audio_level=\(value)")
    //    default:
    //      sendTcp("slice set \(id) \(property.rawValue)=\(value)")
    //    }
  }

  /// Find a Slice by DAX Channel
  ///
  /// - Parameter channel:    Dax channel number
  /// - Returns:              a Slice (if any)
  ///
  public func findSlice(using channel: Int) -> Slice? {
    // find the Slices with the specified Channel (if any)
    let filteredSlices = slices.filter { $0.daxChannel == channel }
    guard filteredSlices.count >= 1 else { return nil }

    // return the first one
    return filteredSlices[0]
  }

  public func sliceMove(_ panadapterId: UInt32, _ clickFrequency: Int) {

    //    let slices = slices.filter{ $0.panadapterId == panadapterId }
    //    if slices.count == 1 {
    //      let roundedFrequency = clickFrequency - (clickFrequency % slices[0]!.step)
    //      sliceSet(slices.first!.key, .frequency, roundedFrequency.hzToMhz)
    //
    //    } else {
    //      let nearestSlice = slices.min{ a, b in
    //        abs(clickFrequency - a.value.frequency) < abs(clickFrequency - b.value.frequency)
    //      }
    //      if let nearestSlice {
    //        let roundedFrequency = clickFrequency - (clickFrequency % nearestSlice.value.step)
    //       sliceSet(nearestSlice.key, .frequency, roundedFrequency.hzToMhz)
    //      }
    //    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Transmit methods

  public func transmitSet(_ property: Transmit.Property, _ propertyValue: String) {
    let propertyName: String

    transmit.parse([(property.rawValue, propertyValue)])

    // is there an alternate property REQUIRED when sending to the radio?
    if let alternate = Transmit.AlternateProperty(rawValue: property.rawValue) {
      // YES
      propertyName = alternate.rawValue
    } else {
      // NO
      propertyName = property.rawValue
    }

    switch property {
    case .mox:
      sendTcp("xmit \(propertyValue)")

    case .cwBreakInEnabled, .cwBreakInDelay, .cwlEnabled, .cwIambicEnabled,
        .cwPitch, .cwSidetoneEnabled, .cwSyncCwxEnabled, .cwIambicMode,
        .cwSwapPaddles, .cwSpeed:
      sendTcp("cw \(propertyName) \(propertyValue)")

    case .micBiasEnabled, .micBoostEnabled, .micSelection, .micAccEnabled:
      sendTcp("mic \(propertyName) \(propertyValue)")

    case .tune:
      sendTcp("transmit \(propertyName) \(propertyValue)")

    default:
      sendTcp("transmit set \(propertyName)=\(propertyValue)")
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private Send methods

  private func send(_ property: Slice.Property, _ value: String) {
  }

  //  @MainActor public func sliceMakeActive(_ slice: Slice) {
  //    for slice in apiModel.slices {
  //      slice.active = false
  //    }
  //    slice.active = true
  //    apiModel.activeSlice = slice
  //  }

  // ----------------------------------------------------------------------------
  // MARK: - Tnf methods

  public func tnfAdd(at frequency: Hz, replyHandler: ReplyHandler? = nil) {
    sendTcp(Tnf.add(at: frequency), replyHandler: replyHandler)
  }
  public func tnfRemove(_ id: UInt32, replyHandler: ReplyHandler? = nil) {
    sendTcp(Tnf.remove(id: id), replyHandler: replyHandler)

    // remove it immediately (Tnf does not send status on removal)
    if let index = tnfs.firstIndex(where: {$0.id == id}) {
      tnfs.remove(at: index)
      apiLog(.debug, "Tnf, removed: id = \(id)")
    }
  }
  public func tnfSet(_ id: UInt32, _ property: Tnf.Property, _ value: String) {
    if let index = tnfs.firstIndex(where: {$0.id == id}) {
      tnfs[index].parse([(property.rawValue, value)])
      sendTcp(Tnf.set(id: id, property: property, value: value))
    }
  }

  // ----------------------------------------------------------------------------
  // MARK: - UsbCable methods

  public func usbCableSet(_ id: String, _ property: UsbCable.Property, _ value: String) {
    //    usbCables[id]?.parse([(property.rawValue, value)])
    //    sendTcp(UsbCable.set(id: id, property: property, value: value))
  }

  // ----------------------------------------------------------------------------
  // MARK: - Waterfall methods

  public func waterfallSet(_ id: UInt32, _ property: Waterfall.Property, _ value: String) {
    //    waterfalls[id]?.parse([(property.rawValue, value)])
    //   sendTcp("display panafall set \(id.toHex()) \(property.rawValue)=\(value)")
  }

  // ----------------------------------------------------------------------------
  // MARK: - Xvtr methods

  public func xvtrAdd() {
    sendTcp(Xvtr.add())
  }
  public func xvtrRemove(_ id: UInt32) {
    sendTcp(Xvtr.remove(id: id))
  }
  public func xvtrSet(_ id: UInt32, _ property: Xvtr.Property, _ value: String) {
    sendTcp(Xvtr.set(id: id, property: property, value: value))
  }

  // ----------------------------------------------------------------------------
  // MARK: Stream methods

  public func streamRequest(
    _ streamType: StreamType, daxChannel: Int = 0, isCompressed: Bool = false, replyHandler: ReplyHandler? = nil
  ) {
    switch streamType {
    case .remoteRxAudioStream:
      sendTcp("stream create type=\(streamType.rawValue) compression=\(isCompressed ? "opus" : "none")",
              replyHandler: replyHandler)
    case .remoteTxAudioStream:  sendTcp("stream create type=\(streamType.rawValue)", replyHandler: replyHandler)
    case .daxMicAudioStream:    sendTcp("stream create type=\(streamType.rawValue)", replyHandler: replyHandler)
    case .daxRxAudioStream:
      sendTcp("stream create type=\(streamType.rawValue) dax_channel=\(daxChannel)", replyHandler: replyHandler)
    case .daxTxAudioStream:     sendTcp("stream create type=\(streamType.rawValue)", replyHandler: replyHandler)
    case .daxIqStream:
      sendTcp("stream create type=\(streamType.rawValue) dax_channel=\(daxChannel)", replyHandler: replyHandler)
    default: return
    }
  }

  public func streamRemove(_ streamId: UInt32?) {
    if let streamId {
      sendTcp("stream remove \(streamId.hex)")
    }
  }

}
