//
//  AVAssetLoader.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos on 30/11/26.
//

import AVFoundation
import PlayerCore

struct LoadedAsset {
    let asset: AVURLAsset
    let duration: Double
}

struct AVAssetLoader: Sendable {

    /// @Concurrent fuerza a que el método load se ejecute en un hilo de fondo, aunque se llame desde un @MainActor
    /// -> sending LoadedAsset dice: cree el objeto LoadedAsset en un hilo de fondo y te lo entrego a ti @MainActor (hilo principal), y no lo vuelvo a tocar. Así puedo enviar
    /// un objeto entre dos contextos con seguridad (hilo fondo, hilo principal)
    @concurrent
    func load(url: URL) async throws -> sending LoadedAsset {
        let asset = AVURLAsset(url: url)

        let (isPlayable, assetDuration) = try await asset.load(.isPlayable, .duration)
        // Comprobamos que la tarea no se cancelo mientras el sistema leia el archivo
        // por ejemplo, si el usuario hizo scroll rápido en una lista de texto + video
        try Task.checkCancellation()

        guard isPlayable else {
            throw PlayerError.notPlayable
        }

        let seconds = assetDuration.seconds
        let validDuration = (seconds.isFinite && seconds > 0) ? seconds : 0

        return LoadedAsset(asset: asset, duration: validDuration)
    }
}
