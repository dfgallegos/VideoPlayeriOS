//
//  AVPlayerObserver.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 30/11/26.
//

import AVFoundation

/// Typed playback events emitted by ``AVPlayerObserver`` on the main actor.
enum AVPlayerEvent: Sendable {
    /// Reported when `AVPlayer.timeControlStatus` changes.
    case timeControlChanged(AVPlayer.TimeControlStatus)
    /// Reported periodically as playback advances, in seconds.
    case timeUpdated(Double)
    /// Reported when the active item exposes a valid finite duration, in seconds.
    case durationUpdated(Double)
    /// Reported when the active `AVPlayerItem` transitions to `.readyToPlay`.
    case itemReady
    /// Reported when the active `AVPlayerItem` fails to load or play to end.
    case itemFailed(String?)
    /// Reported when the active `AVPlayerItem` finishes playing to the end.
    case itemEnded
}

/// Bridges `AVFoundation` KVO, periodic time observation, and notifications into typed main-actor events.
///
/// - Concurrency invariant (`@unchecked Sendable`):
///   - All setup, observer registration, and `onEvent` invocations happen exclusively on `@MainActor`.
///   - `deinit` executes only after the last strong reference is released, with no concurrent access.
final class AVPlayerObserver: @unchecked Sendable {
    private let player: AVPlayer
    private let timeUpdateInterval: Double
    private var onEvent: (@MainActor @Sendable (AVPlayerEvent) -> Void)?
    
    private var timeObserver: Any?
    private var playerKvoTokens: [NSKeyValueObservation] = []
    private var itemKvoTokens: [NSKeyValueObservation] = []
    private var itemNotifications: [NSObjectProtocol] = []
    
    /// Creates an observer bound to the specified `AVPlayer`.
    ///
    /// - Parameters:
    ///   - player: The player instance to observe.
    ///   - timeUpdateInterval: The requested interval, in seconds, for periodic time updates.
    ///
    init(
        player: AVPlayer,
        timeUpdateInterval: Double = AVKitPlaybackConstants.defaultTimeUpdateInterval
    ) {
        self.player = player
        self.timeUpdateInterval = max(AVKitPlaybackConstants.minimumTimeUpdateInterval, timeUpdateInterval)
    }
    
    deinit {
        playerKvoTokens.removeAll()
        itemKvoTokens.removeAll()
        
        for itemNotification in itemNotifications {
            NotificationCenter.default.removeObserver(itemNotification)
        }
        
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
    }
    
    // MARK: - Player Observation
    
    /// Starts observing player events for the lifetime of the observer.
    ///
    /// Calling this method more than once has no effect; the original event handler
    /// and observer tokens remain intact.
    ///
    /// - Parameter onEvent: A closure invoked on `@MainActor` whenever a playback event occurs.
    @MainActor
    func start(onEvent: @escaping @MainActor @Sendable (AVPlayerEvent) -> Void) {
        self.onEvent = onEvent
        guard playerKvoTokens.isEmpty else { return }

        let controlToken = player.observe(\.timeControlStatus, options: .new) { [weak self] _,_ in
            // KVO may fire off the main thread so we need to hop explicitly to MainActor.
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.onEvent?(.timeControlChanged(self.player.timeControlStatus))
                
            }
        }
        playerKvoTokens.append(controlToken)
        
        let interval = CMTime(seconds: timeUpdateInterval, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let seconds = time.seconds
            guard seconds.isFinite else { return }
            // Guaranteed to execute on the main queue via `queue: .main`.
            MainActor.assumeIsolated {
                self?.onEvent?(.timeUpdated(seconds))
            }
        }
    }
    
    // MARK: - Item Observation
    
    /// Starts observing lifecycle events for the given `AVPlayerItem`.
    ///
    /// Any observers attached to a previously observed item are removed first.
    ///
    /// - Parameter item: The active `AVPlayerItem` attached to `player`.
    @MainActor
    func observeItem(_ item: AVPlayerItem) {
        stopObservingItem()
        let itemID = ObjectIdentifier(item)
        
        let statusToken = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            let status = observedItem.status
            let reason = observedItem.error?.localizedDescription
            
            Task { @MainActor [weak self] in
                guard let self, self.isCurrentItem(itemID) else { return }
                switch status {
                case .readyToPlay:
                    self.onEvent?(.itemReady)
                case .failed:
                    self.onEvent?(.itemFailed(reason))
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }
        }
        itemKvoTokens.append(statusToken)
        
        let durationToken = item.observe(\.duration, options: [.initial, .new]) { [weak self] observedItem, _ in
            let seconds = observedItem.duration.seconds
            guard seconds.isFinite, seconds > 0 else { return }
            
            Task { @MainActor [weak self] in
                guard let self, self.isCurrentItem(itemID) else { return }
                self.onEvent?(.durationUpdated(seconds))
            }
        }
        itemKvoTokens.append(durationToken)
        
        let endToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isCurrentItem(itemID) else { return }
                self.onEvent?(.itemEnded)
            }
        }
        itemNotifications.append(endToken)
        
        let failToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] notification in
            let reason = (notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?
                .localizedDescription ?? "Playback failed before end"
            
            MainActor.assumeIsolated {
                guard let self, self.isCurrentItem(itemID) else { return }
                self.onEvent?(.itemFailed(reason))
            }
        }
        itemNotifications.append(failToken)
    }
    
    /// Removes all KVO tokens and notifications attached to the current `AVPlayerItem`.
    @MainActor
    func stopObservingItem() {
        itemKvoTokens.removeAll()
        for token in itemNotifications {
            NotificationCenter.default.removeObserver(token)
        }
        itemNotifications.removeAll()
    }
    
    // MARK: - Private Helpers
    
    /// Verifies that the item identified by `itemID` is still the player's active item.
    ///
    /// - Parameter itemID: The `ObjectIdentifier` captured when item observation began.
    /// - Returns: `true` if `player.currentItem` still matches `itemID`; otherwise `false`.
    @MainActor
    private func isCurrentItem(_ itemID: ObjectIdentifier) -> Bool {
        guard let current = player.currentItem else { return false }
        return ObjectIdentifier(current) == itemID
    }
}
 
