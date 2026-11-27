//
//  AVKitPlaybackEngine.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 2/10/26.
//

import AVFoundation
import PlayerCore

public final class AVKitPlaybackEngine: PlaybackEngine, @unchecked Sendable {
    public var delegate: PlaybackEngineDelegate?
    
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
    private var timeObserver: Any?
    private var playerKvoTokens: Set<NSKeyValueObservation> = []
    private var itemKvoTokens: Set<NSKeyValueObservation> = []
    private var itemEndObserver: NSObjectProtocol?
    private var isSeeking = false
    
    public init(player: AVPlayer = AVPlayer()) {
        self.player = player
        setupPlayerObservers()
    }
    
    deinit {
        removeObservers()
    }
    
    public func play() {
        player.play()
    }
    
    public func pause() {
        player.pause()
    }
    
    public func seek(to time: Double) {
        let playerActualBefore = player.currentTime().seconds
        
        let upperBound = duration > 0 ? duration : time
        let clampedTime = max(0, min(time, upperBound))
        let cmTime = CMTime(seconds: clampedTime, preferredTimescale: 600)
        
        isSeeking = true
        currentTime = clampedTime
        
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let playerActualAfter = self.player.currentTime().seconds
                if finished {
                    self.isSeeking = false
                    if playerActualAfter.isFinite {
                        self.currentTime = playerActualAfter
                    }
                }
            }
        }
    }
    
    // MARK: - Carga contenido
    
    /// Precarga el asset en background y deja el primer fotograma listo en estado .paused.
    public func load(url: URL) async {
        await MainActor.run {
            self.removeItemObservers()
            self.currentTime = 0
            self.duration = 0
            self.state = .loading
        }
        
        let asset = AVURLAsset(url: url)
        
        do {
            let isPlayable = try await asset.load(.isPlayable)
            try Task.checkCancellation()
            
            guard isPlayable else {
                throw URLError(.cannotDecodeContentData)
            }
            
            let assetDuration = try await asset.load(.duration)
            try Task.checkCancellation()

            
            let item = AVPlayerItem(asset: asset)
            
            await MainActor.run {
                // TODO: es necesaro volver a preguntar si la tarea no se ha cancelado teniendo en cuenta los Task.CheckCancellation de antes
                
                guard !Task.isCancelled else { return }
                self.player.replaceCurrentItem(with: item)
                self.setupItemObservers(for: item)
                if assetDuration.seconds.isFinite && assetDuration.seconds > 0 {
                    self.duration = assetDuration.seconds
                }
            }
        } catch is CancellationError {
            // Carga cancelada; no emitimos error.
        } catch {
            await MainActor.run {
                self.state = .error(message: error.localizedDescription)
            }
        }
    }
    
    /// Libera el item de memoria cuando el reproductor ya no se necesita.
    //TODO: Preguntar porque englobamos la funcion como mainActory no solo las propiedades escepto player y remove observers
    @MainActor
    public func unload() {
        player.pause()
        removeObservers()
        player.replaceCurrentItem(with: nil)
        currentTime = 0
        duration = 0
        state = .idle
    }
}

// MARK: - Observers (KVO & Notifications)

private extension AVKitPlaybackEngine {
    func setupPlayerObservers() {
        // 1. Observar el estado de reproducción (Play / Pause / Buffering)
        let controlToken = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            Task { @MainActor in
                guard let self else { return }
                
                switch status {
                case .playing:
                    self.state = .playing
                case .paused:
                    if self.player.currentItem != nil && self.state != .ended {
                        self.state = .paused
                    }
                case .waitingToPlayAtSpecifiedRate:
                    self.state = .loading
                @unknown default:
                    break
                }
            }
        }
        
        playerKvoTokens.insert(controlToken)
        
        // 2. Observador de tiempo (cada medio segundo)
        // TODO: prguntar por si el intervalo es mejor cada 0.5 o 0.25
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self, !self.isSeeking else { return }
            let seconds = time.seconds
            if seconds.isFinite {
                self.currentTime = seconds
            }
        }
    }
    
    func setupItemObservers(for item: AVPlayerItem) {
        // Observar errores o si el item está listo
        let statusToken = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            let errorMsg = item.error?.localizedDescription ?? "Error desconocido al cargar AVPlayerItem"
            
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch status {
                case .readyToPlay:
                    if self.state == .loading {
                        self.state = .paused
                    }
                case .failed:
                    self.state = .error(message: errorMsg)
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }
        }
        itemKvoTokens.insert(statusToken)
        
        // Observar la duración del video (no está disponible instantáneamente)
        let durationToken = item.observe(\.duration, options: [.new]) { [weak self] item, _ in
            let seconds = item.duration.seconds
            guard seconds.isFinite && seconds > 0 else { return }
            Task { @MainActor [weak self] in
                self?.duration = seconds
            }
        }
        itemKvoTokens.insert(durationToken)
        
        // Observar cuando el video termina
        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.state = .ended
        }
    }
    
    // TODO: entender mejor porque tenemos remove Item Observer y remove Observer
    
    func removeItemObservers() {
        itemKvoTokens.removeAll()
        if let itemEndObserver {
            NotificationCenter.default.removeObserver(itemEndObserver)
            self.itemEndObserver = nil
        }
    }
    
    func removeObservers() {
        removeItemObservers()
        playerKvoTokens.removeAll()
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
    }
}
