import SwiftUI
import SceneKit

/// Two scene views over one shared scene: on a half-open iPhone Duo the upper one covers the upper half (the
/// backdrop) and the lower one the lower half (the floor), each with its own off-axis camera. On a flat screen the
/// lower view covers everything. A display link drives the engine and the world once per frame.
final class HoloView: UIView {
    let engine: Engine
    let upperView = SCNView(frame: .zero)
    let lowerView = SCNView(frame: .zero)
    var fold: CGRect? { didSet { if fold != oldValue { setNeedsLayout() } } }
    var onTouch: (() -> Void)?

    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var shownPresentation: Presentation?
    private var shownFold: CGRect?
    private var shownSize: CGSize = .zero

    init(engine: Engine) {
        self.engine = engine
        super.init(frame: .zero)
        engine.holoView = self
        backgroundColor = .black
        for v in [upperView, lowerView] {
            v.scene = engine.world.scene
            v.antialiasingMode = .multisampling4X
            v.preferredFramesPerSecond = 60
            v.rendersContinuously = true
            v.isPlaying = true
            v.backgroundColor = .black
            v.isUserInteractionEnabled = false
            v.isJitteringEnabled = false
            addSubview(v)
        }
        upperView.pointOfView = engine.world.camUpper
        lowerView.pointOfView = engine.world.camLower
        upperView.isHidden = true
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
        isAccessibilityElement = true
        accessibilityLabel = String(localized: "Tinyfolk stage")
        accessibilityHint = String(localized: "Tap the character to make it laugh.")
        accessibilityTraits = .allowsDirectInteraction
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let l = CADisplayLink(target: LinkProxy(self), selector: #selector(LinkProxy.step(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        var g = engine.geometry
        g.size = bounds.size
        g.fold = fold
        g.insets = window?.safeAreaInsets ?? safeAreaInsets
        g.interface = window?.windowScene?.interfaceOrientation ?? .portrait
        g.isPad = traitCollection.userInterfaceIdiom == .pad
        g.nativeScale = window?.screen.nativeScale ?? UIScreen.main.nativeScale
        if g != engine.geometry { engine.geometry = g }
        arrange(force: true)
    }

    fileprivate func step(_ link: CADisplayLink) {
        let t = link.targetTimestamp
        let dt = lastTime > 0 ? Float(t - lastTime) : 1 / 60
        lastTime = t
        engine.tick(t: t, dt: dt)
        arrange(force: false)
    }

    /// Positions the two scene views for the presentation the world is actually showing.
    private func arrange(force: Bool) {
        let p = engine.world.layout?.presentation ?? .diorama
        guard force || p != shownPresentation || fold != shownFold || bounds.size != shownSize else { return }
        shownPresentation = p
        shownFold = fold
        shownSize = bounds.size
        if p == .stage, let f = fold {
            upperView.isHidden = false
            // Split in the middle of the fold strip: the strip is screen too, and leaving it empty showed as a dark line.
            upperView.frame = CGRect(x: 0, y: 0, width: bounds.width, height: f.midY)
            lowerView.frame = CGRect(x: 0, y: f.midY, width: bounds.width, height: bounds.height - f.midY)
        } else {
            upperView.isHidden = true
            lowerView.frame = bounds
        }
        backgroundColor = engine.world.stage.background
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        onTouch?()
        let p = g.location(in: self)
        let target = (!upperView.isHidden && upperView.frame.contains(p)) ? upperView : lowerView
        let local = convert(p, to: target)
        engine.tap(at: local, in: target, viewPoint: p)
    }

    /// Renders the lower (or only) view to an image, for sharing a still.
    func snapshot() -> UIImage { lowerView.snapshot() }

    /// Size of what a share clip shows: both halves on the stage, else the whole view.
    func clipSize() -> CGSize {
        let s = window?.screen.scale ?? 3
        return CGSize(width: bounds.width * s, height: bounds.height * s)
    }

    /// One frame of the 3D view as the viewer sees it (upper half above the lower one on a half-open iPhone Duo).
    func clipFrame(pixelHeight: CGFloat) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = max(1, pixelHeight / max(bounds.height, 1))
        f.opaque = true
        return UIGraphicsImageRenderer(size: bounds.size, format: f).image { ctx in
            (backgroundColor ?? .black).setFill()
            ctx.fill(bounds)
            if !upperView.isHidden { upperView.snapshot().draw(in: upperView.frame) }
            lowerView.snapshot().draw(in: lowerView.frame)
        }
    }
}

@MainActor
private final class LinkProxy: NSObject {
    weak var view: HoloView?
    init(_ v: HoloView) { view = v }
    @objc func step(_ link: CADisplayLink) {
        guard let view else { link.invalidate(); return }
        view.step(link)
    }
}

struct HoloContainer: UIViewRepresentable {
    let engine: Engine
    let fold: CGRect?
    var onTouch: () -> Void = {}

    func makeUIView(context: Context) -> HoloView {
        let v = HoloView(engine: engine)
        v.onTouch = onTouch
        return v
    }

    func updateUIView(_ v: HoloView, context: Context) {
        v.fold = fold
        v.onTouch = onTouch
    }
}
