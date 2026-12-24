import AVFoundation
import AppKit
import Defaults
import SwiftUI

/// Hosts a capture preview layer.
struct CameraPreviewLayerView: NSViewRepresentable {
    let previewLayer: AVCaptureVideoPreviewLayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer = CALayer()
        previewLayer.frame = view.bounds
        previewLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer?.addSublayer(previewLayer)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if previewLayer.superlayer !== view.layer {
            previewLayer.removeFromSuperlayer()
            previewLayer.frame = view.bounds
            view.layer?.addSublayer(previewLayer)
        }
    }
}

/// Square, mirrored camera preview with placeholder and permission states.
struct CameraPreviewView: View {
    @ObservedObject var webcamManager: WebcamManager
    @EnvironmentObject var vm: DynamacViewModel
    @Default(.mirrorShape) private var shape
    @Default(.cornerRadiusScaling) private var scalesCorners

    private var cornerRadius: CGFloat {
        guard scalesCorners else { return MusicPlayerImageSizes.cornerRadiusInset.opened }
        return vm.notchState == .open
            ? MusicPlayerImageSizes.cornerRadiusInset.opened
            : MusicPlayerImageSizes.cornerRadiusInset.closed
    }

    private var denied: Bool {
        webcamManager.authorizationStatus == .denied || webcamManager.authorizationStatus == .restricted
    }

    var body: some View {
        ZStack {
            if webcamManager.isSessionRunning, let layer = webcamManager.previewLayer {
                CameraPreviewLayerView(previewLayer: layer)
                    .scaleEffect(x: -1, y: 1)
                    .accessibilityHidden(true)
            } else {
                placeholder
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(mirrorShape)
        .contentShape(mirrorShape)
        .onTapGesture { vm.toggleCameraPreview() }
        .onDisappear { webcamManager.stopSession() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Camera mirror")
        .accessibilityValue(webcamManager.isSessionRunning ? "On" : "Off")
    }

    private var mirrorShape: AnyShape {
        shape == .circle
            ? AnyShape(Circle())
            : AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            Color.black.opacity(0.75)
            VStack(spacing: 4) {
                Image(systemName: denied ? "exclamationmark.triangle.fill" : "camera.fill")
                    .font(.system(size: 18, weight: .medium))
                Text(denied ? "Access Denied" : "Mirror")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.7))
        }
    }
}
