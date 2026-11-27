//
//  LocalVideoSession.swift
//  VideoPlayeriOS
//
//  Created by Dario Gallegos on 25/11/26.
//

import AVFoundation
import PlayerCore
import PlayerCoordinator
import PlayerEngineAVKit
import Combine

@MainActor
final class LocalVideoSession: ObservableObject {
    
    let engine: AVKitPlaybackEngine
    let coordinator: PlayerCoordinator
    
    init() {
        let engine = AVKitPlaybackEngine()
        self.engine = engine
        self.coordinator = PlayerCoordinator(engine: engine, adProvider: nil)
    }
    
    func loadLocalVideo(named name: String, ext: String = "mp4") async {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
            print("⚠️ No se encontró \(name).\(ext) en el Bundle")
            return
        }
        
        // Garantiza sonido en el iPhone XR aunque esté en modo silencio
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        
        await engine.load(url: url)
    }
}
