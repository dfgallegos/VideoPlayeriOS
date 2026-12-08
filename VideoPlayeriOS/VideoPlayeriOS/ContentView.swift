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
    let coordinator: PlayerCoordinator
    
    var body: some View {
        VStack(spacing: 20) {
            VideoSurfaceView(player: player)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            
            Text("Estado: \(String(describing: coordinator.state))")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            
            if coordinator.duration > 0 {
                PlaybackScrubberView(coordinator: coordinator)
            }
            
            HStack(spacing: 28) {
                Button("-5s") {
                    coordinator.seek(to: coordinator.currentTime - 5)
                }

                Button(coordinator.state == .playing ? "Pausar" : "Play") {
                    if coordinator.state == .playing {
                        coordinator.pause()
                    } else {
                        coordinator.play()
                    }
                }
                .buttonStyle(.borderedProminent)

                Button("+5s") {
                    coordinator.seek(to: coordinator.currentTime + 5)
                }
            }
        }
        .padding()
    }
}

private struct PlaybackScrubberView: View {
    let coordinator: PlayerCoordinator

    @State private var isDraggingSlider = false
    @State private var dragTime: Double = 0

    private var displayedTime: Double {
        isDraggingSlider ? dragTime : coordinator.currentTime
    }

    var body: some View {
        VStack(spacing: 6) {
            Slider(
                value: Binding(
                    get: { displayedTime },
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
                Text(formatTime(displayedTime))
                Spacer()
                Text(formatTime(coordinator.duration))
            }
            .font(.caption.monospacedDigit())
        }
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
