//
//  PlayerState.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 7/12/26.
//

/// Represents the lifecycle and playback state of a media player.
public enum PlayerState: Equatable, Sendable {
    case idle
    case loading
    case playing
    case paused
    case playingAd
    case ended
    case error(PlayerError)
}
