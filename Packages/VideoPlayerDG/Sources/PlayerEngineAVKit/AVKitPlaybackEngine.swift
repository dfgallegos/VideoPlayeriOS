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
    
    /// A Boolean value indicating whether audio output is muted.
    public var isMuted: Bool {
        get { player.isMuted }
        set { player.isMuted = newValue }
    }
    
    public let player: AVPlayer
    
    private let loader: any AVAssetLoading
    private let observer: AVPlayerObserver
    private var activeLoadID: UUID?
    private var activeSeekID: UUID?
    private var shouldPlayAfterSeek = false
    
    private var isPreparing: Bool { activeLoadID != nil }
    private var isSeeking: Bool { activeSeekID != nil }
    
    /// Creates a playback engine backed by an `AVPlayer`.
    ///
    /// - Parameters:
    ///   - player: The underlying `AVPlayer` instance to manage. Defaults to a new `AVPlayer`.
    ///   - timeUpdateInterval: The interval, in seconds, between periodic time updates.
    public convenience init(
        player: AVPlayer = AVPlayer(),
        timeUpdateInterval: Double? = nil
    ) {
        self.init(
            player: player,
            timeUpdateInterval: timeUpdateInterval ?? AVKitPlaybackConstants.defaultTimeUpdateInterval,
            loader: AVAssetLoader()
        )
    }
    
    /// Creates a playback engine with a custom asset loader for dependency injection and testing.
    ///
    /// - Parameters:
    ///   - player: The underlying `AVPlayer` instance to manage.
    ///   - timeUpdateInterval: The interval, in seconds, between periodic time updates.
    ///   - loader: The loader responsible for preloading media metadata.
    init(
        player: AVPlayer = AVPlayer(),
        timeUpdateInterval: Double = AVKitPlaybackConstants.defaultTimeUpdateInterval,
        loader: any AVAssetLoading
    ) {
        self.player = player
        self.loader = loader
        self.observer = AVPlayerObserver(player: player, timeUpdateInterval: timeUpdateInterval)
        self.observer.start { [weak self] event in
            self?.handlePlaybackEvent(event)
        }
    }
    
    // MARK: - Media Lifecycle
    
    /// Loads the media at the given URL, replacing the current item.
    ///
    /// The state changes to ``PlayerState/loading`` right away. This method
    /// returns as soon as the item is attached to the player, which is before it
    /// can play. When the item can play, ``state`` changes to
    /// ``PlayerState/paused``.
    ///
    /// This method does not throw. If loading fails, ``state`` becomes
    /// ``PlayerState/error(_:)``.
    ///
    /// - Important: ``play()``, ``pause()`` and ``seek(to:)`` are ignored while
    ///   ``state`` is ``PlayerState/loading``. Wait for it to change first.
    ///
    /// - Parameter url: The URL of the media to load.
    public func load(url: URL) async {
        let loadID = UUID()
        activeLoadID = loadID
        teardownCurrentItem()
        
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
    
    /// Releases the active `AVPlayerItem` and resets the engine to ``PlayerState/idle``.
    public func unload() {
        activeLoadID = nil
        teardownCurrentItem()
        state = .idle
    }
    
    
    // MARK: - Playback Controls
    
    /// Starts or resumes playback of the current media item.
    ///
    /// Restarts from the beginning if playback has reached the end.
    /// Has no effect while loading, when no item is loaded, or in an error state
    public func play() {
        guard canControlPlayback, !isInErrorState else { return }
        
        if shouldRestartFromBeginning {
            performSeek(to: 0, playWhenDone: true)
        } else {
            player.play()
        }
    }
    
    /// Pauses playback and cancels any pending resume request.
    public func pause() {
        // Clear pending restart intent before checking system so an in-flight restart seek cannot auto-play
        shouldPlayAfterSeek = false
        guard canControlPlayback else { return }
        player.pause()
    }
    
    /// Moves playback to the specified time.
    ///
    /// - Parameter time: The target playback position, in seconds. Values outside
    ///   the valid range are clamped to `0...duration`.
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
        return reason == .toMinimizeStalls || reason == .evaluatingBufferingRate
    }
    
    /// Detaches the active media item and clears current seek and timeline state.
    func teardownCurrentItem() {
        activeSeekID = nil
        shouldPlayAfterSeek = false
        player.pause()
        observer.stopObservingItem()
        if player.currentItem != nil {
            player.replaceCurrentItem(with: nil)
        }
        currentTime = 0
        duration = 0
    }

    /// Seeks to a clamped position while suppressing stale time updates until completion.
    ///
    /// - Parameters:
    ///   - time: The desired target position, in seconds.
    ///   - playWhenDone: Whether playback should start automatically once the seek completes.
    func performSeek(to time: Double, playWhenDone: Bool) {
        guard time.isFinite, canControlPlayback else { return }

        let clampedTime = clampedSeekTime(for: time)
        let reachesEnd = duration > 0 && clampedTime >= duration
        
        // Avoid redundant seeks when playback has already reached at the end
        if state == .ended && reachesEnd && !playWhenDone {
            return
        }
        
        let target = CMTime(
            seconds: clampedTime,
            preferredTimescale: AVKitPlaybackConstants.preferredTimescale
        )
        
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
                } else {
                    // Resynchronize state in case AVPlayer remained waiting for buffer after the seek
                    self.handleTimeControl(self.player.timeControlStatus)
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

    /// Processes a single event emitted by ``AVPlayerObserver`` and updates engine state.
    ///
    /// - Parameter event: The typed playback event delivered on the main actor.
    func handlePlaybackEvent(_ event: AVPlayerEvent) {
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
            handleFailure(reason: reason)
        }
    }
    
    /// Transitions the engine into an error state once, ignoring duplicate failure callbacks.
    ///
    /// - Parameter reason: A description of the underlying failure.
    func handleFailure(reason: String?) {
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

    /// Translates `AVPlayer.timeControlStatus` into a ``PlayerState`` transition.
    ///
    /// - Parameter status: The current time control status reported by `AVPlayer`.
    func handleTimeControl(_ status: AVPlayer.TimeControlStatus) {
        guard !isPreparing, player.currentItem != nil else { return }
        if case .error = state { return }

        switch status {
        case .playing:
            state = .playing
        case .paused:
            if state != .ended { state = .paused }
        case .waitingToPlayAtSpecifiedRate:
            // Suppress transient waits during seeks or non-buffering states.
            guard !isSeeking, isWaitingForBuffer else { return }
            state = .loading
        @unknown default:
            break
        }
    }
}
