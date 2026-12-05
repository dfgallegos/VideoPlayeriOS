//
//  AVAssetLoader.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 30/11/26.
//

import AVFoundation
import PlayerCore

/// A media asset whose playable status and duration have been preloaded off the main actor.
struct LoadedAsset {
    let asset: AVURLAsset
    let duration: Double
}

/// An internal abstraction for preloading media assets asynchronously.
///
/// Enables deterministic test doubles and future custom asset resolvers
/// without coupling ``AVKitPlaybackEngine`` to a concrete loader.
protocol AVAssetLoading: Sendable {
    /// Preloads metadata for the media resource at the specified URL.
    ///
    /// - Parameter url: The local or remote URL of the media resource.
    /// - Returns: A ``LoadedAsset`` containing the verified `AVURLAsset` and its duration.
    /// - Throws: ``PlayerError/notPlayable``, `CancellationError`, or an underlying loading error.
    func load(url: URL) async throws -> LoadedAsset
}

/// Preloads `isPlayable` and `duration` off the main actor using `AVURLAsset`.
struct AVAssetLoader: AVAssetLoading {
    
    /// Preloads the media resource at the specified URL on the global concurrent executor.
    ///
    /// - Parameter url: The local or remote URL of the media resource.
    /// - Returns: A ``LoadedAsset`` ready to be attached to an `AVPlayerItem`.
    /// - Throws: ``PlayerError/notPlayable`` if the asset is not playable,
    ///   `CancellationError` if cancelled, or an `AVFoundation` loading error.
    @concurrent
    func load(url: URL) async throws -> LoadedAsset {
        let asset = AVURLAsset(url: url)

        let (isPlayable, assetDuration) = try await asset.load(.isPlayable, .duration)
        // We check that the task wasn't canceled while the system was reading the file
        // for example, if the user scrolled quickly through a list of text and video
        try Task.checkCancellation()

        guard isPlayable else {
            throw PlayerError.notPlayable
        }

        let seconds = assetDuration.seconds
        let validDuration = (seconds.isFinite && seconds > 0) ? seconds : 0

        return LoadedAsset(asset: asset, duration: validDuration)
    }
}
