//
//  PlaybackEngine.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 7/12/26.
//

import Foundation

/// A playback engine capable of loading and controlling media playback.
@MainActor
public protocol PlaybackEngine: AnyObject {
    var delegate: PlaybackEngineDelegate? { get set }
    var state: PlayerState { get }
    var currentTime: Double { get }
    var duration: Double { get }
    
    /// A boolean value indicating whether audio output is muted.
    var isMuted: Bool { get set }
    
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
