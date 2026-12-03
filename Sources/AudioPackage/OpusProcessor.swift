//
//  OpusProcessor.swift
//  AudioFeature/OpusProcessor
//
//
//  Created by Douglas Adams on 5/16/24.
//

import AVFoundation
import Foundation

final public actor OpusProcessor {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  public init(_ ringBufferAsbd: AudioStreamBasicDescription, _ ringBuffer: RingBuffer) {
    self.ringBufferAsbd = ringBufferAsbd
    self.ringBuffer = ringBuffer
    
    // ----- Buffers -----
    // OPUS Float32, Host, 2 Channel, non-interleaved
    opusBuffer = AVAudioCompressedBuffer(format: AVAudioFormat(streamDescription: &self.opusAsbd)!, packetCapacity: 1, maximumPacketSize: RxAudioOutput.frameCountOpus)
    
    // PCM Float32, Host, 2 Channel, interleaved
    interleavedBuffer = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(streamDescription: &self.interleavedAsbd)!, frameCapacity: UInt32(RxAudioOutput.frameCountOpus))!
    interleavedBuffer.frameLength = UInt32(RxAudioOutput.frameCountOpus)

    // PCM Float32, Host, 2 Channel, non-interleaved
    nonInterleavedBuffer = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(streamDescription: &self.ringBufferAsbd)!, frameCapacity: UInt32(RxAudioOutput.frameCountOpus))!
    nonInterleavedBuffer.frameLength = UInt32(RxAudioOutput.frameCountOpus)

    // ----- Converters -----
    // Opus, UInt8, 2 channel -> PCM, Float32, Host, 2 channel, interleaved
    opusConverter = AVAudioConverter(from: AVAudioFormat(streamDescription: &self.opusAsbd)!,
                                     to: AVAudioFormat(streamDescription: &self.interleavedAsbd)!)!
    
    // PCM, Float32, Host, 2 channel, interleaved -> PCM, Float32, Host, 2 channel, non-interleaved
    deinterleaveConverter = AVAudioConverter(from: AVAudioFormat(streamDescription: &self.interleavedAsbd)!,
                                             to: AVAudioFormat(streamDescription: &self.ringBufferAsbd)!)!
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private properties
  
  // Opus, UInt8, 2 channel (buffer used to store incoming Opus encoded samples)
  private var opusAsbd = AudioStreamBasicDescription(mSampleRate: RxAudioOutput.sampleRate,
                                                     mFormatID: kAudioFormatOpus,
                                                     mFormatFlags: 0,
                                                     mBytesPerPacket: 0,
                                                     mFramesPerPacket: UInt32(RxAudioOutput.frameCountOpus),
                                                     mBytesPerFrame: 0,
                                                     mChannelsPerFrame: UInt32(RxAudioOutput.channelCount),
                                                     mBitsPerChannel: 0,
                                                     mReserved: 0)
  
  // PCM, Float32, Host, 2 channel, interleaved
  private var interleavedAsbd = AudioStreamBasicDescription(mSampleRate: RxAudioOutput.sampleRate,
                                                            mFormatID: kAudioFormatLinearPCM,
                                                            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian | kAudioFormatFlagIsPacked,
                                                            mBytesPerPacket: UInt32(MemoryLayout<Float>.size * RxAudioOutput.channelCount),
                                                            mFramesPerPacket: 1,
                                                            mBytesPerFrame: UInt32(MemoryLayout<Float>.size * RxAudioOutput.channelCount),
                                                            mChannelsPerFrame: UInt32(RxAudioOutput.channelCount),
                                                            mBitsPerChannel: UInt32(MemoryLayout<Float>.size * 8),
                                                            mReserved: 0)
  
  private let deinterleaveConverter: AVAudioConverter
  private var interleavedBuffer = AVAudioPCMBuffer()
  private var nonInterleavedBuffer = AVAudioPCMBuffer()
  private var opusBuffer = AVAudioCompressedBuffer()
  private let opusConverter: AVAudioConverter
  private let ringBuffer: RingBuffer
  private var ringBufferAsbd: AudioStreamBasicDescription

  // ----------------------------------------------------------------------------
  // MARK: - Public methods
  
  public func process(_ payload: [UInt8]) {
    // copy the payload data into an AVAudioCompressedBuffer
    let maxBytes = Int(opusBuffer.maximumPacketSize)
    let copyCount = min(payload.count, maxBytes)
    if copyCount > 0 {
      // Valid packet: copy the data and save the count
      memcpy(opusBuffer.data, payload, copyCount)
      opusBuffer.byteLength = UInt32(copyCount)
      opusBuffer.packetCount = AVAudioPacketCount(1)
      opusBuffer.packetDescriptions![0].mDataByteSize = opusBuffer.byteLength
    } else {
      // Missed or empty/oversized packet: create an empty frame
      opusBuffer.byteLength = 0
      opusBuffer.packetCount = AVAudioPacketCount(1)
      opusBuffer.packetDescriptions![0].mDataByteSize = 0
    }
    
    // Convert Opus UInt8 -> PCM Float32, Host, 2 channel, interleaved
    var error: NSError?

    // Prepare a Sendable copy of the compressed payload to avoid capturing non-Sendable pointers in a @Sendable closure.
    let byteLength = Int(opusBuffer.byteLength)
    let clampedLength = min(byteLength, Int(RxAudioOutput.frameCountOpus))

    // Copy opus bytes into a Data value, which is Sendable.
    let opusData: Data = {
      if clampedLength > 0 {
        return Data(bytes: opusBuffer.data, count: clampedLength)
      } else {
        return Data()
      }
    }()

    var opusAsbdCopy = self.opusAsbd
    let opusFormat = AVAudioFormat(streamDescription: &opusAsbdCopy)!

    var supplied = false
    _ = opusConverter.convert(to: interleavedBuffer, error: &error, withInputFrom: { (_, outputStatus) -> AVAudioBuffer? in
      if supplied {
        outputStatus.pointee = .noDataNow
        return nil
      }
      supplied = true

      // Recreate a temporary compressed buffer and fill it from the raw bytes.
      let temp = AVAudioCompressedBuffer(format: opusFormat, packetCapacity: 1, maximumPacketSize: max(clampedLength, 1))
      if clampedLength > 0 {
        opusData.withUnsafeBytes { src in
          if let srcBase = src.baseAddress {
            memcpy(temp.data, srcBase, clampedLength)
          }
        }
      }
      temp.byteLength = UInt32(clampedLength)
      temp.packetCount = 1
      temp.packetDescriptions![0].mDataByteSize = temp.byteLength

      outputStatus.pointee = .haveData
      return temp
    })
    
#if DEBUG
    if let error { print("OpusProcessor: Opus conversion error: \(error)") }
#endif
    
    do {
      try deinterleaveConverter.convert(to: nonInterleavedBuffer, from: interleavedBuffer)
      // append the data to the Ring buffer
      ringBuffer.enque(nonInterleavedBuffer.mutableAudioBufferList, nonInterleavedBuffer.frameLength)
    } catch {
#if DEBUG
      print("OpusProcessor: Deinterleave conversion error = \(error)")
#endif
    }
  }
}

