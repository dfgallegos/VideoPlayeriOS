//
//  AVKitPlaybackConstants.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 4/12/26.
//

import CoreMedia

/// Internal timing and precision constants for AVFoundation playback.
public enum AVKitPlaybackConstants {
    /// Default timescale used when constructing `CMTime` values (supports standard frame rates cleanly).
    static let preferredTimescale: CMTimeScale = 600

    /// Default interval, in seconds, between periodic playback time updates.
    static let defaultTimeUpdateInterval: Double = 0.25

    /// Minimum allowed interval, in seconds, for periodic playback time updates.
    static let minimumTimeUpdateInterval: Double = 0.05

    /// Tolerance window, in seconds, within which playback is treated as having reached the end.
    static let endOfPlaybackThreshold: Double = 0.05
}
