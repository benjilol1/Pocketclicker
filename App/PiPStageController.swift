import Foundation
import UIKit
import AVKit
import AVFoundation
import CoreMedia
import CoreVideo
import SwiftUI

/// Drives a floating Picture-in-Picture mini-stage using AVSampleBufferDisplayLayer +
/// private KVC `controlsStyle = 2` (Zero Buttons / Invis Controls) or `1` (Minimal).
/// Renders smooth 15 FPS real BUG Clicker rig.js frames + live banter bubbles + backdrops
/// straight into CVPixelBuffers so Chaz & Riley hang out over Discord, YouTube, or Safari!
@MainActor
final class PiPStageController: NSObject, ObservableObject, AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {
    @Published var isPiPActive: Bool = false
    @Published var isPiPPossible: Bool = false

    let hostView: SampleBufferHostView
    private var pipController: AVPictureInPictureController?
    private var possibleObs: NSKeyValueObservation?
    private var renderTimer: Timer?

    private var chazFrames: [CGImage] = []
    private var rileyFrames: [CGImage] = []
    private var frameTick: Int = 0
    private var bubbleSpeaker: String = "Chaz"
    private var bubbleText: String = "Hey! Just chilling down here!"
    private var bubbleColor: UIColor = UIColor(red: 91/255, green: 90/255, blue: 181/255, alpha: 1)
    private var banterBeatIndex: Int = 0
    private var activeBanter: [BanterBeat] = []
    private var lastLineSwap: Date = Date()

    var backdrop: StageBackdrop = .oled
    var hideAllControls: Bool = true {
        didSet { applyControlStyle() }
    }
    var autoFloatOnBackground: Bool = true {
        didSet { pipController?.canStartPictureInPictureAutomaticallyFromInline = autoFloatOnBackground }
    }

    private let renderW = 540
    private let renderH = 300

    override init() {
        self.hostView = SampleBufferHostView(frame: CGRect(x: 0, y: 0, width: 270, height: 150))
        super.init()
        loadFrames()
        setupPiP()
    }

    private func loadFrames() {
        guard let resRoot = Bundle.main.url(forResource: "SharedResources", withExtension: nil) else { return }
        let pipRoot = resRoot.appendingPathComponent("PiPFrames", isDirectory: true)
        for idx in 0..<24 {
            if let img = UIImage(contentsOfFile: pipRoot.appendingPathComponent("chaz/f\(idx).png").path)?.cgImage {
                chazFrames.append(img)
            }
            if let img = UIImage(contentsOfFile: pipRoot.appendingPathComponent("riley/f\(idx).png").path)?.cgImage {
                rileyFrames.append(img)
            }
        }
    }

    private func setupPiP() {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }

        // Ensure audio session is active so iOS enables PiP reliably
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setActive(true)

        let layer = hostView.displayLayer
        layer.videoGravity = .resizeAspectFill
        var timebase: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &timebase)
        if let tb = timebase {
            layer.controlTimebase = tb
            CMTimebaseSetTime(tb, time: .zero)
            CMTimebaseSetRate(tb, rate: 1.0)
        }

        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: layer,
            playbackDelegate: self
        )
        let ctrl = AVPictureInPictureController(contentSource: source)
        ctrl.delegate = self
        ctrl.requiresLinearPlayback = true
        ctrl.canStartPictureInPictureAutomaticallyFromInline = autoFloatOnBackground
        self.pipController = ctrl
        applyControlStyle()

        possibleObs = ctrl.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] _, change in
            Task { @MainActor in
                self?.isPiPPossible = change.newValue ?? false
            }
        }

        // Prime the display layer with an initial frame so PiP becomes immediately possible
        enqueueNextFrame()
        startRenderLoop()
    }

    func applyControlStyle() {
        guard let ctrl = pipController else { return }
        // 2 = hides ALL playback, close, and restore buttons ("Invis Controls" PiP)
        // 1 = hides playback scrubber/play buttons while keeping close/restore corner buttons
        ctrl.setValue(hideAllControls ? 2 : 1, forKey: "controlsStyle")
    }

    func syncBubble(speaker: String, text: String, hex: String) {
        self.bubbleSpeaker = speaker.components(separatedBy: " ").first ?? speaker
        self.bubbleText = text
        self.bubbleColor = UIColor(Color(hex: hex))
        self.lastLineSwap = Date()
    }

    func togglePiP() {
        guard let ctrl = pipController else { return }
        if ctrl.isPictureInPictureActive {
            ctrl.stopPictureInPicture()
        } else {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, options: [.mixWithOthers])
            try? session.setActive(true)
            applyControlStyle()
            enqueueNextFrame()
            ctrl.startPictureInPicture()
        }
    }

    private func startRenderLoop() {
        renderTimer?.invalidate()
        // 15 FPS when PiP is active, 1 FPS keep-alive pulse when idle in-app to save battery
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                if self.isPiPActive || self.frameTick % 15 == 0 {
                    self.enqueueNextFrame()
                } else {
                    self.frameTick += 1
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.renderTimer = timer
    }

    private func maybeAdvancePiPBanter() {
        guard isPiPActive, Date().timeIntervalSince(lastLineSwap) > 4.2 else { return }
        lastLineSwap = Date()

        if activeBanter.isEmpty || banterBeatIndex >= activeBanter.count {
            if let bank = CompanionStore.shared.loadDialogueBank(), !bank.banter.isEmpty {
                activeBanter = bank.banter.randomElement()?.beats ?? []
                banterBeatIndex = 0
            }
        }
        if banterBeatIndex < activeBanter.count {
            let beat = activeBanter[banterBeatIndex]
            banterBeatIndex += 1
            bubbleSpeaker = (beat.who == "riley") ? "Riley" : "Chaz"
            bubbleText = beat.text
            bubbleColor = (beat.who == "riley")
                ? UIColor(red: 160/255, green: 2/255, blue: 0/255, alpha: 1)
                : UIColor(red: 91/255, green: 90/255, blue: 181/255, alpha: 1)
        }
    }

    private func enqueueNextFrame() {
        frameTick += 1
        maybeAdvancePiPBanter()

        let layer = hostView.displayLayer
        if layer.status == .failed {
            layer.flush()
        }

        guard let pixelBuf = renderPixelBuffer() else { return }
        var formatDesc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pixelBuf, formatDescriptionOut: &formatDesc)
        guard let fmt = formatDesc else { return }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 15),
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuf,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: fmt,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        if let sb = sampleBuffer {
            if let attachments = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true) {
                let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
                CFDictionarySetValue(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
            }
            layer.enqueue(sb)
        }
    }

    private func renderPixelBuffer() -> CVPixelBuffer? {
        var pb: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:]
        ]
        guard CVPixelBufferCreate(kCFAllocatorDefault, renderW, renderH, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb) == kCVReturnSuccess,
              let pixelBuffer = pb else { return nil }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: renderW,
            height: renderH,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: colorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else { return nil }

        let rect = CGRect(x: 0, y: 0, width: renderW, height: renderH)
        let t = Double(frameTick) / 15.0

        // 1. Draw chosen backdrop (Pure OLED Black blends cleanest over dark apps!)
        drawPiPBackdrop(ctx: ctx, rect: rect, t: t)

        // 2. Draw smooth animated Chaz & Riley from real rig.js 24-frame sets
        if !chazFrames.isEmpty {
            let ci = (frameTick / 2) % chazFrames.count
            let bob = CGFloat(sin(t * 2.4) * 3.5)
            ctx.draw(chazFrames[ci], in: CGRect(x: 34, y: 6 + bob, width: 224, height: 224))
        }
        if !rileyFrames.isEmpty {
            let ri = ((frameTick / 2) + 8) % rileyFrames.count
            let bob = CGFloat(sin(t * 2.1 + 1.2) * 3.0)
            ctx.draw(rileyFrames[ri], in: CGRect(x: 282, y: 8 + bob, width: 224, height: 224))
        }

        // 3. Draw crisp top speech bubble (UIKit text rendering flipped into CoreGraphics)
        UIGraphicsPushContext(ctx)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(renderH))
        ctx.scaleBy(x: 1, y: -1)

        let bubbleRect = CGRect(x: 16, y: 12, width: CGFloat(renderW - 32), height: 54)
        let path = UIBezierPath(roundedRect: bubbleRect, cornerRadius: 14)
        UIColor(white: 1.0, alpha: 0.94).setFill()
        path.fill()
        bubbleColor.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 2
        path.stroke()

        let textStyle = NSMutableParagraphStyle()
        textStyle.lineBreakMode = .byTruncatingTail
        let fullStr = NSMutableAttributedString(
            string: "\(bubbleSpeaker): ",
            attributes: [
                .font: UIFont.systemFont(ofSize: 16, weight: .bold),
                .foregroundColor: bubbleColor.withAlphaComponent(0.75),
                .paragraphStyle: textStyle
            ]
        )
        fullStr.append(NSAttributedString(
            string: bubbleText,
            attributes: [
                .font: UIFont.systemFont(ofSize: 16, weight: .bold),
                .foregroundColor: bubbleColor,
                .paragraphStyle: textStyle
            ]
        ))
        fullStr.draw(in: bubbleRect.insetBy(dx: 12, dy: 8))

        ctx.restoreGState()
        UIGraphicsPopContext()

        return pixelBuffer
    }

    private func drawPiPBackdrop(ctx: CGContext, rect: CGRect, t: Double) {
        switch backdrop {
        case .oled:
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.fill(rect)
        case .slate:
            ctx.setFillColor(UIColor(red: 20/255, green: 23/255, blue: 34/255, alpha: 1).cgColor)
            ctx.fill(rect)
        case .fireflies:
            ctx.setFillColor(UIColor(red: 18/255, green: 22/255, blue: 42/255, alpha: 1).cgColor)
            ctx.fill(rect)
            for i in 0..<10 {
                let fx = CGFloat((Double(i) * 53.0 + sin(t * 0.7 + Double(i)) * 18.0).truncatingRemainder(dividingBy: Double(renderW)))
                let fy = CGFloat(65.0 + Double((i * 37) % 180) + cos(t * 0.9 + Double(i)) * 12.0)
                let glow = CGFloat(0.45 + 0.55 * (0.5 + 0.5 * sin(t * 2.4 + Double(i))))
                ctx.setFillColor(UIColor(red: 1.0, green: 0.90, blue: 0.55, alpha: 0.85 * glow).cgColor)
                ctx.fillEllipse(in: CGRect(x: fx - 3, y: fy - 3, width: 6, height: 6))
            }
        case .drive:
            ctx.setFillColor(UIColor(red: 12/255, green: 14/255, blue: 26/255, alpha: 1).cgColor)
            ctx.fill(rect)
            for i in 0..<3 {
                let rawX = (Double(i) * 210.0 - t * 145.0).truncatingRemainder(dividingBy: Double(renderW + 120))
                let lx = CGFloat(rawX < -60 ? rawX + Double(renderW + 120) : rawX)
                ctx.setFillColor(UIColor(red: 1.0, green: 0.72, blue: 0.35, alpha: 0.25).cgColor)
                ctx.fillEllipse(in: CGRect(x: lx - 38, y: 175, width: 76, height: 76))
                ctx.setFillColor(UIColor(red: 1.0, green: 0.88, blue: 0.62, alpha: 0.75).cgColor)
                ctx.fillEllipse(in: CGRect(x: lx - 7, y: 206, width: 14, height: 14))
            }
        case .rain:
            ctx.setFillColor(UIColor(red: 16/255, green: 26/255, blue: 42/255, alpha: 1).cgColor)
            ctx.fill(rect)
            ctx.setStrokeColor(UIColor(red: 0.7, green: 0.85, blue: 1.0, alpha: 0.28).cgColor)
            ctx.setLineWidth(1.5)
            for i in 0..<24 {
                let rx = CGFloat((i * 29) % renderW)
                let ry = CGFloat((Double(i * 41) + t * 240.0).truncatingRemainder(dividingBy: Double(renderH)))
                ctx.move(to: CGPoint(x: rx, y: CGFloat(renderH) - ry))
                ctx.addLine(to: CGPoint(x: rx - 4, y: CGFloat(renderH) - ry - 14))
            }
            ctx.strokePath()
        }
    }

    // MARK: - AVPictureInPictureControllerDelegate
    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isPiPActive = true
            self.applyControlStyle()
        }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isPiPActive = false
        }
    }

    // MARK: - AVPictureInPictureSampleBufferPlaybackDelegate
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {}
    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: .positiveInfinity)
    }
    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool { false }
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

final class SampleBufferHostView: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
}

struct PiPHostViewRepresentable: UIViewRepresentable {
    let hostView: SampleBufferHostView
    func makeUIView(context: Context) -> SampleBufferHostView { hostView }
    func updateUIView(_ uiView: SampleBufferHostView, context: Context) {}
}
