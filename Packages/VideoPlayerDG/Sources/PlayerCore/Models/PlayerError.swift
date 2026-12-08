//
//  PlayerError.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 7/12/26.
//

/// Errors that can occur while loading or playing media.
public enum PlayerError: Error, Equatable, Sendable {
    /// The media asset cannot be played by the underlying engine.
    case notPlayable
    /// Loading the media resource failed.
    case loadFailed(reason: String?)
    /// An error occurred during active playback.
    case playbackFailed(reason: String?)
}
