//
//  ReplyProcessor.swift
//
//
//  Created by Douglas Adams on 5/19/24.
//

import Foundation

// ----------------------------------------------------------------------------
// MARK: - ReplyDictionary actor

/// Actor-isolated storage for TCP command reply entries, keyed by sequence number.
///
/// The dictionary stores entries only; it does not send commands, invoke reply
/// handlers, expire entries, or remove them automatically. In ``ApiModel``,
/// the reply processor looks up a matching entry and removes it when handling
/// a reply. Access across actor boundaries requires `await`.
final public actor ReplyDictionary {
  private var replyEntries = [Int: ReplyEntry]()
  
  /// Stores an entry for a sequence number, replacing any existing entry.
  ///
  /// - Parameters:
  ///   - sequenceNumber: Key used to match a reply to its command.
  ///   - replyEntry: Command, optional handler, and creation timestamp.
  public func add(_ sequenceNumber: Int, _ replyEntry: ReplyEntry) {
    replyEntries[sequenceNumber] = replyEntry
  }
  
  /// Removes the entry for a sequence number, if one exists.
  ///
  /// This method does not invoke the removed entry's handler.
  ///
  /// - Parameter sequenceNumber: Key of the entry to remove.
  public func remove(_ sequenceNumber: Int) {
      replyEntries.removeValue(forKey: sequenceNumber)
  }

  /// Removes every stored entry without invoking their handlers.
  public func removeAll() {
      replyEntries.removeAll()
  }

  /// Reads or replaces an entry by sequence number within the module.
  ///
  /// Assigning nil removes the entry. A lookup does not remove it, and a
  /// separate lookup and removal are separate actor operations.
  subscript(sequenceNumber: Int) -> ReplyEntry? {
    get { replyEntries[sequenceNumber] }
    set { replyEntries[sequenceNumber] = newValue }
  }
}

// ----------------------------------------------------------------------------
// MARK: - Sequencer actor

/// Actor-isolated generator of incrementing integer sequence numbers.
///
/// The counter begins at zero, so the first value returned by ``next()`` is
/// one. ``reset()`` restores that starting state. Values are not tied to
/// ``ReplyDictionary`` entries, and the implementation has no wraparound
/// handling.
final public actor Sequencer {
  private var sequenceNumber: Int = 0
  
  /// Increments the counter and returns its new value.
  ///
  /// Integer overflow is not handled.
  public func next() -> Int {
    sequenceNumber += 1
    return sequenceNumber
  }
  
  /// Sets the counter to zero; the next generated value will be one.
  public func reset() {
    sequenceNumber = 0
  }
}

// ----------------------------------------------------------------------------
// MARK: - Public structs and enums

/// A sendable reply callback isolated to the main actor.
///
/// In ``ApiModel``, the arguments are the original command and the received
/// reply message, in that order. The dictionary stores this closure but does
/// not invoke it.
public typealias ReplyHandler = @MainActor @Sendable (String, String) -> Void

/// A command and optional callback retained while its reply is pending.
///
/// The timestamp is captured when the entry is initialized. The value itself
/// does not enforce a timeout or invoke its handler.
public struct ReplyEntry: Sendable {
  /// Original command text associated with the sequence number.
  public let command: String
  /// Callback to use for the reply, if supplied.
  public let replyHandler: ReplyHandler?
  /// Time at which this entry was created.
  public let timeStamp: Date = Date()
  
  /// Creates a reply entry and records the current time.
  ///
  /// - Parameters:
  ///   - command: Original command text.
  ///   - replyHandler: Optional main-actor callback for the reply.
  public init(_ command: String, _ replyHandler: ReplyHandler? = nil) {
    self.command = command
    self.replyHandler = replyHandler
  }
}
