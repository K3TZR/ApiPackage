//
//  RxAudioOutput.swift
//  AudioFeature/RxAudioOutput
//
//  Created by Douglas Adams on 11/29/23.
//  Copyright © 2023 Douglas Adams. All rights reserved.
//

import AVFoundation
import Foundation

// import SharedFeature
// import VitaFeature

//  DATA FLOW (Opus compressed)
//
//  Audio Processor  ->  OpusProcessor ->  Ring Buffer   ->  Output device
//
//                   [UInt8]           [Float]           [Float]        set by hardware
//
//                   opus              pcmFloat32        pcmFloat32
//                   24_000            24_000            24_000
//                   2 channels        2 channels        2 channels
//                                     non-interleaved   non-interleaved

//  DATA FLOW (Non compressed)
//
//  Audio Processor  ->  PcmProcessor  ->  Ring Buffer   ->  -> Output device
//
//                   [Float]           [Float]           [Float]        set by hardware
//
//                   pcmFloat32        pcmFloat32        pcmFloat32
//                   24_000            24_000            24_000
//                   2 channels        2 channels        2 channels
//                   interleaved       non-interleaved   non-interleaved

// public final class RxAudioOutput: AudioProcessor {
/// Plays received Opus or PCM audio through an `AVAudioEngine`.
///
/// The output owns a shared ring buffer and lazily creates a processor for each
/// input format when that format is first submitted. Processors convert input
/// to the ring-buffer format. An audio source node reads the buffer and feeds
/// the engine's main mixer using noninterleaved stereo Float32 PCM at 24 kHz.
///
/// Call ``start()`` to configure and start the engine, submit payloads with
/// ``audioProcessor(_:_:)``, and call ``stop()`` to stop playback. Input
/// processing is scheduled in separate tasks and is not tied to the active
/// state; stopping playback does not cancel those tasks.
///
/// The actor isolates its own state, but the audio render callback and the
/// processor actors access the shared ring buffer separately. Callers must
/// respect the ring buffer's concurrency requirements. Selecting both input
/// formats can create two independent producers for the same buffer.
public actor RxAudioOutput {
  // ----------------------------------------------------------------------------
  // MARK: - Public properties

  /// Whether this instance considers the audio engine active.
  ///
  /// ``start()`` sets this to true after a successful engine start and
  /// ``stop()`` sets it to false. This property is publicly mutable, so
  /// changing it directly can make it differ from the engine's actual state.
  public var active = false
//  public var streamId: UInt32?

  // ----------------------------------------------------------------------------
  // MARK: - Public Static properties

  /// Sample rate used by the receive-audio formats, in hertz.
  public static let sampleRate: Double = 24_000
  /// Opus frame count used when configuring the compressed-audio processor.
  public static let frameCountOpus = 240
  /// PCM frame count requested when the PCM processor enqueues output.
  public static let frameCountPcm = 128
  /// Number of channels in the receive-audio formats.
  public static let channelCount = 2

  // ----------------------------------------------------------------------------
  // MARK: - Private properties

  /// Engine that connects the source node to the main mixer.
  private var _engine = AVAudioEngine()
  /// Opus converter, created on the first compressed payload.
  private var _opusProcessor: OpusProcessor!
  /// PCM converter, created on the first uncompressed payload.
  private var _pcmProcessor: PcmProcessor!
  /// Shared destination for converted audio and source for the render callback.
  private var _ringBuffer: RingBuffer!

  /// Ring-buffer format: noninterleaved stereo Float32 PCM at the sample rate.
  private var _ringBufferAsbd = AudioStreamBasicDescription(mSampleRate: RxAudioOutput.sampleRate,
                                                            mFormatID: kAudioFormatLinearPCM,
                                                            mFormatFlags: kAudioFormatFlagIsFloat
                                                              | kAudioFormatFlagIsNonInterleaved,
                                                            mBytesPerPacket: UInt32(MemoryLayout<Float>.size ),
                                                            mFramesPerPacket: 1,
                                                            mBytesPerFrame: UInt32(MemoryLayout<Float>.size ),
                                                            mChannelsPerFrame: UInt32(RxAudioOutput.channelCount),
                                                            mBitsPerChannel: UInt32(MemoryLayout<Float>.size  * 8),
                                                            mReserved: 0)
  /// Source node installed in the engine while playback is active.
  private var _srcNode: AVAudioSourceNode!

  // ----------------------------------------------------------------------------
  // MARK: - Initialization

//  public init(_ streamId: UInt32) {
//    self.streamId = streamId
  /// Creates the ring buffer without starting the engine or input processors.
  public init() {
    _ringBuffer = RingBuffer(_ringBufferAsbd)
//    _opusProcessor = OpusProcessor(_ringBufferAsbd, _ringBuffer)
//    _pcmProcessor = PcmProcessor(_ringBufferAsbd, _ringBuffer)
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public methods

  /// Clears buffered audio, attaches a source node, and starts the engine.
  ///
  /// If ``active`` is already true, this method returns immediately. The
  /// source node dequeues requested frames from the shared ring buffer and
  /// returns `noErr`. The ring-buffer wrapper does not report a short read or
  /// fill the remainder of the output with silence.
  ///
  /// The audio format is force-unwrapped. If starting the engine throws,
  /// `active` remains false; the method does not explicitly detach the node
  /// attached earlier in the attempt.
  ///
  /// - Throws: An error from `AVAudioEngine.start()`.
  public func start() throws {
    // Prevent multiple starts
    guard !active else { return }

    // Empty the Ring Buffer
    _ringBuffer.clear()

    // The render callback runs on an audio thread, outside this actor.
    _srcNode = Self.makeSourceNode(ringBuffer: _ringBuffer)

    // Setup the Engine
    _engine.attach(_srcNode)
    let format = AVAudioFormat(
      commonFormat: .pcmFormatFloat32,
      sampleRate: RxAudioOutput.sampleRate,
      channels: AVAudioChannelCount(RxAudioOutput.channelCount),
      interleaved: false
    )!
    _engine.connect(_srcNode, to: _engine.mainMixerNode, format: format)

    // Start the Engine
    try _engine.start()
    active = true
  }

  private nonisolated static func makeSourceNode(ringBuffer: RingBuffer) -> AVAudioSourceNode {
    AVAudioSourceNode { _, _, frameCount, audioBufferList in
      ringBuffer.deque(audioBufferList, frameCount)
      return noErr
    }
  }

  /// Stops the engine and detaches the source node when marked active.
  ///
  /// If ``active`` is false, this method does nothing. It does not clear
  /// the ring buffer, discard processors, or cancel processing tasks already
  /// scheduled by ``audioProcessor(_:_:)``.
  public func stop() {
    guard active else { return }

    // Stop processing
    _engine.stop()

    // Detach and clear source node
    if let node = _srcNode {
      _engine.detach(node)
      _srcNode = nil
    }

    active = false
  }

  // ----------------------------------------------------------------------------
  // MARK: - Public Audio Processor protocol method

  /// Schedules processing of a received remote-audio payload.
  ///
  /// Compressed payloads use a lazily created ``OpusProcessor``;
  /// uncompressed payloads use a lazily created ``PcmProcessor`` with its
  /// default bandwidth setting. Each call creates a task and returns without
  /// waiting for conversion or enqueueing. Calls are accepted even when the
  /// engine is not active, and separately scheduled tasks do not provide a
  /// documented payload-order guarantee.
  ///
  /// - Parameters:
  ///   - payloadData: Bytes of one compressed or uncompressed audio payload.
  ///   - isCompressed: True for Opus; false for PCM. The default is true.
  public func audioProcessor(_ payloadData: [UInt8], _ isCompressed: Bool = true) {

    if isCompressed {
      // OPUS Compressed RemoteRxAudio
      if _opusProcessor == nil { _opusProcessor = OpusProcessor(_ringBufferAsbd, _ringBuffer) }
      Task { await _opusProcessor.process(payloadData) }

    } else {
      // UN-Compressed RemoteRxAudio
      if _pcmProcessor == nil { _pcmProcessor = PcmProcessor(_ringBufferAsbd, _ringBuffer) }
      Task { await _pcmProcessor.process(payloadData) }
    }
  }
}
