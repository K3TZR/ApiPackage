//
//  FlexErrors.swift
//  FlexApiFeature/FlexErrors
//
//  Created by Douglas Adams on 12/23/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import Foundation

/// Enum of all possible Error codes returned by the Radio
public enum FlexErrors: UInt32, CaseIterable, CustomStringConvertible {

  // MARK: - Fatal Errors
  case slmFMaxClients                              = 0xF3000001
  case slmFFpgaTempErr                            = 0xF3000002
  case slmFRevPowerErr                            = 0xF3000003
  /// This is a bogus error displayed on a stolen radio
  case slmFOvertemp                                 = 0xF3000004

  // MARK: - Error
  case slError                                       = 0xE2000000

  // MARK: - Error Base
  case slNoFoundationRcvr                          = 0x50000001
  case slLicenseNoSliceAvail                      = 0x50000002
  case slErrorAllSlicesInUse                     = 0x50000003
  case slErrorSliceParam                           = 0x50000004
  case slMallocFailSignalChain                    = 0x50000005
  case slMallocFailDspProcess                     = 0x50000006
  case slNoScuAvailable                            = 0x50000007
  case slScuNotInUse                              = 0x50000008
  case slNoFoundationRxAvailable                  = 0x50000009
  case slFoundationRxNotInUse                    = 0x5000000a
  case slOutOfMemory                               = 0x5000000b
  case slFrequencyOutOfRange                      = 0x5000000c
  case slInvalidSliceReceiver                      = 0x5000000d
  case slInvalidFoundationRx                       = 0x5000000e
  case slInvalidDspProcess                         = 0x5000000f

  case slInvalidSignalChain                        = 0x50000010
  case slFrequencyTooHigh                          = 0x50000011
  case slNyquistMismatch                            = 0x50000012
  case slBadCommand                                 = 0x50000013
  case slUnknownCommand                             = 0x50000015
  case slMalformedCommand                           = 0x50000016
  case slNoSub                                      = 0x50000017
  case slBadScuNumber                              = 0x50000018
  case slUnknownPreamp                              = 0x50000019
  case slNullPointerInSigChain                   = 0x5000001A
  case slRefCountUnderflow                         = 0x5000001B
  case slInvalidMinimixerRx                        = 0x5000001C
  case slNoMinimixer                                = 0x5000001D
  case slSharedMinimixer                            = 0x5000001E
  case slNoMinimixerInRange                       = 0x5000001F

  case slMmxLimitReached                           = 0x50000020
  case slSecurityFault                              = 0x50000021
  case slRecahedMmxLimit                           = 0x50000022
  case slFoundationMmxLimit                        = 0x50000023
  case slAudioClientNotFound                      = 0x50000024
  case slAudioClientStreamIdNotFound            = 0x50000025
  case slAudioClientGainInvalid                   = 0x50000026
  case slAudioClientPanInvalid                    = 0x50000027
  case slSliceReceiverNotInUse                   = 0x50000028
  case slClientStreamIdNotFound                  = 0x50000029
  case slUnknownAntPort                            = 0x5000002A
  case slInvalidNumericValue                       = 0x5000002B
  case slIncorrectNumParams                        = 0x5000002C
  case slBadField                                   = 0x5000002D
  case slNoSubscription                             = 0x5000002E
  case slUnimplementedMode                          = 0x5000002F

  case slSignalChainError                          = 0x50000030
  case slRfgainOutOfRange                         = 0x50000031
  case slBadMode                                    = 0x50000032
  case slParamOutOfRange                          = 0x50000033
  case slBadMeter                                   = 0x50000034
  case slLowLevel                                   = 0x50000035
  case slInvalidMeter                               = 0x50000036
  case slTerminate                                   = 0x50000037
  case slNoCommand                                  = 0x50000038
  case slFftFpsOutOfRange                        = 0x50000039
  case slCloseClient                                = 0x5000003A
  case slTxscInvalidToneIndex                     = 0x5000003B
  case slInvalidTxAntenna                          = 0x5000003C
  case slTxNotSupported                            = 0x5000003D
  case slBadAdcSource                              = 0x5000003E
  case slBadCalTableType                          = 0x5000003F

  case slBadCalTablePoints                        = 0x50000040
  case slCalTableReadFail                         = 0x50000041
  case slNotReadyToTransmit                       = 0x50000042
  case slNoTransmitter                              = 0x50000043
  case slInvalidTunePower                          = 0x50000044
  case slUncalibratedPower                          = 0x50000045
  case slBite2Fault                                 = 0x50000046
  case slCalibrationWriteFail                      = 0x50000047
  case slInvalidRfPower                            = 0x50000048
  case slReadEmptyCalTable                        = 0x50000049
  case slInvalidAdl5201Device                      = 0x5000004A
  case slInvalidMicLevel                           = 0x5000004B
  case slInvalidAlsaControlName                   = 0x5000004C
  case slInvalidOscIndex                           = 0x5000004D
  case slInvalidBoolean                             = 0x5000004E
  case slInvalidBiasCalTarget                     = 0x5000004F

  case slInvalidPaClass                            = 0x50000050
  case slMclInitFailure                            = 0x50000051
  case slUnexpectedFileSize                        = 0x50000052
  case slFileServerBusy                            = 0x50000053
  case slInvalidTxEqStage                         = 0x50000054
  case slInvalidRxEqStage                         = 0x50000055
  case slInvalidFilter                              = 0x50000056
  case slStorageNotInitialized                     = 0x50000057
  case slPttTimeout                                 = 0x50000058
  case slInvalidStreamId                           = 0x50000059

  case slNoChangeAntInTx                         = 0x50000060
  case slInvalidDspAlgForMode                    = 0x50000061
  case slInvalidClient                              = 0x50000062
  case slInvalidFrequency                           = 0x50000063
  case slNoIpOrPort                               = 0x50000064
  case slInvalidDaxChannel                         = 0x50000065
  // case SL_NO_DAX_TX                                   = 0x50000066 // seems to be a duplication ???
  case slInvalidDaxIqChannel                      = 0x50000066
  case slInvalidDaxIqRate                         = 0x50000067
  case slSliceIsLocked                             = 0x50000068
  case slFrequencyTooLow                           = 0x50000069
  case slFullDuplexNotAvailable                   = 0x5000006A
  case slDaxiqDuplexNotAvailable                  = 0x5000006B
  case slInvalidBandForPersistence                = 0x5000006C
  case slLoopNotValidForModel                    = 0x5000006D
  case slmInvalidClientNotPan                     = 0x5000006E
  case slNoValidClient                             = 0x5000006F

  case slExcessTxCompressionFail                  = 0x50000070
  case slNoRecordedData                            = 0x50000071
  case slBadEcoTableType                          = 0x50000072
  case slEmptyEcoTable                             = 0x50000073
  case slFullEcoTable                              = 0x50000074
  case slBadEcoNumber                              = 0x50000075
  case slEcoNotFound                               = 0x50000076
  case slNoHeadlessSlcs                            = 0x50000077
  case slInvalidProfile                             = 0x50000078
  case slInvalidCmdWhileXmit                      = 0x50000079
  case slCwxBadMacro                               = 0x5000007A
  case slCwxBufferOverflow                         = 0x5000007B
  case slXvtrNotFound                              = 0x5000007C
  case slXvtrCreateFail                            = 0x5000007D
  case slXvtrDeleted                                = 0x5000007E
  case slDiversityAntMismatch                      = 0x5000007F

  case slInvalidDatabaseSchemaVersion             = 0x50000080
  case slInvalidWaveform                            = 0x50000081
  case slResponseWithoutCommand                    = 0x50000082
  case slUnableToSendResponse                     = 0x50000083
  case slInvalidMemoryIndex                        = 0x50000084
  case slInvalidCmdForMode                        = 0x50000085
  case slLockNotFound                              = 0x50000086
  case slKeepaliveFail                              = 0x50000087
  case slRemoveClient                               = 0x50000088
  case slClientClosedSocket                        = 0x50000089
  case slInvalidAtuProfileId                      = 0x5000008A
  case slInvalidAtuProfileName                    = 0x5000008B
  case slAtuProfileNameAlreadyExists             = 0x5000008C
  case slInvalidEinterlock                          = 0x5000008D
  case slCouldNotCreateAudioClient               = 0x5000008E
  case slNullPointer                                = 0x5000008F

  case slCwxInvalidIndex                           = 0x50000090
  case slCwxInsertFailed                           = 0x50000091
  case slClientDisconnectedByAnotherClient       = 0x50000092
  case slBadNtpRate                                = 0x50000093
  case slInvalidIpv4Ip                             = 0x50000094
  case slClientDisconnectedByAbort                = 0x50000095
  case slInvalidPttCmdInCwMessage               = 0x50000096
  case slUsbSerialNumberNotFound                 = 0x50000097
  case slInvalidCableType                          = 0x50000098
  case slInvalidFrequencyRange                     = 0x50000099
  case slExceedsMaxCharLimit                      = 0x5000009A
  case slInvalidSourceType                         = 0x5000009B
  case slInvalidOutputType                         = 0x5000009C
  case slInvalidBcdBitValue                       = 0x5000009D
  case slInvalidBitCable                           = 0x5000009E
  case slUsbCableDeleteFailed                     = 0x5000009F

  case slUsbCableCantChangeInvalidType          = 0x500000A0
  case slCwxUnterminatedInlineCmd                 = 0x500000A1
  case slCwxInvalidInlineCmd                      = 0x500000A2
  case slInvalidSubscription                        = 0x500000A3

  case slInvalidBinding                             = 0x500000BE

  case slRespUnknown                                = 0x50001000

  case slMysqlConnectionFail                       = 0x50001001
  case slMysqlLoginFail                            = 0x50001002
  case slMysqlNotConnected                         = 0x50001003
  case slMysqlPcbAlreadyReg                       = 0x50001004
  case slMysqlPcbNotRegistered                    = 0x50001005
  case slMysqlPcbSnBlank                          = 0x50001006
  case slMysqlPcbSnTooLong                       = 0x50001007
  case slMysqlMnemonicBlank                        = 0x50001008
  case slMysqlMnemonicTooLong                     = 0x50001009
  case slMysqlPcbRevBlank                         = 0x5000100A
  case slMysqlPcbRevTooLong                      = 0x5000100B
  case slMysqlPcbModelBlank                       = 0x5000100C
  case slMysqlPcbModelTooLong                    = 0x5000100D
  case slMysqlBadTestid                            = 0x5000100E
  case slMysqlPartDesigBlank                      = 0x5000100F

  case slMysqlSwNameBlank                         = 0x50001010
  case slMysqlSwVersionBlank                      = 0x50001011
  case slMysqlBomRevBlank                         = 0x50001012
  case slMysqlBomRevTooLong                      = 0x50001013
  case slMysqlBomBlank                             = 0x50001014
  case slMysqlBomTooLong                          = 0x50001015
  case slMysqlModelBlank                           = 0x50001016
  case slMysqlModelTooLong                        = 0x50001017

  // MARK: - Warning
  case slmWService                                  = 0x31000001
  case slmWNoTransmitter                           = 0x31000002
  case slmWInterlock                                = 0x31000003
  case slWNothingToSend                           = 0x31000004
  case slmWFpgaTempWarn                           = 0x31000005
  case slWCwxNoMore                               = 0x31000007
  case slmWDefaultProfile                          = 0x31000008
  case slWAtuMaxPowerInterference                = 0x31000009

  // MARK: - Info
  case slmIClientConnected                         = 0x10000001
  case slmIUnknownClient                           = 0x10000002
  case slICwxNothingToErase                      = 0x10000003

}

/// Namespace enum for FlexError utility functions
public enum FlexError {

  /// Logs a Flex error based on the given error code and message text.
  ///
  /// - Parameters:
  ///   - errorCode: The error code from the API response in hexadecimal string format.
  ///   - msgText: The message text from the API response.
  public static func logError(errorCode: String, msgText: String) {
    guard let number = UInt32(errorCode, radix: 16) else {
      apiLog(.info, "FlexMsg: code <\(errorCode)> message <\(msgText)>")
      return
    }

    switch number {
    case 0x10000001...0x10000003:
      apiLog(.info, "FlexMsg: code <\(errorCode)> message <\(msgText)>")

    case 0x31000001...0x31000009:
      if let error = FlexErrors(rawValue: number) {
        apiLog(.warning, "FlexError: errorCode <\(errorCode)> description <\(error.description)> message <\(msgText)>")
      } else {
        apiLog(.warning, "FlexError: errorCode <\(errorCode)> description <Unknown error> message <\(msgText)>")
      }

    case 0x50000001...0x500000A3,
         0x500000BE...0x500000BE,
         0x50001000...0x50001017,
         0xE2000000,
         0xF3000001...0xF3000004:
      if let error = FlexErrors(rawValue: number) {
        apiLog(.error, "FlexError: errorCode <\(errorCode)> description <\(error.description)> message <\(msgText)>")
      } else {
        apiLog(.error, "FlexError: errorCode <\(errorCode)> description <Unknown error> message <\(msgText)>")
      }

    default:
      apiLog(.info, "FlexMsg: code <\(errorCode)> message <\(msgText)>")
    }
  }

  /// Returns a description string for the given error code.
  ///
  /// - Parameter errorCode: The error code from the API response in hexadecimal string format.
  /// - Returns: A human-readable error description or "Unknown error" if the code is not recognized.
  public static func description(_ errorCode: String) -> String {
    guard let number = UInt32(errorCode, radix: 16) else {
      return "Unknown error"
    }

    if let error = FlexErrors(rawValue: number) {
      return error.description
    }

    return "Unknown error"
  }
}
