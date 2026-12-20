import AVFoundation
import Vision
import SwiftUI

/// Um quadro já analisado: os 13 pontos do corpo (em pixels da imagem) + tamanho da imagem.
struct PoseFrame {
    var points: [PushUpAnalyzer.Pt?]
    var width: Double
    var height: Double
}

/// Câmera frontal + Vision (VNDetectHumanBodyPoseRequest). Substitui CameraX + ML Kit do Android.
final class PoseTracker: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {

    let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "pose.camera")
    private let request = VNDetectHumanBodyPoseRequest()
    private var configured = false
    private var busy = false

    /// Chamado na thread principal a cada quadro com corpo detectado (ou sem corpo).
    var onFrame: ((PoseFrame) -> Void)?

    private static let joints: [VNHumanBodyPoseObservation.JointName] = [
        .leftShoulder, .rightShoulder, .leftElbow, .rightElbow,
        .leftWrist, .rightWrist, .leftHip, .rightHip,
        .leftKnee, .rightKnee, .leftAnkle, .rightAnkle, .nose
    ]

    /// Pede permissão e abre a câmera. `completion(true)` se deu certo.
    func start(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun(completion)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    granted ? self.configureAndRun(completion) : completion(false)
                }
            }
        default:
            completion(false)
        }
    }

    private func configureAndRun(_ completion: @escaping (Bool) -> Void) {
        queue.async {
            if !self.configured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .hd1280x720
                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async { completion(false) }
                    return
                }
                self.session.addInput(input)
                self.output.alwaysDiscardsLateVideoFrames = true
                self.output.setSampleBufferDelegate(self, queue: self.queue)
                if self.session.canAddOutput(self.output) { self.session.addOutput(self.output) }
                if let connection = self.output.connection(with: .video) {
                    if connection.isVideoOrientationSupported { connection.videoOrientation = .portrait }
                    if connection.isVideoMirroringSupported { connection.isVideoMirrored = true }
                }
                self.session.commitConfiguration()
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async { completion(true) }
        }
    }

    func stop() {
        onFrame = nil
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let w = Double(CVPixelBufferGetWidth(buffer))
        let h = Double(CVPixelBufferGetHeight(buffer))
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
        var points = [PushUpAnalyzer.Pt?](repeating: nil, count: PushUpAnalyzer.COUNT)
        do {
            try handler.perform([request])
            if let observation = request.results?.first {
                for (i, joint) in Self.joints.enumerated() {
                    if let p = try? observation.recognizedPoint(joint), p.confidence > 0 {
                        // Vision: origem embaixo à esquerda, valores de 0 a 1. Aqui: pixels, origem no topo.
                        points[i] = PushUpAnalyzer.Pt(x: Double(p.location.x) * w,
                                                      y: (1 - Double(p.location.y)) * h,
                                                      conf: Double(p.confidence))
                    }
                }
            }
        } catch {
            // quadro com erro: segue sem pontos
        }
        let frame = PoseFrame(points: points, width: w, height: h)
        DispatchQueue.main.async { [weak self] in self?.onFrame?(frame) }
    }
}

/// Mostra a imagem da câmera.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }
    func updateUIView(_ uiView: PreviewUIView, context: Context) {}

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
