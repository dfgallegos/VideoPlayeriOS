//
//  PlayerCoordinatorTests.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import XCTest
import UIKit
import PlayerCore
import AdsCore
@testable import PlayerCoordinator

// MARK: - 1. Mocks

final class MockPlaybackEngine: PlaybackEngine {
    weak var delegate: PlaybackEngineDelegate?
    
    var state: PlayerState = .idle
    var currentTime: Double = 0
    var duration: Double = 0
    
    // Contadores para verificar que el Coordinator llama a estos métodos
    private(set) var playCallCount = 0
    private(set) var pauseCallCount = 0
    private(set) var seekCallCount = 0
    
    func play() {
        playCallCount += 1
        state = .playing
        delegate?.engine(self, didChangeState: .playing)
    }
    
    func pause() {
        pauseCallCount += 1
        state = .paused
        delegate?.engine(self, didChangeState: .paused)
    }
    
    func seek(to time: Double) {
        seekCallCount += 1
    }
}

final class MockAdProvider: AdProvider {
    weak var delegate: AdProviderDelegate?
    
    private(set) var requestAdsCallCount = 0
    private(set) var destroyCallCount = 0
    
    func requestAds(in adContainer: UIView, rootViewController: UIViewController) {
        requestAdsCallCount += 1
    }
    
    func play() {}
    func pause() {}
    
    func destroy() {
        destroyCallCount += 1
    }
}

// MARK: - 2. Tests

final class PlayerCoordinatorTests: XCTestCase {
    var engine: MockPlaybackEngine!
    var adProvider: MockAdProvider!
    
    // El SUT (System Under Test)
    var sut: PlayerCoordinator!
    
    override func setUp() {
        super.setUp()
        engine = MockPlaybackEngine()
        adProvider = MockAdProvider()
        sut = PlayerCoordinator(engine: engine, adProvider: adProvider)
    }
    
    override func tearDown() {
        engine = nil
        adProvider = nil
        sut = nil
        super.tearDown()
    }
    
    func testInitialStateIsIdle() {
        XCTAssertEqual(sut.state, .idle)
    }
    
    func testWhenEnginePlaysCoordinatorStateUpdatesToPlaying() {
        // Al simular que el motor empieza a reproducir...
        engine.play()
        
        // ...el Coordinator debe haber escuchado el cambio y actualizado su propio estado.
        XCTAssertEqual(sut.state, .playing)
    }
    
    func testWhenAdProviderRequestsPauseEnginePausesAndStateIsPlayingAd() {
        // 1. Empezamos reproduciendo contenido
        engine.play()
        XCTAssertEqual(sut.state, .playing)
        
        // 2. Simulamos que el proveedor de Ads avisa: "Entra un anuncio, pausa el video"
        adProvider.delegate?.adProviderDidRequestContentPause(adProvider)
        
        // 3. Verificamos que el Coordinator pausó el motor de video real
        XCTAssertEqual(engine.pauseCallCount, 1)
        
        // 4. Verificamos que el estado publicado ahora es el de publicidad
        XCTAssertEqual(sut.state, .playingAd)
    }
    
    func testWhenAdProviderRequestsResumeEnginePlaysAndStateReturnsToPlaying() {
        // 1. Simulamos que estábamos viendo un anuncio
        adProvider.delegate?.adProviderDidRequestContentPause(adProvider)
        XCTAssertEqual(sut.state, .playingAd)
        
        // 2. El anuncio termina y pide reanudar
        adProvider.delegate?.adProviderDidRequestContentResume(adProvider)
        
        // 3. El motor debe recibir la orden de play y el estado vuelve a .playing
        XCTAssertEqual(engine.playCallCount, 1)
        XCTAssertEqual(sut.state, .playing)
    }
    
    func testWhenAdFailsEngineAutomaticallyResumesAndStateReturnsToPlaying() {
        // 1. Arrange: Simulamos que estamos en medio de un anuncio
        engine.play()
        adProvider.delegate?.adProviderDidRequestContentPause(adProvider)
        XCTAssertEqual(sut.state, .playingAd)
        
        // 2. El proveedor de anuncios dispara un error.
        adProvider.delegate?.adProvider(adProvider, didFailWithError: URLError(.notConnectedToInternet))
       
        // 3. Assert: Verifica que el Coordinator ha enviado la orden de 'play()' al motor de video para rescatarlo.
        XCTAssertEqual(engine.playCallCount, 2)
                
        // 4. Assert: Verifica que el estado público del Coordinator ha vuelto a la normalidad.
        XCTAssertEqual(sut.state, .playing)
    }
}
