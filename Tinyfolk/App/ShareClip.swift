import AVFoundation
import UIKit
import SwiftUI

/// Free one-tap share: a 5-second video of the 3D view (both halves on a half-open iPhone Duo), with a small
/// "Tinyfolk" watermark. Frames come straight from the scene views, so no screen-recording permission is needed and
/// nothing else on screen is captured. Long recordings with sound stay a Pro feature (ReplayKit).
@MainActor
final class ShareClip: ObservableObject {
    static let seconds: Double = 5
    static let fps: Int32 = 30

    @Published private(set) var making = false
    @Published private(set) var progress: Double = 0
    @Published var ready: URL?
    @Published var error: String?

    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var link: CADisplayLink?
    private var frame: Int64 = 0
    private var startedAt: CFTimeInterval = 0
    private var lastPTS: Double = -1
    private var size: CGSize = .zero
    private weak var source: HoloView?
    private var url: URL?
    private lazy var mark: UIImage = Self.watermark()

    func start(from view: HoloView) {
        guard !making else { return }
        let total = view.clipSize()
        // Even dimensions, at most 1080 on the long side.
        let scale = min(1, 1080 / max(total.width, total.height))
        size = CGSize(width: (total.width * scale / 2).rounded() * 2, height: (total.height * scale / 2).rounded() * 2)
        guard size.width >= 16, size.height >= 16 else { return }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("Tinyfolk \(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: u)
        do {
            let w = try AVAssetWriter(outputURL: u, fileType: .mp4)
            let settings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
            ]
            let i = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            i.expectsMediaDataInRealTime = true
            let a = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
            ])
            guard w.canAdd(i) else { throw NSError(domain: "Tinyfolk", code: 1) }
            w.add(i)
            guard w.startWriting() else { throw w.error ?? NSError(domain: "Tinyfolk", code: 2) }
            w.startSession(atSourceTime: .zero)
            writer = w; input = i; adaptor = a; url = u; source = view
        } catch {
            self.error = String(localized: "The clip could not be made. Please try again.")
            return
        }
        frame = 0
        lastPTS = -1
        startedAt = CACurrentMediaTime()
        progress = 0
        making = true
        Haptics.shared.soft(0.5)
        let l = CADisplayLink(target: ClipTick(self), selector: #selector(ClipTick.tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
        l.add(to: .main, forMode: .common)
        link = l
    }

    fileprivate func tick() {
        guard making, let view = source, let input, let adaptor else { return }
        // Real time, not frame count: if a device captures slower than 30 fps the clip is still 5 seconds long and
        // plays at true speed.
        let elapsed = CACurrentMediaTime() - startedAt
        if elapsed >= Self.seconds { finish(); return }
        guard elapsed - lastPTS >= 1 / Double(Self.fps) * 0.9 else { return }
        guard input.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { return }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb else { return }
        let image = view.clipFrame(pixelHeight: size.height)
        CVPixelBufferLockBaseAddress(pb, [])
        if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: Int(size.width), height: Int(size.height),
                               bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
            if let cg = image.cgImage { ctx.draw(cg, in: CGRect(origin: .zero, size: size)) }
            // Watermark, bottom right, ~22 % of the width.
            if let m = mark.cgImage {
                let w = size.width * 0.22, h = w * CGFloat(m.height) / CGFloat(m.width)
                ctx.setAlpha(0.85)
                ctx.draw(m, in: CGRect(x: size.width - w - size.width * 0.03, y: size.width * 0.03, width: w, height: h))
            }
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        adaptor.append(pb, withPresentationTime: CMTime(seconds: elapsed, preferredTimescale: 600))
        lastPTS = elapsed
        frame += 1
        progress = min(1, elapsed / Self.seconds)
    }

    private func finish() {
        link?.invalidate()
        link = nil
        guard let writer, let input, let url else { making = false; return }
        input.markAsFinished()
        writer.finishWriting { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.making = false
                if writer.status == .completed { self.ready = url; Haptics.shared.wave() } else {
                    self.error = String(localized: "The clip could not be made. Please try again.")
                }
                self.writer = nil; self.input = nil; self.adaptor = nil
            }
        }
    }

    /// A small rounded "Tinyfolk" tag with the app's glow colour.
    static func watermark() -> UIImage {
        let text = "Tinyfolk" as NSString
        let font = UIFont.systemFont(ofSize: 44, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white]
        let ts = text.size(withAttributes: attrs)
        let size = CGSize(width: ts.width + 56, height: ts.height + 24)
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in
            let r = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2)
            UIColor(white: 0, alpha: 0.45).setFill()
            r.fill()
            UIColor(red: 0.42, green: 0.85, blue: 1, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 18, y: size.height / 2 - 7, width: 14, height: 14)).fill()
            text.draw(at: CGPoint(x: 40, y: 12), withAttributes: attrs)
        }
    }
}

private final class ClipTick: NSObject {
    weak var clip: ShareClip?
    init(_ c: ShareClip) { clip = c }
    @MainActor @objc func tick() { clip?.tick() }
}

/// System share sheet for the finished clip.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let done: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.completionWithItemsHandler = { _, _, _, _ in done() }
        return vc
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
