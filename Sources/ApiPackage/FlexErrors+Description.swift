import Foundation

extension FlexErrors {
  /// A textual explanation of the error code
  public var description: String {
    switch self {

      // Fatal
    case .slmFMaxClients: return "Maximum number of clients exceeded"                // 0xF3000001
    case .slmFFpgaTempErr: return "FPGA temperature"                                // 0xF3000002
    case .slmFRevPowerErr: return "Reverse power"                                   // 0xF3000003
      // this is a bogus error displayed on a stolen radio
    case .slmFOvertemp: return "Over temperature"                                     // 0xF3000004

      // Error
    case .slError: return "Undefined Error"                                            // 0xE2000000

      // Error Base
    case .slNoFoundationRcvr: return "No foundation receiver"                        // 0x50000001
    case .slLicenseNoSliceAvail: return "License, no slice available"               // 0x50000002
    case .slErrorAllSlicesInUse: return "All slices in use"                        // 0x50000003
    case .slErrorSliceParam: return "SLice param invalid"                            // 0x50000004
    case .slMallocFailSignalChain: return "Malloc fail signal chain"                // 0x50000005
    case .slMallocFailDspProcess: return "Malloc fail DSP process"                  // 0x50000006
    case .slNoScuAvailable: return "No SCU available"                                // 0x50000007
    case .slScuNotInUse: return "SCU not in use"                                    // 0x50000008
    case .slNoFoundationRxAvailable: return "No foundation receiver available"      // 0x50000009
    case .slFoundationRxNotInUse: return "Foundation receiver not in use"          // 0x5000000A
    case .slOutOfMemory: return "Out of memory"                                      // 0x5000000B
    case .slFrequencyOutOfRange: return "Frequence out of range"                    // 0x5000000C
    case .slInvalidSliceReceiver: return "Invalid slice receiver"                    // 0x5000000D
    case .slInvalidFoundationRx: return "Invalid foundation receiver"                // 0x5000000E
    case .slInvalidDspProcess: return "Invalid DSP process"                          // 0x5000000F

    case .slInvalidSignalChain: return "Invalid signal chain"                        // 0x50000010
    case .slFrequencyTooHigh: return "Frequency too high"                            // 0x50000011
    case .slNyquistMismatch: return "Nyquist mismatch"                                // 0x50000012
    case .slBadCommand: return "Bad command"                                          // 0x50000013
    case .slUnknownCommand: return "Unknown command"                                  // 0x50000015
    case .slMalformedCommand: return "Malformed command"                              // 0x50000016
    case .slNoSub: return "No sub"                                                    // 0x50000017
    case .slBadScuNumber: return "Bad SCU number"                                    // 0x50000018
    case .slUnknownPreamp: return "Unknown preamp"                                    // 0x50000019
    case .slNullPointerInSigChain: return "Null pointer in signal chain"           // 0x5000001A
    case .slRefCountUnderflow: return "Ref counter underflow"                        // 0x5000001B
    case .slInvalidMinimixerRx: return "Invalid minimixer Rx"                        // 0x5000001C
    case .slNoMinimixer: return "No minimixer"                                        // 0x5000001D
    case .slSharedMinimixer: return "Shared minimixer"                                // 0x5000001E
    case .slNoMinimixerInRange: return "No minimixer in range"                      // 0x5000001F

    case .slMmxLimitReached: return "MMX limit reached"                              // 0x50000020
    case .slSecurityFault: return "Security fault"                                    // 0x50000021
    case .slRecahedMmxLimit: return "Recahed MMX limit"                              // 0x50000022
    case .slFoundationMmxLimit: return "Foundation MMX limit"                        // 0x50000023
    case .slAudioClientNotFound: return "Audio client not found"                    // 0x50000024
    case .slAudioClientStreamIdNotFound: return "Audio client stream id not found"// 0x50000025
    case .slAudioClientGainInvalid: return "Audio client gain invalid"              // 0x50000026
    case .slAudioClientPanInvalid: return "Audio client pan invalid"                // 0x50000027
    case .slSliceReceiverNotInUse: return "Slice receiver not in use"              // 0x50000028
    case .slClientStreamIdNotFound: return "Client stream id not found"            // 0x50000029
    case .slUnknownAntPort: return "Unknown ant port"                                // 0x5000002A
    case .slInvalidNumericValue: return "Invalid numeric value"                      // 0x5000002B
    case .slIncorrectNumParams: return "Incorrect number of params"                  // 0x5000002C
    case .slBadField: return "Bad field"                                              // 0x5000002D
    case .slNoSubscription: return "No subscription"                                  // 0x5000002E
    case .slUnimplementedMode: return "Unimplemented mode"                            // 0x5000002F

    case .slSignalChainError: return "Signal chain error"                            // 0x50000030
    case .slRfgainOutOfRange: return "RF gain out of range"                         // 0x50000031
    case .slBadMode: return "Bad mode"                                                // 0x50000032
    case .slParamOutOfRange: return "Param out of range"                            // 0x50000033
    case .slBadMeter: return "Bad meter"                                              // 0x50000034
    case .slLowLevel: return "Low level"                                              // 0x50000035
    case .slInvalidMeter: return "Invalid meter"                                      // 0x50000036
    case .slTerminate: return "Terminate"                                              // 0x50000037
    case .slNoCommand: return "No command"                                            // 0x50000038
    case .slFftFpsOutOfRange: return "FFT FPS out of range"                        // 0x50000039
    case .slCloseClient: return "Close client"                                        // 0x5000003A
    case .slTxscInvalidToneIndex: return "TXSC invalid tone index"                  // 0x5000003B
    case .slInvalidTxAntenna: return "Invalid TX antenna"                            // 0x5000003C
    case .slTxNotSupported: return "TX not supported"                                // 0x5000003D
    case .slBadAdcSource: return "Bad ADC source"                                    // 0x5000003E
    case .slBadCalTableType: return "Bad cal table type"                            // 0x5000003F

    case .slBadCalTablePoints: return "Bad cal table points"                        // 0x50000040
    case .slCalTableReadFail: return "Cal table read fail"                          // 0x50000041
    case .slNotReadyToTransmit: return "Not ready to transmit"                      // 0x50000042
    case .slNoTransmitter: return "No transmitter"                                    // 0x50000043
    case .slInvalidTunePower: return "Invalid tune power"                            // 0x50000044
    case .slUncalibratedPower: return "Uncalibrated power"                            // 0x50000045
    case .slBite2Fault: return "Bite2 fault"                                          // 0x50000046
    case .slCalibrationWriteFail: return "Calibration write fail"                    // 0x50000047
    case .slInvalidRfPower: return "Invalid RF power"                                // 0x50000048
    case .slReadEmptyCalTable: return "Read empty cal table"                        // 0x50000049
    case .slInvalidAdl5201Device: return "Invalid ADL5201 device"                    // 0x5000004A
    case .slInvalidMicLevel: return "Invalid mic level"                              // 0x5000004B
    case .slInvalidAlsaControlName: return "Invalid ALSA control name"              // 0x5000004C
    case .slInvalidOscIndex: return "Invalid OSC index"                              // 0x5000004D
    case .slInvalidBoolean: return "Invalid boolean"                                  // 0x5000004E
    case .slInvalidBiasCalTarget: return "Invalid bias cal target"                  // 0x5000004F

    case .slInvalidPaClass: return "Invalid PA class"                                // 0x50000050
    case .slMclInitFailure: return "MLC init failure"                                // 0x50000051
    case .slUnexpectedFileSize: return "Unexpected file size"                        // 0x50000052
    case .slFileServerBusy: return "File server busy"                                // 0x50000053
    case .slInvalidTxEqStage: return "Invalid TX EQ stage"                          // 0x50000054
    case .slInvalidRxEqStage: return "Invalid RX EQ stage"                          // 0x50000055
    case .slInvalidFilter: return "Invalid filter"                                    // 0x50000056
    case .slStorageNotInitialized: return "Storage not initialized"                  // 0x50000057
    case .slPttTimeout: return "PTT timeout"                                          // 0x50000058
    case .slInvalidStreamId: return "Invalid stream id"                              // 0x50000059

    case .slNoChangeAntInTx: return "No change ant in TX"                          // 0x50000060
    case .slInvalidDspAlgForMode: return "Invalid DSP alg for mode"                // 0x50000061
    case .slInvalidClient: return "Invalid client"                                    // 0x50000062
    case .slInvalidFrequency: return "Invalid frrequency"                             // 0x50000063
    case .slNoIpOrPort: return "No Ip adddress or Port number"                      // 0x50000064
    case .slInvalidDaxChannel: return "Invalid DAX channel"                          // 0x50000065
      // case .SL_NO_DAX_TX: return "" //                           = 0x50000066 // seems to be a duplication ???
    case .slInvalidDaxIqChannel: return "Invalid DAX IQ channel"                    // 0x50000066
    case .slInvalidDaxIqRate: return "Invalid DAX IQ rate"                          // 0x50000067
    case .slSliceIsLocked: return "Slice is locked"                                  // 0x50000068
    case .slFrequencyTooLow: return "Frequency too low"                              // 0x50000069
    case .slFullDuplexNotAvailable: return "Full duplex not available"              // 0x5000006A
    case .slDaxiqDuplexNotAvailable: return ""                                      // 0x5000006B
    case .slInvalidBandForPersistence: return "Invalid band for persistence"        // 0x5000006C
    case .slLoopNotValidForModel: return "Loop not valid for model"                // 0x5000006D
    case .slmInvalidClientNotPan: return "Invalid client not pan"                   // 0x5000006E
    case .slNoValidClient: return "No valid client"                                  // 0x5000006F

    case .slExcessTxCompressionFail:      return "Excess TX compression fail"       // 0x50000070
    case .slNoRecordedData:                return "No recorder data"                 // 0x50000071
    case .slBadEcoTableType:              return "Bad ECO table type"               // 0x50000072
    case .slEmptyEcoTable:                 return "Empty ECO table"                  // 0x50000073
    case .slFullEcoTable:                  return "Full ECO table"                   // 0x50000074
    case .slBadEcoNumber:                  return "Bad ECO number"                   // 0x50000075
    case .slEcoNotFound:                   return "ECO not found"                    // 0x50000076
    case .slNoHeadlessSlcs:                return "No headless SLCS"                 // 0x50000077
    case .slInvalidProfile:                 return "Invalid profile"                  // 0x50000078
    case .slInvalidCmdWhileXmit:          return "Invalid cmd while TX"             // 0x50000079
    case .slCwxBadMacro:                   return "CWX bad macro"                    // 0x5000007A
    case .slCwxBufferOverflow:             return "CWX buffer overflow"              // 0x5000007B
    case .slXvtrNotFound:                  return "XVTR not found"                   // 0x5000007C
    case .slXvtrCreateFail:                return "XVTR create fail"                 // 0x5000007D
    case .slXvtrDeleted:                    return "XVTR deleted"                     // 0x5000007E
    case .slDiversityAntMismatch:          return "Diversity ant mismatch"           // 0x5000007F

    case .slInvalidDatabaseSchemaVersion: return "Invalid database schema version"  // 0x50000080
    case .slInvalidWaveform:                return "Invalid waveform"                 // 0x50000081
    case .slResponseWithoutCommand:        return "Response without command"         // 0x50000082
    case .slUnableToSendResponse:         return "Unable to send response"          // 0x50000083
    case .slInvalidMemoryIndex:            return "Invalid memory index"             // 0x50000084
    case .slInvalidCmdForMode:            return "Invalid cmd for mode"             // 0x50000085
    case .slLockNotFound:                  return "Lock not found"                   // 0x50000086
    case .slKeepaliveFail:                  return "Keepalive fail"                   // 0x50000087
    case .slRemoveClient:                   return "Remove client"                    // 0x50000088
    case .slClientClosedSocket:            return "Client closed socket"             // 0x50000089
    case .slInvalidAtuProfileId:          return "Invalid ATU profile id"           // 0x5000008A
    case .slInvalidAtuProfileName:        return "Invalid ATU profile name"         // 0x5000008B
    case .slAtuProfileNameAlreadyExists: return "ATU profile name already exists"  // 0x5000008C
    case .slInvalidEinterlock:              return "Invalid einterlock"               // 0x5000008D
    case .slCouldNotCreateAudioClient:   return "Could not create audio client"    // 0x5000008E
    case .slNullPointer:                    return "Null pointer"                     // 0x5000008F

    case .slCwxInvalidIndex:               return "CWX invalid endex"                // 0x50000090
    case .slCwxInsertFailed:               return "CWX insert failed"                // 0x50000091
    case .slClientDisconnectedByAnotherClient: return "Client disconnected by another client" // = 0x50000092
    case .slBadNtpRate:                    return "Bad NTP rate"                     // 0x50000093
    case .slInvalidIpv4Ip:                 return "Invalid IPV4 ip address"          // 0x50000094
    case .slClientDisconnectedByAbort:    return "Client disconnected by abort"     // 0x50000095
    case .slInvalidPttCmdInCwMessage:   return "Invalid PTT cmd in CW message"    // 0x50000096
    case .slUsbSerialNumberNotFound:     return "USB serial number not found"      // 0x50000097
    case .slInvalidCableType:              return "Invalid cable type"               // 0x50000098
    case .slInvalidFrequencyRange:         return "Invalid frequency range"          // 0x50000099
    case .slExceedsMaxCharLimit:          return "Exceeds max char limit"           // 0x5000009A
    case .slInvalidSourceType:             return "Invalid source type"              // 0x5000009B
    case .slInvalidOutputType:             return "Invalid output type"              // 0x5000009C
    case .slInvalidBcdBitValue:           return "Invalid BCD bit value"            // 0x5000009D
    case .slInvalidBitCable:               return "Invalid BIT cable"                // 0x5000009E
    case .slUsbCableDeleteFailed:         return "USB cable delete failed"          // 0x5000009F

    case .slUsbCableCantChangeInvalidType: return ""                              // 0x500000A0
    case .slCwxUnterminatedInlineCmd:     return ""                                 // 0x500000A1
    case .slCwxInvalidInlineCmd:          return ""                                 // 0x500000A2
    case .slInvalidSubscription:            return ""                                 // 0x500000A3

    case .slInvalidBinding:                 return "GUI Client bound to another Gui Client"      // 0x500000BE

    case .slRespUnknown:                    return "Response unknown"                 // 0x50001000

    case .slMysqlConnectionFail:           return "SQL connection fail"              // 0x50001001
    case .slMysqlLoginFail:                return "SQL login fail"                   // 0x50001002
    case .slMysqlNotConnected:             return "SQL not connected"                // 0x50001003
    case .slMysqlPcbAlreadyReg:           return "SQL pcb already registered"       // 0x50001004
    case .slMysqlPcbNotRegistered:        return "SQL pcb not registered"           // 0x50001005
    case .slMysqlPcbSnBlank:              return "SQL pcb serail number blank"      // 0x50001006
    case .slMysqlPcbSnTooLong:           return "SQL pcb serial number too long"   // 0x50001007
    case .slMysqlMnemonicBlank:            return "SQL mnemonic blank"               // 0x50001008
    case .slMysqlMnemonicTooLong:         return "SQL mnemonic too long"            // 0x50001009
    case .slMysqlPcbRevBlank:             return "SQL pcb rev blank"                // 0x5000100A
    case .slMysqlPcbRevTooLong:          return "SQL pcb rev too long"             // 0x5000100B
    case .slMysqlPcbModelBlank:           return "SQL pcb model blank"              // 0x5000100C
    case .slMysqlPcbModelTooLong:        return "SQL pcb model too long"           // 0x5000100D
    case .slMysqlBadTestid:                return "SQL bad test id"                  // 0x5000100E
    case .slMysqlPartDesigBlank:          return "SQL part desig blank"             // 0x5000100F

    case .slMysqlSwNameBlank:             return "SQL sw name blank"                // 0x50001010
    case .slMysqlSwVersionBlank:          return "SQL sw version blank"             // 0x50001011
    case .slMysqlBomRevBlank:             return "SQL bom rev blank"                // 0x50001012
    case .slMysqlBomRevTooLong:          return "SQL bom rev too long"             // 0x50001013
    case .slMysqlBomBlank:                 return "SQL bom blank"                    // 0x50001014
    case .slMysqlBomTooLong:              return "SQL bom too long"                 // 0x50001015
    case .slMysqlModelBlank:               return "SQL model blank"                  // 0x50001016
    case .slMysqlModelTooLong:            return "SQL model too long"               // 0x50001017

      // Warning
    case .slmWService:                      return "Service"                          // 0x31000001
    case .slmWNoTransmitter:               return "No transmitter"                   // 0x31000002
    case .slmWInterlock:                    return "Interlock"                        // 0x31000003
    case .slWNothingToSend:               return "Nothing to send"                  // 0x31000004
    case .slmWFpgaTempWarn:               return "FPGA temperature"                 // 0x31000005
    case .slWCwxNoMore:                   return "CWX no more"                      // 0x31000007
    case .slmWDefaultProfile:              return "Default profile"                  // 0x31000008
    case .slWAtuMaxPowerInterference:    return "ATU max power interference"       // 0x31000009

      // Info
    case .slmIClientConnected:             return "Client connected"                 // 0x10000001
    case .slmIUnknownClient:               return "Unknown client"                   // 0x10000002
    case .slICwxNothingToErase:          return "CWX Nothing to erase"             // 0x10000003
    }
  }
}
