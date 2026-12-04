//
//  AVPlayerObserver.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 30/11/26.
//

import AVFoundation

enum AVPlayerEvent: Sendable {
    case timeControlChanged(AVPlayer.TimeControlStatus)
    case timeUpdated(Double)
    case durationUpdated(Double)
    case itemReady
    case itemFailed(String)
    case itemEnded
}

/// Encapsula KVO, observador periódico y notificaciones de AVFoundation.
/// Emite todos los eventos en `@MainActor` y libera los tokens en `deinit`.
///
/// Invariante de `@unchecked Sendable`:
/// - Toda configuración y disparo de `handlers` ocurre en `@MainActor`.
/// - `deinit` solo se ejecuta cuando ya no existe ninguna otra referencia viva.
final class AVPlayerObserver: @unchecked Sendable {
    private let player: AVPlayer
    private let timeUpdateInterval: Double
    private var onEvent: (@MainActor @Sendable (AVPlayerEvent) -> Void)?
    
    private var timeObserver: Any?
    private var playerKvoTokens: [NSKeyValueObservation] = []
    private var itemKvoTokens: [NSKeyValueObservation] = []
    private var itemNotifications: [NSObjectProtocol] = []
    
    init(player: AVPlayer, timeUpdateInterval: Double = 0.25) {
        self.player = player
        self.timeUpdateInterval = max(0.05, timeUpdateInterval)
    }
    
    deinit {
        playerKvoTokens.removeAll()
        itemKvoTokens.removeAll()
        
        for itemNotification in itemNotifications {
            NotificationCenter.default.removeObserver(itemNotification)
        }
        
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
    }
    
    // MARK: - Observation player
    
    @MainActor
    func start(onEvent: @escaping @MainActor @Sendable (AVPlayerEvent) -> Void) {
        self.onEvent = onEvent
        guard playerKvoTokens.isEmpty else { return }

        let controlToken = player.observe(\.timeControlStatus, options: .new) { [weak self] _,_ in
            // No sabemos si el evento timeControlStatus viene en hilo principal, por lo que necesitamos saltar a el obligatoriamente
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.onEvent?(.timeControlChanged(self.player.timeControlStatus))
                
            }
        }
        playerKvoTokens.append(controlToken)
        
        let interval = CMTime(seconds: timeUpdateInterval, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            // Evento en la queue main, no hace falta el Task, por lo que con assumeIsolated le dices al compilador que ya estas en el hilo principal
            let seconds = time.seconds
            guard seconds.isFinite else { return }
            MainActor.assumeIsolated {
                self?.onEvent?(.timeUpdated(seconds))
            }
        }
    }
    
    // MARK: - Observación del ítem actual (se recrea en cada load / se limpia en unload)
    
    @MainActor
    func observeItem(_ item: AVPlayerItem) {
        stopObservingItem()
        let itemID = ObjectIdentifier(item)
        
        let statusToken = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            let status = observedItem.status
            let reason = observedItem.error?.localizedDescription ?? "AVPlayerItem failed"
            
            Task { @MainActor [weak self] in
                guard let self, self.isCurrentItem(itemID) else { return }
                switch status {
                case .readyToPlay:
                    self.onEvent?(.itemReady)
                case .failed:
                    self.onEvent?(.itemFailed(reason))
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }
        }
        itemKvoTokens.append(statusToken)
        
        let durationToken = item.observe(\.duration, options: [.initial, .new]) { [weak self] observedItem, _ in
            let seconds = observedItem.duration.seconds
            guard seconds.isFinite, seconds > 0 else { return }
            
            Task { @MainActor [weak self] in
                guard let self, self.isCurrentItem(itemID) else { return }
                self.onEvent?(.durationUpdated(seconds))
            }
        }
        itemKvoTokens.append(durationToken)
        
        let endToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isCurrentItem(itemID) else { return }
                self.onEvent?(.itemEnded)
            }
        }
        itemNotifications.append(endToken)
        
        let failToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] notification in
            let reason = (notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?
                .localizedDescription ?? "Playback failed before end"
            
            MainActor.assumeIsolated {
                guard let self, self.isCurrentItem(itemID) else { return }
                self.onEvent?(.itemFailed(reason))
            }
        }
        itemNotifications.append(failToken)
    }
    
    @MainActor
    func stopObservingItem() {
        itemKvoTokens.removeAll()
        for token in itemNotifications {
            NotificationCenter.default.removeObserver(token)
        }
        itemNotifications.removeAll()
    }
    
    @MainActor
    private func isCurrentItem(_ itemID: ObjectIdentifier) -> Bool {
        guard let current = player.currentItem else { return false }
        return ObjectIdentifier(current) == itemID
    }
}
 
