//
//  PlaybackEngineDelegate.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 7/12/26.
//

/// Recives playback state and timeline updates from a ``PlaybackEngine``.
@MainActor
public protocol PlaybackEngineDelegate: AnyObject {
    /// Called when the engine transitions to a new playback state.
    ///
    /// - Parameters:
    ///   - engine: The engine reporting the state change.
    ///   - state: The updated ``PlayerState``.
    func engine(_ engine: PlaybackEngine, didChangeState state: PlayerState)
    
    /// Called periodically as the playback position advances.
    ///
    /// - Parameters:
    ///   - engine: The engine reporting the position update.
    ///   - time: The current playback time, in seconds.
    func engine(_ engine: PlaybackEngine, didUpdateCurrentTime time: Double)
    
    /// Called when the engine resolves or updates the media duration.
        ///
        /// - Parameters:
        ///   - engine: The engine reporting the duration update.
        ///   - duration: The total media duration, in seconds.
    func engine(_ engine: PlaybackEngine, didUpdateDuration newDuration: Double)
}
