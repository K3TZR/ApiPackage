//
//  Pinger.swift
//  FlexApiFeature/Objects
//
//  Created by Douglas Adams on 12/14/16.
//  Copyright © 2018 Douglas Adams & Mario Illgen. All rights reserved.
//

import Foundation
import SwiftUI

/// Periodically schedules TCP keepalive pings through an API model.
///
/// Creating a pinger starts a dispatch timer on the main queue. Its first
/// deadline is immediate; subsequent deadlines use the configured interval,
/// with 100 milliseconds of timer leeway. Each timer event schedules a task
/// that calls ``ApiModel/sendTcp(_:diagnostic:replyHandler:)`` with
/// `"ping"`. Sending and reply handling follow the API model's behavior; this
/// type does not itself await a reply or measure latency.
///
/// The pinger is main-actor isolated and retains its API model. The timer
/// handler captures the pinger weakly, and deinitialization clears the handler
/// and cancels the timer. A task already created by a timer event may still
/// complete after cancellation; that task retains the pinger while it runs.
@MainActor
public final class Pinger {
  // ----------------------------------------------------------------------------
  // MARK: - Initialization
  
  /// Creates and immediately starts a repeating ping timer.
  ///
  /// - Parameters:
  ///   - pingInterval: Repeating timer interval in seconds, passed to Dispatch
  ///     unchanged. The default is one second.
  ///   - apiModel: Model through which each `ping` command is scheduled.
  public init(pingInterval: Int = 1, _ apiModel: ApiModel) {
    self.apiModel = apiModel
    self.pingInterval = pingInterval

    // Create the timer on the main queue to match this class's isolation.
    self.pingTimer = DispatchSource.makeTimerSource(queue: .main)

    // Setup the timer to fire immediately and repeat every pingInterval seconds
    pingTimer.schedule(deadline: DispatchTime.now(), repeating: .seconds(pingInterval), leeway: .milliseconds(100))

    // set the event handler to send "ping" messages asynchronously on the main actor
    pingTimer.setEventHandler { [weak self] in
        guard let self = self else { return }
        Task { self.apiModel.sendTcp("ping") }
    }

    // start the timer
    pingTimer.resume()
  }

  /// Clears the timer handler and cancels the timer when the pinger is released.
  deinit {
    // Cancel the timer and clear the event handler to prevent any further events and potential retain cycles
    pingTimer.setEventHandler {}
    pingTimer.cancel()
  }
  
  // ----------------------------------------------------------------------------
  // MARK: - Properties
  
  /// Model used to schedule each TCP ping.
  private let apiModel: ApiModel
  /// Repeating timer whose handler runs on the main queue.
  private let pingTimer: DispatchSourceTimer
  /// Interval supplied at initialization, in seconds.
  private let pingInterval: Int
}

