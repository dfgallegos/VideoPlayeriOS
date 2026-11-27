//
//  PlayerCoordinator.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import Foundation
import Combine
import PlayerCore
import AdsCore

/// Orquestador principal que centraliza el estado del reproductor y gestiona
/// la comunicación entre el motor de contenido y el proveedor de anuncios.
public final class PlayerCoordinator: ObservableObject {
    
    @Published public private(set) var state: PlayerState = .idle
    @Published public private(set) var currentTime: Double = 0
    @Published public private(set) var duration: Double = 0
    
    private var engine: PlaybackEngine
    private var adProvider: AdProvider?
    
    public init(engine: PlaybackEngine, adProvider: AdProvider? = nil) {
        self.engine = engine
        self.adProvider = adProvider
        
        // El coordinator se asigna como delegado de ambos dominios
        self.engine.delegate = self
        self.adProvider?.delegate = self
    }
    
    // MARK: - Controles de UI
    
    public func play() {
        engine.play()
    }
    
    public func pause() {
        engine.pause()
    }
    
    public func seek(to time: Double) {
        print("🧭 [Coordinator] seek(to: \(time)) | state=\(state) | currentTime=\(currentTime) | duration=\(duration)")
        engine.seek(to: time)
    }
}

// MARK: - PlaybackEngineDelegate
extension PlayerCoordinator: PlaybackEngineDelegate {
    public func engine(_ engine: PlaybackEngine, didChangeState newState: PlayerState) {
        // Ignoramos los cambios de estado del motor base si estamos reproduciendo un anuncio.
        // Esto evita que eventos residuales de buffering del AVPlayer pisen el estado visual.
        guard state != .playingAd else { return }
        print("🧭 [Coordinator] didChangeState: \(newState)")
        self.state = newState
    }
    
    public func engine(_ engine: PlaybackEngine, didUpdateCurrentTime time: Double) {
        self.currentTime = time
    }
    
    public func engine(_ engine: PlaybackEngine, didUpdateDuration duration: Double) {
        print("🧭 [Coordinator] didUpdateDuration: \(duration)")
        self.duration = duration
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
