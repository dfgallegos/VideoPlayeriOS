//
//  PlayerCoordinatorTests.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import Foundation
import Testing
import UIKit
import PlayerCore
import AdsCore
@testable import PlayerCoordinator

// MARK: - 1. Mocks

@MainActor
private final class MockPlaybackEngine: PlaybackEngine {
    weak var delegate: (any PlaybackEngineDelegate)?
    
    var state: PlayerState = .idle
    var currentTime: Double = 0
    var duration: Double = 0
    var isMuted: Bool = false {
        didSet { isMutedSetCount += 1 }
    }

    // Contadores para verificar que el Coordinator llama a estos métodos
    private(set) var loadedURLs: [URL] = []
    private(set) var unloadCallCount = 0
    private(set) var playCallCount = 0
    private(set) var pauseCallCount = 0
    private(set) var seekCallCount = 0
    private(set) var isMutedSetCount = 0
    
    func load(url: URL) async {
        loadedURLs.append(url)
        duration = 17.0
        state = .paused
        delegate?.engine(self, didUpdateDuration: duration)
        delegate?.engine(self, didChangeState: .paused)
    }
    
    func unload() {
        unloadCallCount += 1
        currentTime = 0
        duration = 0
        state = .idle
        delegate?.engine(self, didUpdateCurrentTime: 0)
        delegate?.engine(self, didUpdateDuration: 0)
        delegate?.engine(self, didChangeState: .idle)
    }
    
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
        currentTime = time
        delegate?.engine(self, didUpdateCurrentTime: time)
    }
}

@MainActor
private final class MockAdProvider: AdProvider {
    weak var delegate: (any AdProviderDelegate)?
    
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

@MainActor
final class PlayerCoordinatorTests {
    private let engine = MockPlaybackEngine()
    private let adProvider = MockAdProvider()
    private let sut: PlayerCoordinator
    
    init() {
        self.sut = PlayerCoordinator(engine: engine, adProvider: adProvider)
    }
    
    @Test
    func initialStateIsIdle() {
        #expect(sut.state == .idle)
        #expect(sut.isMuted == false)
    }
    
    @Test
    func whenEnginePlays_coordinatorStateUpdatesToPlaying() {
        engine.play()
        #expect(sut.state == .playing)
    }
    
    @Test
    func whenAdProviderRequestsPause_enginePausesAndStateIsPlayingAd() {
        engine.play()
        #expect(sut.state == .playing)
        
        adProvider.delegate?.adProviderDidRequestContentPause(adProvider)
        
        #expect(engine.pauseCallCount == 1)
        #expect(sut.state == .playingAd)
    }
    
    @Test
    func whenAdProviderRequestsResume_enginePlaysAndStateReturnsToPlaying() {
        adProvider.delegate?.adProviderDidRequestContentPause(adProvider)
        #expect(sut.state == .playingAd)
        
        adProvider.delegate?.adProviderDidRequestContentResume(adProvider)
        
        #expect(engine.playCallCount == 1)
        #expect(sut.state == .playing)
    }
        
    @Test
    func whenAdFails_engineAutomaticallyResumesAndStateReturnsToPlaying() {
        engine.play()
        adProvider.delegate?.adProviderDidRequestContentPause(adProvider)
        #expect(sut.state == .playingAd)
        
        adProvider.delegate?.adProvider(adProvider, didFailWithError: URLError(.notConnectedToInternet))
        
        #expect(engine.playCallCount == 2)
        #expect(sut.state == .playing)
        
    }
    
    @Test
    func loadSeekAndUnload_updateAndResetState() async {
        let url = URL(fileURLWithPath: "/tmp/card.mp4")
        
        await sut.load(url: url)
        #expect(engine.loadedURLs == [url])
        #expect(sut.state == .paused)
        #expect(sut.duration == 17.0)
        
        sut.seek(to: 5.0)
        #expect(engine.seekCallCount == 1)
        #expect(sut.currentTime == 5.0)
        
        sut.unload()
        #expect(engine.unloadCallCount == 1)
        #expect(sut.state == .idle)
        #expect(sut.currentTime == 0)
        #expect(sut.duration == 0)
    }
    
    @Test
    func isMuted_initializesFromEngineAndForwardsOnlyChanges() {
        let mutedEngine = MockPlaybackEngine()
        mutedEngine.isMuted = true
        let coordinator = PlayerCoordinator(engine: mutedEngine)
        
        #expect(coordinator.isMuted == true)
        
        // Setting the same value should not touch the engine again.
        let countBefore = mutedEngine.isMutedSetCount
        coordinator.isMuted = true
        #expect(mutedEngine.isMutedSetCount == countBefore)
        
        coordinator.isMuted = false
        #expect(mutedEngine.isMuted == false)
        #expect(mutedEngine.isMutedSetCount == countBefore + 1)
    }
    
    @Test
    func coordinatorAndDependencies_deallocateWithoutRetainCycles() {
        weak var weakCoordinator: PlayerCoordinator?
        weak var weakEngine: MockPlaybackEngine?
        weak var weakAdProvider: MockAdProvider?
        
        do {
            let localEngine = MockPlaybackEngine()
            let localAdProvider = MockAdProvider()
            let localCoordinator = PlayerCoordinator(engine: localEngine, adProvider: localAdProvider)
            
            weakEngine = localEngine
            weakAdProvider = localAdProvider
            weakCoordinator = localCoordinator
            localCoordinator.play()
        }
        
        #expect(weakCoordinator == nil)
        #expect(weakEngine == nil)
        #expect(weakAdProvider == nil)
    }
}
