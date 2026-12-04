//
//  PlayerCoordinator.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import Foundation
import PlayerCore
import AdsCore

/// Orquestador principal que centraliza el estado del reproductor y gestiona
/// la comunicación entre el motor de contenido y el proveedor de anuncios.

@MainActor
@Observable
public final class PlayerCoordinator {
    public private(set) var state: PlayerState = .idle
    public private(set) var currentTime: Double = 0
    public private(set) var duration: Double = 0
    
    private let engine: any PlaybackEngine
    private let adProvider: (any AdProvider)?
    
    public init(
        engine: any PlaybackEngine,
        adProvider: (any AdProvider)? = nil
    ) {
        self.engine = engine
        self.adProvider = adProvider
        self.engine.delegate = self
        self.adProvider?.delegate = self
    }
    
    // MARK: - Video API
    
    public func load(url: URL) async {
        await engine.load(url: url)
    }
    
    public func unload() {
        engine.unload()
        if state != engine.state { state = engine.state }
        if currentTime != engine.currentTime { currentTime = engine.currentTime }
        if duration != engine.duration { duration = engine.duration }
    }
    
    public func play() {
        engine.play()
    }
    
    public func pause() {
        engine.pause()
    }
    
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
        engine.pause()
        state = .playingAd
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
