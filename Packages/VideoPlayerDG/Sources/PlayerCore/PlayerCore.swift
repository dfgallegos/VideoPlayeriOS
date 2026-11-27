//
//  File.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import Foundation

public enum PlayerState: Equatable, Sendable {
    case idle
    case loading
    case playing
    case paused
    case playingAd
    case ended
    case error(message: String)
}

public protocol PlaybackEngineDelegate: AnyObject {
    func engine(_ engine: PlaybackEngine, didChangeState state: PlayerState)
    func engine(_ engine: PlaybackEngine, didUpdateCurrentTime time: Double)
    func engine(_ engine: PlaybackEngine, didUpdateDuration duration: Double)
}

public protocol PlaybackEngine: AnyObject {
    var delegate: PlaybackEngineDelegate? { get set }
    var state: PlayerState { get }
    var currentTime: Double { get }
    var duration: Double { get }
    
    func play()
    func pause()
    func seek(to time: Double)
}
