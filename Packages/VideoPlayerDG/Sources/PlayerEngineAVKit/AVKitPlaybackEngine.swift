//
//  AVKitPlaybackEngine.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 2/10/26.
//

import AVFoundation
import PlayerCore

@MainActor
public final class AVKitPlaybackEngine: PlaybackEngine {
    
    public weak var delegate: (any PlaybackEngineDelegate)?
    
    public private(set) var state: PlayerState = .idle {
        didSet {
            guard state != oldValue else { return }
            delegate?.engine(self, didChangeState: state)
        }
    }
    public private(set) var currentTime: Double = 0 {
        didSet {
            delegate?.engine(self, didUpdateCurrentTime: currentTime)
        }
    }
    public private(set) var duration: Double = 0 {
        didSet {
            delegate?.engine(self, didUpdateDuration: duration)
        }
    }
    
    public let player: AVPlayer
    
    private let loader: AVAssetLoader
    private let observer: AVPlayerObserver
    private var activeLoadID: UUID?
    private var activeSeekID: UUID?
    private var shouldPlayAfterSeek = false
    private var isPreparing: Bool { activeLoadID != nil }
    private var isSeeking: Bool { activeSeekID != nil }
    
    public init(
        player: AVPlayer = AVPlayer(),
        timeUpdateInterval: Double = 0.25
    ) {
        self.player = player
        self.loader = AVAssetLoader()
        self.observer = AVPlayerObserver(player: player, timeUpdateInterval: timeUpdateInterval)
        self.observer.start { [weak self] event in
            self?.handle(event)
        }
    }
    
    // MARK: - Carga y liberación
    
    /// Precarga el asset en background y deja el primer fotograma listo en estado .paused.
    public func load(url: URL) async {
        let loadID = UUID()
        activeLoadID = loadID
        resetPlayerStateForLoad()
        
        do {
            let loaded = try await loader.load(url: url)
            try Task.checkCancellation()
            guard activeLoadID == loadID else { return }
            
            let item = AVPlayerItem(asset: loaded.asset)
            duration = loaded.duration
            player.replaceCurrentItem(with: item)
            observer.observeItem(item)
        } catch is CancellationError {
            if activeLoadID == loadID { unload() }
        } catch let error as PlayerError {
            guard activeLoadID == loadID else { return }
            activeLoadID = nil
            state = .error(error)
        } catch {
            guard activeLoadID == loadID else { return }
            activeLoadID = nil
            state = .error(.loadFailed(reason: error.localizedDescription))
        }
    }
    
    /// Libera el item y el decodificador hardware. Los observers del player siguen vivos.
    public func unload() {
        activeLoadID = nil
        activeSeekID = nil
        player.pause()
        observer.stopObservingItem()
        if player.currentItem != nil {
            player.replaceCurrentItem(with: nil)
        }
        currentTime = 0
        duration = 0
        state = .idle
    }
    
    
    // MARK: - Controles
     // Cubre también el caso de arrastrar el slider manualmente hasta 17.02s sobre 17.04s
     public func play() {
         guard !isPreparing, player.currentItem != nil else { return }
         if case .error = state { return }

         let isAtEnd = state == .ended || (duration > 0 && currentTime >= duration - 0.05)
         if isAtEnd {
             performSeek(to: 0, playWhenDone: true)
         } else {
             player.play()
         }
     }
    
    public func pause() {
        shouldPlayAfterSeek = false
        
        guard !isPreparing, player.currentItem != nil else { return }
        player.pause()
    }
    
    public func seek(to time: Double) {
        performSeek(to: time, playWhenDone: false)
    }
}

// MARK: - Internal Management and Events

private extension AVKitPlaybackEngine {
    
    /// Indicates whether an item is loaded and ready to receive playback commands.
    var canControlPlayback: Bool {
        !isPreparing && player.currentItem != nil
    }
    
    /// Indicates whether the engine is currently in an unrecoverable error state.
    var isInErrorState: Bool {
        if case .error = state { return true }
        return false
    }
    
    /// Indicates whether `play()` should restart from `0` instead of resuming at the current time.
    var shouldRestartFromBeginning: Bool {
        state == .ended || (duration > 0 && currentTime >= duration - AVKitPlaybackConstants.endOfPlaybackThreshold)
    }
    
    /// Indicates whether `AVPlayer` is waiting specifically due to media buffering.
    var isWaitingForBuffer: Bool {
        guard let reason = player.reasonForWaitingToPlay else { return false }
    }
    func resetPlayerStateForLoad() {
        activeSeekID = nil
        player.pause()
        observer.stopObservingItem()
        if player.currentItem != nil {
            player.replaceCurrentItem(with: nil)
        }
        currentTime = 0
        duration = 0
        state = .loading
    }

    func performSeek(to time: Double, playWhenDone: Bool) {
        guard time.isFinite, !isPreparing, player.currentItem != nil else { return }

        let upperBound = duration > 0 ? duration : max(time, 0)
        let clampedTime = max(0, min(time, upperBound))
        let reachesEnd = duration > 0 && clampedTime >= duration
        
        let target = CMTime(seconds: clampedTime, preferredTimescale: 600)
        let seekID = UUID()
        activeSeekID = seekID
        shouldPlayAfterSeek = playWhenDone
        currentTime = clampedTime
        
        if reachesEnd && !playWhenDone {
            state = .ended
            player.pause()
        } else if state == .ended {
            state = .paused
        }

        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.activeSeekID == seekID else { return }
                self.activeSeekID = nil

                if !reachesEnd {
                    let actual = self.player.currentTime().seconds
                    if actual.isFinite {
                        self.currentTime = actual
                    }
                }
                
                let shouldPlay = self.shouldPlayAfterSeek
                self.shouldPlayAfterSeek = false
                if shouldPlay {
                    self.player.play()
                }
            }
        }
    }
    
    /// Clamps a requested seek target to the valid `0...duration` range.
    ///
    /// - Parameter time: The requested playback position, in seconds.
    /// - Returns: A position clamped within `0...duration` (or `max(0, time)` if duration is unknown).
    func clampedSeekTime(for time: Double) -> Double {
        let upperBound = duration > 0 ? duration : max(time, 0)
        return max(0, min(time, upperBound))
    }

    func handle(_ event: AVPlayerEvent) {
        switch event {
        case .timeControlChanged(let status):
            handleTimeControl(status)
        case .timeUpdated(let seconds):
            guard !isSeeking else { return }
            currentTime = seconds
        case .durationUpdated(let seconds):
            duration = seconds
        case .itemReady:
            guard isPreparing else { return }
            activeLoadID = nil
            state = .paused
        case .itemEnded:
            if duration > 0 { currentTime = duration }
            state = .ended
        case .itemFailed(let reason):
            let error: PlayerError = isPreparing
                ? .loadFailed(reason: reason)
                : .playbackFailed(reason: reason)
            activeLoadID = nil
            state = .error(error)
        }
    }
    
    /// Transitions the engine into an error state once, ignoring duplicate failure callbacks.
    ///
    /// - Parameter reason: A description of the underlying failure.
    func handleFailure(reason: String) {
        guard !isInErrorState else { return }

        let error: PlayerError = isPreparing
            ? .loadFailed(reason: reason)
            : .playbackFailed(reason: reason)

        activeLoadID = nil
        activeSeekID = nil
        shouldPlayAfterSeek = false
        player.pause()
        state = .error(error)
    }
    func handleTimeControl(_ status: AVPlayer.TimeControlStatus) {
        guard !isPreparing, player.currentItem != nil else { return }
        if case .error = state { return }

        switch status {
        case .playing:
            state = .playing
        case .paused:
            if state != .ended { state = .paused }
        case .waitingToPlayAtSpecifiedRate:
            guard !isSeeking else { return }
            state = .loading
        @unknown default:
            break
        }
    }
}
