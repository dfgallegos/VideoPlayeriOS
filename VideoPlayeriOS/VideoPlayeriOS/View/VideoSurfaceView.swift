//
//  VideoSurfaceView.swift
//  VideoPlayeriOS
//
//  Created by Dario Gallegos on 25/11/26.
//

import AVFoundation
import SwiftUI

// Using UIView to access all layer control video

final class PlayerContainerUIView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    
    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

struct VideoSurfaceView: UIViewRepresentable {
    let player: AVPlayer
    
    func makeUIView(context: Context) -> PlayerContainerUIView {
        let view = PlayerContainerUIView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }
    
    func updateUIView(_ uiView: PlayerContainerUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}
