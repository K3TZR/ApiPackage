//
//  Protocols.swift
//  SharedFeatures/Shared
//
//  Created by Douglas Adams on 11/29/22.
//

import Foundation

/// Receives TCP message text for processing or inspection.
///
/// Conformance is restricted to reference types. The protocol does not
/// specify an actor or execution queue; implementations must synchronize
/// access to their own state or arrange any required actor handoff.
public protocol TcpProcessor: AnyObject {
  /// Processes one TCP message.
  ///
  /// - Parameters:
  ///   - text: Message text supplied by the caller. Framing and terminator
  ///     removal depend on the caller.
  ///   - isInput: True for an incoming message and false for an outgoing one.
  func tcpProcessor(_ text: String , isInput: Bool)
}

/// Receives stream frames whose concrete type is supplied by the caller.
///
/// This class-only protocol is generic over each call's frame type. It does
/// not prescribe a frame format, execution queue, or actor; the producer and
/// implementation must agree on those details.
public protocol StreamHandler: AnyObject {
  /// Processes one frame of stream data.
  ///
  /// - Parameter frame: A frame in the concrete type supplied by the producer.
  func streamHandler<T>(_ frame: T)
}

/// Receives an audio buffer and its associated sample count.
///
/// The protocol does not specify an audio encoding, channel layout, execution
/// queue, or actor. The producer and implementation must agree on the format
/// and the interpretation of the sample count.
public protocol AudioStreamHandler: AnyObject {
  /// Handles an audio buffer.
  ///
  /// - Parameters:
  ///   - buffer: Audio data as bytes.
  ///   - samples: Sample count supplied by the producer.
  func sendAudio(buffer: [UInt8], samples: Int)
}


/// Handles DAX audio data for an output path.
///
/// The protocol communicates whether the producer selected reduced bandwidth;
/// it does not enforce a queue, actor, channel layout, or buffer lifetime
/// beyond passing a Swift byte array.
public protocol DaxAudioOutputHandler: AnyObject {
  /// Processes one DAX audio payload.
  ///
  /// - Parameters:
  ///   - payload: Audio data as bytes.
  ///   - reducedBW: Indicates the reduced-bandwidth Int16 format when true, or
  ///     the Float32 format when false.
  func daxAudioOutputHandler(payload: [UInt8], reducedBW: Bool)
}
  
/// Handles DAX audio data for an input path.
///
/// The protocol communicates whether the producer selected reduced bandwidth;
/// it does not enforce a queue, actor, channel layout, or buffer lifetime
/// beyond passing a Swift byte array.
public protocol DaxAudioInputHandler: AnyObject {
  /// Processes one DAX audio payload.
  ///
  /// - Parameters:
  ///   - payload: Audio data as bytes.
  ///   - reducedBW: Indicates the reduced-bandwidth Int16 format when true, or
  ///     the Float32 format when false.
  func daxAudioInputHandler(payload: [UInt8], reducedBW: Bool)
}
