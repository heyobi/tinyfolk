import ARKit
import UIKit
import simd

/// Pure maths for ARKit face tracking, kept apart so it can be unit-tested.
enum ARFaceMath {
    /// Converts an eye position in ARKit's view space (for the current interface orientation) into the app's camera
    /// frame: x to the viewer's right as they look at the screen, y up, z out of the screen toward them.
    ///
    /// ARKit documents the face's +x axis as "the viewer's right, the face's own left". Seen from the camera, the
    /// face's own left is on the camera's right; whether view space is mirrored or not, the face x axis therefore says
    /// which view-space direction is the person's left. The person's left, as they look at the screen, is the screen's
    /// left: so local x = -(view x) when the face's x axis points along +view x, and +(view x) otherwise. Depth uses
    /// the magnitude, so the sign convention of view-space z does not matter.
    static func local(eyeView p: SIMD3<Float>, faceXAxisView fx: SIMD3<Float>) -> SIMD3<Float> {
        let sign: Float = fx.x >= 0 ? -1 : 1
        return SIMD3(p.x * sign, p.y, abs(p.z))
    }

    /// True when the face points at the camera (within about 25°).
    static func looking(faceZAxisView fz: SIMD3<Float>, facePositionView p: SIMD3<Float>) -> Bool {
        let toCamera = simd_normalize(-p)
        return simd_dot(simd_normalize(fz), toCamera) > 0.9
    }

    /// Ambient brightness 0…1 from ARKit's light estimate (lumens; about 1000 is a well-lit room).
    static func brightness(ambientIntensity: CGFloat) -> Float { Float(min(1, max(0, ambientIntensity / 1000))) }
}

/// Head tracking with ARKit on devices with a TrueDepth front camera: true 3-D eye positions at 60 Hz, up to two
/// faces. Like the Vision path, everything stays on the device and nothing is recorded.
final class ARFaceSource: NSObject, ARSessionDelegate {
    static var supported: Bool { ARFaceTrackingConfiguration.isSupported }

    struct Face { var eye: SIMD3<Float>; var looking: Bool }

    let session = ARSession()
    private let queue = DispatchQueue(label: "tinyfolk.arfaces", qos: .userInteractive)
    private let lock = NSLock()
    private var _interface: UIInterfaceOrientation = .portrait
    private(set) var running = false

    /// Called on the main queue for every frame: faces in the app's camera frame, brightness 0…1, time.
    var onFaces: (([Face], Float?, Double) -> Void)?

    override init() {
        super.init()
        session.delegate = self
        session.delegateQueue = queue
    }

    func setInterface(_ io: UIInterfaceOrientation) {
        lock.lock(); _interface = io; lock.unlock()
    }

    private var interface: UIInterfaceOrientation {
        lock.lock(); defer { lock.unlock() }
        return _interface
    }

    func start() {
        let c = ARFaceTrackingConfiguration()
        c.maximumNumberOfTrackedFaces = min(2, ARFaceTrackingConfiguration.supportedNumberOfTrackedFaces)
        c.isLightEstimationEnabled = true
        c.worldAlignment = .camera
        session.run(c, options: [.resetTracking, .removeExistingAnchors])
        running = true
    }

    func stop() {
        session.pause()
        running = false
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let view = frame.camera.viewMatrix(for: interface)
        var faces: [Face] = []
        for case let a as ARFaceAnchor in frame.anchors where a.isTracked {
            let toView = view * a.transform
            let left = (toView * a.leftEyeTransform).columns.3
            let right = (toView * a.rightEyeTransform).columns.3
            let mid = SIMD3((left.x + right.x) / 2, (left.y + right.y) / 2, (left.z + right.z) / 2)
            let fx = SIMD3(toView.columns.0.x, toView.columns.0.y, toView.columns.0.z)
            let fz = SIMD3(toView.columns.2.x, toView.columns.2.y, toView.columns.2.z)
            let pos = SIMD3(toView.columns.3.x, toView.columns.3.y, toView.columns.3.z)
            faces.append(Face(eye: ARFaceMath.local(eyeView: mid, faceXAxisView: fx),
                              looking: ARFaceMath.looking(faceZAxisView: fz, facePositionView: pos)))
        }
        let light = frame.lightEstimate.map { ARFaceMath.brightness(ambientIntensity: $0.ambientIntensity) }
        let t = frame.timestamp
        DispatchQueue.main.async { [weak self] in self?.onFaces?(faces, light, t) }
    }
}
