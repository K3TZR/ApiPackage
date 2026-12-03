//
//  RingBuffer.swift
//  AudioFeature/RingBuffer
//
//
//  Created by Douglas Adams on 5/16/24.
//

import AVFoundation
import Foundation

import RingBufferPackage

/// Wraps a circular buffer for audio buffer lists in one fixed format.
///
/// The receive-audio path uses this buffer to pass PCM frames from a processor
/// to an audio output callback. Its requested capacity is based on twenty
/// Opus-sized stereo Float32 blocks plus metadata allowance; the underlying
/// allocator may round the allocation size.
///
/// The underlying circular buffer is designed for one producer and one
/// consumer. The `@unchecked Sendable` annotation asks Swift to trust the
/// caller; it does not add synchronization. This wrapper also passes its
/// stored format and buffer by mutable pointer to C, so the underlying
/// single-producer/single-consumer guarantee alone does not establish that all
/// concurrent Swift accesses are safe. Callers must coordinate access and
/// lifecycle, including clearing and any additional producers.
///
/// Initialization ignores the C initializer's success result. This wrapper
/// currently has no explicit cleanup or deinitializer calling the C cleanup
/// function.
final public class RingBuffer: @unchecked Sendable {
// public actor RingBuffer{
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates a buffer intended to hold audio in the supplied format.
  ///
  /// The description is retained for subsequent enqueue, dequeue, and
  /// available-space operations. The underlying allocation result is not
  /// checked or returned.
  ///
  /// - Parameter asbd: Audio format shared by producers and consumers.
  public init(_ asbd: AudioStreamBasicDescription) {
    self.asbd = asbd
    _TPCircularBufferInit( &buffer, UInt32(RingBuffer.bufferSize), MemoryLayout<TPCircularBuffer>.stride )
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Private Static properties

  /// Number of Opus-sized blocks used to calculate the requested capacity.
  private static let bufferCapacity = 20      // number of AudioBufferLists in the Ring buffer
  /// Additional requested bytes for circular-buffer metadata.
  private static let bufferOverage = 2_048    // allowance for Ring buffer metadata (in Bytes)
  /// Requested allocation size in bytes before underlying allocator rounding.
  private static let bufferSize = (RxAudioOutput.frameCountOpus * MemoryLayout<Float>.size * RxAudioOutput.channelCount * bufferCapacity) + bufferOverage

  // ----------------------------------------------------------------------------
  // MARK: - Private properties
  
  /// Format supplied to the underlying audio-buffer-list operations.
  private var asbd: AudioStreamBasicDescription
  /// Underlying C circular-buffer state.
  private var buffer = TPCircularBuffer()

  // ----------------------------------------------------------------------------
  // MARK: - Public methods
  
  /// Copies and consumes up to the requested number of frames.
  ///
  /// The destination buffer list and its data pointers must be initialized,
  /// large enough for the requested audio, and compatible with this buffer's
  /// format. The underlying operation may provide fewer frames when the buffer
  /// contains insufficient audio. This wrapper discards the resulting frame
  /// count and does not fill any remaining destination space with silence.
  /// No timestamp is requested.
  ///
  /// - Parameters:
  ///   - audioBufferList: Destination for the dequeued audio.
  ///   - frameCount: Maximum number of frames to consume.
  public func deque(_ audioBufferList: UnsafeMutablePointer<AudioBufferList>, _ frameCount: AVAudioFrameCount ) {
    var frames = frameCount
    TPCircularBufferDequeueBufferListFrames(&buffer, &frames, audioBufferList, nil, &self.asbd)
  }
  
  /// Copies audio frames from a buffer list into the circular buffer.
  ///
  /// The source list must contain the requested frames in the configured
  /// format. The underlying operation can fail when space is insufficient;
  /// this wrapper ignores its success result and does not report whether the
  /// frames were copied. No timestamp is supplied.
  ///
  /// - Parameters:
  ///   - audioBufferList: Source audio buffer list.
  ///   - frameCount: Number of frames to copy.
  public func enque(_ audioBufferList: UnsafeMutablePointer<AudioBufferList>, _ frameCount: UInt32) {
    TPCircularBufferCopyAudioBufferList(&buffer, audioBufferList, nil, frameCount, &self.asbd)
  }
  
  /// Discards the currently buffered audio.
  ///
  /// The underlying C API describes clearing as a consumer operation. Callers
  /// must coordinate it with other consumer and lifecycle operations.
  public func clear() {
    TPCircularBufferClear(&buffer)
  }
  
  /// Returns the number of frames the underlying buffer reports it can accept.
  ///
  /// This is available write capacity, not the number of queued frames. The
  /// underlying API specifies that it be called on the producer side. The
  /// value is a snapshot and does not guarantee a subsequent enqueue succeeds.
  public func availableFrames() -> UInt32 {
    return TPCircularBufferGetAvailableSpace(&buffer, &asbd)
  }
}
