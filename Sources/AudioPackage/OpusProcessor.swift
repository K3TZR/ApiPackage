//
//  OpusProcessor.swift
//  AudioFeature/OpusProcessor
//
//
//  Created by Douglas Adams on 5/16/24.
//

import AVFoundation
import Foundation

/// Decodes Opus receive-audio payloads and writes PCM frames to a ring buffer.
///
/// Processing uses two conversion stages: Opus to interleaved Float32 PCM,
/// followed by conversion to the supplied ring-buffer format. The configured
/// input and intermediate formats use ``RxAudioOutput/sampleRate``,
/// ``RxAudioOutput/channelCount``, and
/// ``RxAudioOutput/frameCountOpus`` (24 kHz, two channels, and 240 frames
/// per packet with the current constants).
///
/// The actor serializes calls to ``process(_:)`` and access to its own
/// converters and buffers. The ring buffer is shared separately; callers must
/// ensure its producer, consumer, and lifecycle requirements are respected.
final public actor OpusProcessor {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization

  /// Creates the buffers and converters used to decode into a ring buffer.
  ///
  /// The output description should match the supplied ring buffer. The
  /// receive-audio path uses noninterleaved stereo Float32 PCM at 24 kHz.
  /// Audio formats, buffers, and converters are force-unwrapped during setup,
  /// so an unsupported or invalid description can cause a runtime failure.
  ///
  /// - Parameters:
  ///   - ringBufferAsbd: Audio stream description for the converter's output.
  ///   - ringBuffer: Destination for converted audio buffer lists.
  public init(_ ringBufferAsbd: AudioStreamBasicDescription, _ ringBuffer: RingBuffer) {
    self.ringBufferAsbd = ringBufferAsbd
    self.ringBuffer = ringBuffer

    // ----- Buffers -----
    // Compressed Opus input, one packet per buffer.
    opusBuffer = AVAudioCompressedBuffer(
      format: AVAudioFormat(streamDescription: &self.opusAsbd)!,
      packetCapacity: 1, maximumPacketSize: RxAudioOutput.frameCountOpus
    )

    // PCM Float32, Host, 2 Channel, interleaved
    interleavedBuffer = AVAudioPCMBuffer(
      pcmFormat: AVAudioFormat(streamDescription: &self.interleavedAsbd)!,
      frameCapacity: UInt32(RxAudioOutput.frameCountOpus)
    )!
    interleavedBuffer.frameLength = UInt32(RxAudioOutput.frameCountOpus)

    // PCM Float32, Host, 2 Channel, non-interleaved
    nonInterleavedBuffer = AVAudioPCMBuffer(
      pcmFormat: AVAudioFormat(streamDescription: &self.ringBufferAsbd)!,
      frameCapacity: UInt32(RxAudioOutput.frameCountOpus)
    )!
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

  // Opus stream description used to construct compressed input buffers.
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
                                                            mFormatFlags: kAudioFormatFlagIsFloat
                                                              | kAudioFormatFlagsNativeEndian
                                                              | kAudioFormatFlagIsPacked,
                                                            mBytesPerPacket: UInt32(
                                                              MemoryLayout<Float>.size * RxAudioOutput.channelCount),
                                                            mFramesPerPacket: 1,
                                                            mBytesPerFrame: UInt32(
                                                              MemoryLayout<Float>.size * RxAudioOutput.channelCount),
                                                            mChannelsPerFrame: UInt32(RxAudioOutput.channelCount),
                                                            mBitsPerChannel: UInt32(MemoryLayout<Float>.size * 8),
                                                            mReserved: 0)

  /// Converts the interleaved PCM result into the ring-buffer format.
  private let deinterleaveConverter: AVAudioConverter
  /// Intermediate PCM buffer produced by the Opus converter.
  private var interleavedBuffer = AVAudioPCMBuffer()
  /// Converted PCM buffer passed to the ring buffer.
  private var nonInterleavedBuffer = AVAudioPCMBuffer()
  /// Single-packet buffer holding the accepted compressed payload bytes.
  private var opusBuffer = AVAudioCompressedBuffer()
  /// Converts compressed Opus input to interleaved PCM.
  private let opusConverter: AVAudioConverter
  /// Shared destination for converted frames.
  private let ringBuffer: RingBuffer
  /// Output format used when creating the destination buffer and converter.
  private var ringBufferAsbd: AudioStreamBasicDescription

  // ----------------------------------------------------------------------------
  // MARK: - Public methods

  /// Converts one compressed payload and attempts to enqueue its PCM output.
  ///
  /// The payload is copied into a single-packet compressed buffer. Input
  /// longer than the buffer's maximum packet size is truncated; an empty
  /// payload is supplied as a zero-length packet. A temporary compressed
  /// buffer is then supplied once to the Opus converter.
  ///
  /// After the Opus conversion call, the method attempts PCM conversion and,
  /// on success, enqueues the resulting audio buffer list. An Opus conversion
  /// error is printed only in debug builds and does not prevent that second
  /// conversion attempt. A PCM conversion error is likewise printed only in
  /// debug builds and prevents enqueueing. No error or enqueue result is
  /// returned to the caller.
  ///
  /// - Parameter payload: Bytes of one Opus packet.
  public func process(_ payload: [UInt8]) {
    preparePayload(payload)

    // Convert Opus UInt8 -> PCM Float32, Host, 2 channel, interleaved
    var error: NSError?

    // Copy the compressed payload to avoid capturing non-Sendable pointers.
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
    _ = opusConverter.convert(
      to: interleavedBuffer, error: &error, withInputFrom: { (_, outputStatus) -> AVAudioBuffer? in
      if supplied {
        outputStatus.pointee = .noDataNow
        return nil
      }
      supplied = true

      // Recreate a temporary compressed buffer and fill it from the raw bytes.
      let temp = AVAudioCompressedBuffer(
        format: opusFormat, packetCapacity: 1, maximumPacketSize: max(clampedLength, 1)
      )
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

  private func preparePayload(_ payload: [UInt8]) {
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
      // Supply an empty packet when there are no payload bytes.
      opusBuffer.byteLength = 0
      opusBuffer.packetCount = AVAudioPacketCount(1)
      opusBuffer.packetDescriptions![0].mDataByteSize = 0
    }
  }
}
