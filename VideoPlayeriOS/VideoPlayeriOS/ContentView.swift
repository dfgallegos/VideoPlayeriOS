//
//  ContentView.swift
//  VideoPlayeriOS
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import SwiftUI
import AVFoundation
import PlayerCoordinator
import PlayerCore
import PlayerEngineAVKit

struct ContentView: View {
    @StateObject private var session = LocalVideoSession()
    
    var body: some View {
        SinglePlayerTestView(
            player: session.engine.player,
            coordinator: session.coordinator
        )
        .task {
            await session.loadLocalVideo(named: "card")
        }
    }
}

private struct SinglePlayerTestView: View {
    let player: AVPlayer
    @ObservedObject var coordinator: PlayerCoordinator
    @State private var isDraggingSlider = false
    @State private var dragTime: Double = 0
    
    var body: some View {
        VStack(spacing: 20) {
            VideoSurfaceView(player: player)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            
            Text("Estado: \(String(describing: coordinator.state))")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            
            if coordinator.duration > 0 {
                Slider(
                    value: Binding(
                        get: { isDraggingSlider ? dragTime : coordinator.currentTime },
                        set: { dragTime = $0 }
                    ),
                    in: 0...coordinator.duration,
                    onEditingChanged: { editing in
                        if editing {
                            dragTime = coordinator.currentTime
                            isDraggingSlider = true
                        } else {
                            coordinator.seek(to: dragTime)
                            isDraggingSlider = false
                        }
                    }
                )
                
                HStack {
                    Text(formatTime(coordinator.currentTime))
                    Spacer()
                    Text(formatTime(coordinator.duration))
                }
                .font(.caption.monospacedDigit())
            }
            
            HStack(spacing: 28) {
                Button("-5s") {
                    let target = max(0, coordinator.currentTime - 5)
                    coordinator.seek(to: max(0, target))
                }
                
                Button(coordinator.state == .playing ? "Pausar" : "Play") {
                    if coordinator.state == .playing {
                        coordinator.pause()
                    } else {
                        if coordinator.state == .ended {
                            coordinator.seek(to: 0)
                        }
                        coordinator.play()
                    }
                }
                .buttonStyle(.borderedProminent)
                
                Button("+5s") {
                    let target = min(coordinator.duration, coordinator.currentTime + 5)
                    coordinator.seek(to: target)
                }
            }
        }
        .padding()
    }
    
    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

#Preview {
    ContentView()
}
