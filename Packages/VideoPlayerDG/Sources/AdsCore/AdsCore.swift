//
//  AdInterfaces.swift
//  VideoPlayerDG
//
//  Created by Dario Gallegos Quishpe(UST,ES) on 1/10/26.
//

import UIKit

/// Eventos que el proveedor de anuncios comunica hacia arriba (al Coordinator).
@MainActor
public protocol AdProviderDelegate: AnyObject {
    /// IMA necesita que el video principal se pause (ej. entra un mid-roll).
    func adProviderDidRequestContentPause(_ provider: AdProvider)
    
    /// IMA indica que el video principal debe reanudarse.
    func adProviderDidRequestContentResume(_ provider: AdProvider)
    
    /// Métodos de tracking y estado de la publicidad.
    func adProviderDidStartAd(_ provider: AdProvider)
    func adProviderDidFinishAd(_ provider: AdProvider)
    func adProvider(_ provider: AdProvider, didFailWithError error: Error)
}

/// Contrato para inyectar cualquier proveedor publicitario (IMA, Freewheel, etc.)
@MainActor
public protocol AdProvider: AnyObject {
    var delegate: AdProviderDelegate? { get set }
    
    /// Recibe las vistas donde el SDK publicitario pintará sus controles y el video web.
    func requestAds(in adContainer: UIView, rootViewController: UIViewController)
    
    func play()
    func pause()
    func destroy()
}
