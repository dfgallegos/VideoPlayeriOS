//
//  PlayerCoordinator.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import Foundation
import Observation
import PlayerCore
import AdsCore

/// Coordinates playback state and events between the media engine and an optional ad provider.
@MainActor
@Observable
public final class PlayerCoordinator {
    public private(set) var state: PlayerState = .idle
    public private(set) var currentTime: Double = 0
    public private(set) var duration: Double = 0
    
    /// A Boolean value indicating whether playback audio is muted.
    public var isMuted: Bool {
        didSet {
            guard isMuted != oldValue else { return }
            engine.isMuted = isMuted
        }
    }
    
    private let engine: any PlaybackEngine
    private let adProvider: (any AdProvider)?
    
    /// Creates a coordinator managing the given playback engine and optional ad provider.
    ///
    /// - Parameters:
    ///   - engine: The underlying playback engine.
    ///   - adProvider: An optional ad provider coordinated with content playback.
    public init(
        engine: any PlaybackEngine,
        adProvider: (any AdProvider)? = nil
    ) {
        self.engine = engine
        self.adProvider = adProvider
        self.isMuted = engine.isMuted
        
        self.engine.delegate = self
        self.adProvider?.delegate = self
    }
    
    // MARK: - Video API
    
    /// Loads the media resource at the specified URL.
    ///
    /// - Parameter url: The local or remote URL of the media asset.
    public func load(url: URL) async {
        await engine.load(url: url)
    }
    
    /// Releases the active media resource and resets observable playback state.
    public func unload() {
        engine.unload()
        if state != engine.state { state = engine.state }
        if currentTime != engine.currentTime { currentTime = engine.currentTime }
        if duration != engine.duration { duration = engine.duration }
    }
    
    /// Starts or resumes content playback.
    public func play() {
        engine.play()
    }
    
    /// Pauses content playback.
    public func pause() {
        engine.pause()
    }
    
    /// Seeks content playback to the specified time.
    ///
    /// - Parameter time: The position, in seconds.
    public func seek(to time: Double) {
        engine.seek(to: time)
    }
}

// MARK: - PlaybackEngineDelegate

extension PlayerCoordinator: PlaybackEngineDelegate {
    public func engine(_ engine: PlaybackEngine, didChangeState newState: PlayerState) {
        // Ignoramos los cambios de estado del motor base si estamos reproduciendo un anuncio.
        // Esto evita que eventos residuales de buffering del AVPlayer pisen el estado visual.
        guard state != .playingAd, state != newState else { return }
        state = newState
    }
    
    public func engine(_ engine: PlaybackEngine, didUpdateCurrentTime time: Double) {
        guard currentTime != time else { return }
        currentTime = time
    }
    
    public func engine(_ engine: PlaybackEngine, didUpdateDuration newDuration: Double) {
        guard duration != newDuration else { return }
        duration = newDuration
    }
}

// MARK: - AdProviderDelegate

extension PlayerCoordinator: AdProviderDelegate {
    public func adProviderDidRequestContentPause(_ provider: AdProvider) {
        state = .playingAd
        engine.pause()
    }
    
    public func adProviderDidRequestContentResume(_ provider: AdProvider) {
        state = engine.state
        engine.play()
        // El cambio a .playing se confirmará cuando el engine emita el didChangeState
    }
    
    public func adProviderDidStartAd(_ provider: AdProvider) {
        state = .playingAd
    }
    
    public func adProviderDidFinishAd(_ provider: AdProvider) {
        // Aquí se puede limpiar la UI de ads si fuera necesario
    }
    
    public func adProvider(_ provider: AdProvider, didFailWithError error: Error) {
        // Fallback crítico: si el anuncio falla (timeout, error de red),
        // reanudamos el contenido para que la app no se quede bloqueada.
        state = engine.state
        engine.play()
    }
}
