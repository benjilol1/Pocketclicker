import Foundation
import UIKit
import AVFoundation
import CoreVideo

enum WallpaperExporter {
    static func exportAnimatedWallpaper(backdrop: StageBackdrop) async throws -> URL {
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChazAndRiley-\(backdrop.rawValue)-16ProMax.mp4")
        try? FileManager.default.removeItem(at: outURL)

        let width = 1290
        let height = 2796
        let fps: Int32 = 30
        let totalFrames = 180 // 6.0s seamless loop at 30 FPS

        guard let resRoot = Bundle.main.url(forResource: "SharedResources", withExtension: nil) else {
            throw NSError(domain: "WallpaperExporter", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing SharedResources."])
        }
        let pipRoot = resRoot.appendingPathComponent("PiPFrames", isDirectory: true)
        var chazFrames: [CGImage] = []
        var rileyFrames: [CGImage] = []
        for idx in 0..<24 {
            if let img = UIImage(contentsOfFile: pipRoot.appendingPathComponent("chaz/f\(idx).png").path)?.cgImage {
                chazFrames.append(img)
            }
            if let img = UIImage(contentsOfFile: pipRoot.appendingPathComponent("riley/f\(idx).png").path)?.cgImage {
                rileyFrames.append(img)
            }
        }
        guard !chazFrames.isEmpty && !rileyFrames.isEmpty else {
            throw NSError(domain: "WallpaperExporter", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing character frames."])
        }

        let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 8_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )

        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let colorSpace = CGColorSpaceCreateDeviceRGB()

        for fi in 0..<totalFrames {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            guard let pool = adaptor.pixelBufferPool else { break }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pb)
            guard let pixelBuffer = pb else { continue }

            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            if let ctx = CGContext(
                data: CVPixelBufferGetBaseAddress(pixelBuffer),
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                space: colorSpace,
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            ) {
                let u = Double(fi) / Double(totalFrames)
                let ang = 2.0 * Double.pi * u
                drawWallpaperFrame(ctx: ctx, w: width, h: height, u: u, ang: ang, backdrop: backdrop, chaz: chazFrames, riley: rileyFrames)
            }
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

            let pts = CMTime(value: CMTimeValue(fi), timescale: fps)
            adaptor.append(pixelBuffer, withPresentationTime: pts)
        }

        input.markAsFinished()
        await writer.finishWriting()
        if let err = writer.error { throw err }
        return outURL
    }

    private static func drawWallpaperFrame(
        ctx: CGContext, w: Int, h: Int, u: Double, ang: Double,
        backdrop: StageBackdrop, chaz: [CGImage], riley: [CGImage]
    ) {
        let W = CGFloat(w), H = CGFloat(h)
        let rect = CGRect(x: 0, y: 0, width: W, height: H)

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
            ctx.setFillColor(UIColor(red: 11/255, green: 17/255, blue: 22/255, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.25))
            for i in 0..<24 {
                let fx = CGFloat(80 + (i * 197) % (w - 160)) + CGFloat(cos(ang + Double(i)) * 42.0)
                let fy = CGFloat(240 + (i * 263) % Int(H * 0.56)) + CGFloat(sin(ang * 2.0 + Double(i)) * 30.0)
                let glow = CGFloat(0.4 + 0.6 * (0.5 + 0.5 * sin(ang * 2.0 + Double(i) * 1.4)))
                ctx.setFillColor(UIColor(red: 0.98, green: 0.85, blue: 0.45, alpha: 0.28 * glow).cgColor)
                ctx.fillEllipse(in: CGRect(x: fx - 24, y: fy - 24, width: 48, height: 48))
                ctx.setFillColor(UIColor(red: 1.0, green: 0.98, blue: 0.82, alpha: 0.95 * glow).cgColor)
                ctx.fillEllipse(in: CGRect(x: fx - 6, y: fy - 6, width: 12, height: 12))
            }
        case .drive:
            ctx.setFillColor(UIColor(red: 12/255, green: 15/255, blue: 30/255, alpha: 1).cgColor)
            ctx.fill(rect)
            for i in 0..<4 {
                let sx = CGFloat(((Double(i) * 0.28 - u).truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0)) * W
                ctx.setFillColor(UIColor(red: 1.0, green: 0.72, blue: 0.35, alpha: 0.25).cgColor)
                ctx.fillEllipse(in: CGRect(x: sx - 110, y: H * 0.56, width: 220, height: 220))
                ctx.setFillColor(UIColor(red: 1.0, green: 0.90, blue: 0.65, alpha: 0.88).cgColor)
                ctx.fillEllipse(in: CGRect(x: sx - 18, y: H * 0.56 + 92, width: 36, height: 36))
            }
            ctx.setFillColor(UIColor(red: 10/255, green: 12/255, blue: 18/255, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: W, height: H * 0.24))
        case .rain:
            ctx.setFillColor(UIColor(red: 16/255, green: 26/255, blue: 42/255, alpha: 1).cgColor)
            ctx.fill(rect)
            ctx.setStrokeColor(UIColor(red: 0.72, green: 0.86, blue: 1.0, alpha: 0.26).cgColor)
            ctx.setLineWidth(3.0)
            for i in 0..<50 {
                let rx = CGFloat((i * 83) % w)
                let ry = CGFloat(((Double(i * 137) / Double(h) - u * 2.0).truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0)) * H
                ctx.move(to: CGPoint(x: rx, y: ry))
                ctx.addLine(to: CGPoint(x: rx - 10, y: ry - 48))
            }
            ctx.strokePath()
        }

        // Draw Chaz & Riley comfortably in lower-middle (clear of Lock Screen clock!)
        let cIdx = Int((u * 48.0).truncatingRemainder(dividingBy: 24.0))
        let rIdx = Int(((u * 48.0) + 6.0).truncatingRemainder(dividingBy: 24.0))
        let bobC = CGFloat(sin(ang * 2.0) * 9.0)
        let bobR = CGFloat(sin(ang * 2.0 + 1.1) * 7.0)

        // CoreGraphics origin is bottom-left!
        let spriteSize: CGFloat = 620
        let baseY: CGFloat = 460
        ctx.setFillColor(UIColor(white: 0, alpha: 0.42).cgColor)
        ctx.fillEllipse(in: CGRect(x: 130, y: baseY - 12, width: 420, height: 54))
        ctx.fillEllipse(in: CGRect(x: 730, y: baseY - 12, width: 420, height: 54))

        ctx.draw(chaz[cIdx], in: CGRect(x: 35, y: baseY + bobC, width: spriteSize, height: spriteSize))
        ctx.draw(riley[rIdx], in: CGRect(x: 635, y: baseY + bobR, width: spriteSize, height: spriteSize))
    }
}
