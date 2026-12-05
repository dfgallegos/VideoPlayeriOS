//
//  File.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import Foundation

/// Errors that can occur while loading or playing media.
public enum PlayerError: Error, Equatable, Sendable {
    /// The media asset cannot be played by the underlying engine.
    case notPlayable
    /// Loading the media resource failed.
    case loadFailed(reason: String?)
    /// An error occurred during active playback.
    case playbackFailed(reason: String?)
}

public enum PlayerState: Equatable, Sendable {
    case idle
    case loading
    case playing
    case paused
    case playingAd
    case ended
    case error(PlayerError)
}

@MainActor
public protocol PlaybackEngineDelegate: AnyObject {
    func engine(_ engine: PlaybackEngine, didChangeState state: PlayerState)
    func engine(_ engine: PlaybackEngine, didUpdateCurrentTime time: Double)
    func engine(_ engine: PlaybackEngine, didUpdateDuration newDuration: Double)
}

/// A playback engine capable of loading and controlling media playback.
@MainActor
public protocol PlaybackEngine: AnyObject {
    var delegate: PlaybackEngineDelegate? { get set }
    var state: PlayerState { get }
    var currentTime: Double { get }
    var duration: Double { get }
    
    /// Loads the media resource at the specified URL.
    ///
    /// - Parameter url: The local or remote URL of the media asset to load.
    /// - Note: This method returns once the underlying item has been attached;
    ///   readiness is reported asynchronously through ``state``.
    func load(url: URL) async
    
    /// Releases the current media item and resets the engine to ``PlayerState/idle``.
    ///
    /// The engine remains reusable for subsequent calls to ``load(url:)``.
    func unload()
    
    /// Starts or resumes playback from the current position.
    ///
    /// If playback has reached the end, this restarts from the beginning.
    /// Calling this method while the engine is preparing or in an error state has no effect.
    func play()
    
    /// Pauses playback and cancels any pending resume intent.
    func pause()
    
    /// Moves the playback position to the specified time.
    ///
    /// - Parameter time: The target playback time, in seconds. Values outside
    ///   the valid range are clamped to `0...duration`.
    func seek(to time: Double)
}
