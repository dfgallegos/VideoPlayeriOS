//
//  AudioSessionMode.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 7/12/26.
//

/// Defines how plyaback interacts with other audio sources on the device.
public enum AudioSessionMode {
    /// Muted or background-friendly playback that mixes with other apps (e.g., music players).
    case ambient
    /// Active audio playback that takes focus and ignores the silent switch hardware
    case playback
}
