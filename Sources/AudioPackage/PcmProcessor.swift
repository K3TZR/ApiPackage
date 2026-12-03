//
//  PcmProcessor.swift
//  AudioFeature/PcmProcessor
//
//
//  Created by Douglas Adams on 5/16/24.
//

import AVFoundation
import Foundation

//import SharedFeature


/// Converts uncompressed receive-audio payloads for a shared ring buffer.
///
/// Normal-bandwidth input is treated as interleaved, big-endian stereo
/// Float32 PCM. Reduced-bandwidth input is treated as big-endian mono Int16,
/// converted to Float32, and copied to both output channels. The configured
/// sample rate and channel count come from ``RxAudioOutput``; the current
/// values are 24 kHz and two channels.
///
/// The actor serializes its own processing and converter state. The supplied
/// ring buffer is shared separately, so callers must respect its producer,
/// consumer, and lifecycle requirements.
final public actor PcmProcessor {
//final public class PcmProcessor {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates PCM buffers and a converter for the ring-buffer format.
  ///
  /// The output description should match the supplied ring buffer. The
  /// receive-audio path uses noninterleaved stereo Float32 PCM. Audio formats,
  /// buffers, and the converter are force-unwrapped during setup; an invalid
  /// or unsupported description can cause a runtime failure.
  ///
  /// - Parameters:
  ///   - ringBufferAsbd: Audio stream description for the output buffer.
  ///   - ringBuffer: Destination for processed audio frames.
  public init(_ ringBufferAsbd: AudioStreamBasicDescription, _ ringBuffer: RingBuffer) {
    self.ringBufferAsbd = ringBufferAsbd
    self.ringBuffer = ringBuffer

    // Float32, BigEndian, 2 Channel, interleaved
    interleavedBuffer = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(streamDescription: &interleavedBigEndianAsbd)!, frameCapacity: UInt32(RxAudioOutput.frameCountPcm * RxAudioOutput.channelCount))!
    interleavedBuffer.frameLength = interleavedBuffer.frameCapacity

    // Output buffer in the supplied ring-buffer format.
    nonInterleavedBuffer = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(streamDescription: &self.ringBufferAsbd)!, frameCapacity: UInt32(RxAudioOutput.frameCountPcm * RxAudioOutput.channelCount))!
    nonInterleavedBuffer.frameLength = nonInterleavedBuffer.frameCapacity

    // PCM, Float32, BigEndian, 2 channel, interleaved -> PCM, Float32, Host, 2 channel, non-interleaved
    interleaveConverter = AVAudioConverter(from: AVAudioFormat(streamDescription: &interleavedBigEndianAsbd)!,
                                           to: AVAudioFormat(streamDescription: &self.ringBufferAsbd)!)!
  }

  // ----------------------------------------------------------------------------
  // MARK: - Private properties
  
  // PCM, Float32, BigEndian, 2 channel, interleaved
  private var interleavedBigEndianAsbd = AudioStreamBasicDescription(mSampleRate: RxAudioOutput.sampleRate,
                                                                     mFormatID: kAudioFormatLinearPCM,
                                                                     mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsBigEndian,
                                                                     mBytesPerPacket: UInt32(MemoryLayout<Float>.size * RxAudioOutput.channelCount),
                                                                     mFramesPerPacket: 1,
                                                                     mBytesPerFrame: UInt32(MemoryLayout<Float>.size * RxAudioOutput.channelCount),
                                                                     mChannelsPerFrame: UInt32(RxAudioOutput.channelCount),
                                                                     mBitsPerChannel: UInt32(MemoryLayout<Float>.size * 8),
                                                                     mReserved: 0)

  /// Buffer for the incoming interleaved big-endian Float32 samples.
  private var interleavedBuffer: AVAudioPCMBuffer
  /// Converts normal-bandwidth input to the ring-buffer format.
  private let interleaveConverter: AVAudioConverter
  /// Output buffer passed to the ring buffer.
  private var nonInterleavedBuffer: AVAudioPCMBuffer
  /// Shared destination for processed frames.
  private var ringBuffer: RingBuffer
  /// Description used to create the output buffer and converter.
  private var ringBufferAsbd: AudioStreamBasicDescription

  /// Scale applied to each signed Int16 sample in reduced-bandwidth input.
  private let oneOverMax: Float = 1.0 / Float(Int16.max)

  // ----------------------------------------------------------------------------
  // MARK: - Public methods
  
  /// Processes one PCM payload and attempts to enqueue a fixed number of frames.
  ///
  /// In normal-bandwidth mode, the method copies the bytes into the
  /// interleaved input buffer and attempts conversion to the output format.
  /// In reduced-bandwidth mode, it reads complete big-endian Int16 samples,
  /// scales each by `1 / Int16.max`, and copies the resulting mono samples
  /// to both output channels. An odd trailing byte is not processed as a
  /// sample.
  ///
  /// The caller must supply data that fits the allocated buffers and matches
  /// the chosen format. The implementation does not check payload size before
  /// copying, and the reduced-bandwidth path accesses the payload as
  /// `UInt16` values. It always asks the ring buffer to enqueue
  /// ``RxAudioOutput/frameCountPcm`` frames, including after a normal-mode
  /// conversion error. Conversion errors are currently ignored, and no error
  /// or enqueue result is returned.
  ///
  /// - Parameters:
  ///   - payload: Encoded PCM sample bytes for one input payload.
  ///   - reducedBandwidth: Use mono Int16 conversion when true; otherwise
  ///     process interleaved stereo Float32.
  public func process(_ payload: [UInt8], reducedBandwidth: Bool = false) {
    
    if reducedBandwidth {
      // Reduced Bandwidth - Int16, BigEndian, 1 Channel
      var floatPayload = [Float](repeating: 0, count: payload.count / MemoryLayout<Int16>.size)
      
      payload.withUnsafeBytes { (payloadPtr) in
        // Int16 Mono Samples
        // get a pointer to the data in the payload
        let uint16Ptr = payloadPtr.bindMemory(to: UInt16.self)
        
        for i in 0..<payload.count / MemoryLayout<Int16>.size {
          let uintVal = CFSwapInt16BigToHost(uint16Ptr[i])
          // convert to Float
          let floatVal = Float(Int16(bitPattern: uintVal)) * oneOverMax
          // populate non-interleaved array of Float32
          floatPayload[i] = floatVal
        }
      }
      // reduced BW is mono, copy same data to Left & right channels
      memcpy(nonInterleavedBuffer.floatChannelData![0], floatPayload, floatPayload.count * MemoryLayout<Float>.size)
      memcpy(nonInterleavedBuffer.floatChannelData![1], floatPayload, floatPayload.count * MemoryLayout<Float>.size)
      
    } else {
      // Normal Bandwidth - Float, BigEndian, 2 Channel, interleaved
      // copy the data to the buffer
      memcpy(interleavedBuffer.floatChannelData![0], payload, payload.count)
      
      do {
        try interleaveConverter.convert(to: nonInterleavedBuffer, from: interleavedBuffer)
      } catch {
//        log.error("PcmProcessor: Interleave conversion error = \(error)")
      }
    }
    // append the data to the Ring buffer
    ringBuffer.enque(nonInterleavedBuffer.mutableAudioBufferList, UInt32(RxAudioOutput.frameCountPcm))
  }
}
