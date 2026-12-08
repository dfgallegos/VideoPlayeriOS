//
//  AudioSessionManaging.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 7/12/26.
//

/// Manages the application's shared audio session configuration.
@MainActor
public protocol AudioSessionManaging: AnyObject {
    /// The last audio session mode successfully applied, if any.
    var currentMode: AudioSessionMode? { get }

    /// Configures and activates the shared audio session for the requested mode.
    ///
    /// - Parameter mode: The target audio behavior for playback.
    /// - Throws: An error if the system rejects the audio session configuration.
    func configure(for mode: AudioSessionMode) throws
}
