import SwiftUI
import SceneKit
import UIKit
import Metal

/// Portraits of the cast and pictures of the stages for the pickers. They ship with the app, drawn ahead of time by
/// the app itself (scripts/bake-portraits.py), so the phone never spends a frame on them. A picture that is missing
/// from the bundle is drawn on a background queue and kept on disk.
enum Thumbnails {
    private static let memory: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 160
        return c
    }()

    private static let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "tinyfolk.portraits"
        q.maxConcurrentOperationCount = 1
        return q
    }()

    /// Only touched on `queue`.
    private static let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)

    /// One folder per app build: a new build may draw the friends differently.
    private static let folder: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("portraits")
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let name = "\(version)-\(build)"
        for old in (try? FileManager.default.contentsOfDirectory(atPath: caches.path)) ?? [] where old != name {
            try? FileManager.default.removeItem(at: caches.appendingPathComponent(old))
        }
        let f = caches.appendingPathComponent(name)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()

    static func key(_ spec: CharacterSpec, accessory: String? = nil) -> String { "c-\(spec.id)-\(accessory ?? "none")" }
    static func key(_ spec: StageSpec) -> String { "s-\(spec.id)" }

    static func cached(_ key: String) -> UIImage? { memory.object(forKey: key as NSString) }

    /// Makes sure the picture for a key is in memory (from disk or freshly drawn).
    @discardableResult
    static func load(_ key: String, background: Bool = false, draw: @escaping () -> UIImage) async -> UIImage {
        if let img = cached(key) { return img }
        return await withCheckedContinuation { (done: CheckedContinuation<UIImage, Never>) in
            let op = BlockOperation {
                if let img = cached(key) { done.resume(returning: img); return }
                if let u = Bundle.main.url(forResource: key, withExtension: "png"), let data = try? Data(contentsOf: u),
                   let img = UIImage(data: data)?.preparingForDisplay() {
                    memory.setObject(img, forKey: key as NSString)
                    done.resume(returning: img)
                    return
                }
                let file = folder.appendingPathComponent(key + ".png")
                if let data = try? Data(contentsOf: file), let img = UIImage(data: data)?.preparingForDisplay() {
                    memory.setObject(img, forKey: key as NSString)
                    done.resume(returning: img)
                    return
                }
                let img = autoreleasepool { draw() }
                memory.setObject(img, forKey: key as NSString)
                done.resume(returning: img)
                try? img.pngData()?.write(to: file)
            }
            op.queuePriority = background ? .veryLow : .high
            op.qualityOfService = background ? .utility : .userInitiated
            queue.addOperation(op)
        }
    }

    /// Reads the pickers' pictures into memory and paints the stage backdrops ahead of time, off the main thread and
    /// without SceneKit, so nothing competes with the scene.
    static func prewarm() async {
        for c in Cast.all { await load(key(c), background: true) { character(c) } }
        for s in Stages.all { await load(key(s), background: true) { stage(s) } }
        for s in Stages.all {
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                DispatchQueue.global(qos: .utility).async {
                    _ = StageArt.wall(s)
                    _ = StageArt.floor(s)
                    done.resume()
                }
            }
        }
        for c in Cast.all { for a in Wardrobe.all { await load(key(c, accessory: a.id), background: true) { character(c, accessory: a.id) } } }
    }

    // MARK: Drawing (on the queue)

    static func character(_ spec: CharacterSpec, accessory: String? = nil) -> UIImage {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        let rig = spec.makeRig()
        var pose = Pose()
        pose.armPlus = 0.5
        pose.headYaw = -0.25
        pose.headPitch = -0.05
        if spec.floats { pose.float = 0.05 }
        rig.apply(pose)
        spec.animate?(rig, PartMotion(t: 0.6, pose: pose))
        rig.root.eulerAngles = SCNVector3(0, 0.35, 0)
        _ = Wardrobe.attach(Wardrobe.item(accessory), to: rig, character: spec.id)
        scene.rootNode.addChildNode(rig.root)
        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.camera?.fieldOfView = 26
        cam.camera?.zNear = 0.1
        cam.position = SCNVector3(0, 0.62, 3.1)
        cam.look(at: SCNVector3(0, 0.5, 0))
        scene.rootNode.addChildNode(cam)
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 1300
        key.position = SCNVector3(-2, 4, 4)
        key.look(at: SCNVector3(0, 0.5, 0))
        scene.rootNode.addChildNode(key)
        let amb = SCNNode()
        amb.light = SCNLight()
        amb.light?.type = .ambient
        amb.light?.intensity = 500
        scene.rootNode.addChildNode(amb)
        scene.lightingEnvironment.contents = Tex.environment(top: UIColor(white: 0.95, alpha: 1), bottom: UIColor(white: 0.45, alpha: 1))
        renderer.scene = scene
        renderer.pointOfView = cam
        let img = renderer.snapshot(atTime: 0, with: CGSize(width: 320, height: 320), antialiasingMode: .multisampling4X)
        renderer.scene = nil
        return img
    }

    static func stage(_ spec: StageSpec) -> UIImage {
        let wall = StageArt.wall(spec), floor = StageArt.floor(spec)
        let size = CGSize(width: 320, height: 240)
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { ctx in
            wall.draw(in: CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.68))
            // The floor in simple perspective.
            let c = ctx.cgContext
            c.saveGState()
            c.clip(to: CGRect(x: 0, y: size.height * 0.68, width: size.width, height: size.height * 0.32))
            UIColor(patternImage: floor).setFill()
            c.fill(CGRect(x: 0, y: size.height * 0.68, width: size.width, height: size.height * 0.32))
            c.restoreGState()
            UIColor(white: 0, alpha: 0.18).setFill()
            c.fill(CGRect(x: 0, y: size.height * 0.68, width: size.width, height: 2))
            spec.ring.withAlphaComponent(0.9).setStroke()
            c.setLineWidth(3)
            c.strokeEllipse(in: CGRect(x: size.width / 2 - 46, y: size.height * 0.8, width: 92, height: 24))
        }
    }
}

/// The stages' procedural pictures, drawn once and shared by the scene and the pickers.
enum StageArt {
    private static let cache = NSCache<NSString, UIImage>()

    static func wall(_ s: StageSpec) -> UIImage { get("w-" + s.id, s.wall) }
    static func floor(_ s: StageSpec) -> UIImage { get("f-" + s.id, s.floor) }

    private static func get(_ key: String, _ make: () -> UIImage) -> UIImage {
        if let c = cache.object(forKey: key as NSString) { return c }
        let img = make()
        cache.setObject(img, forKey: key as NSString)
        return img
    }
}

/// A picture that has arrived, and what it is a picture of.
private struct Loaded { var key: String; var image: UIImage }

/// A portrait that appears when it is ready and holds its place until then.
struct Portrait: View {
    let spec: CharacterSpec
    var accessory: String? = nil
    @State private var loaded: Loaded?

    var body: some View {
        let key = Thumbnails.key(spec, accessory: accessory)
        let own = loaded?.key == key ? loaded?.image : nil
        ZStack {
            Color.clear.aspectRatio(1, contentMode: .fit)
            if let img = own ?? Thumbnails.cached(key) {
                Image(uiImage: img).resizable().scaledToFit()
            } else {
                Circle().fill(Color(uiColor: spec.tint).opacity(0.18)).scaleEffect(0.5)
            }
        }
        .task(id: key) {
            let s = spec, a = accessory
            loaded = Loaded(key: key, image: await Thumbnails.load(key) { Thumbnails.character(s, accessory: a) })
        }
    }
}

struct StagePicture: View {
    let spec: StageSpec
    @State private var loaded: Loaded?

    var body: some View {
        let key = Thumbnails.key(spec)
        let own = loaded?.image
        ZStack {
            Color(uiColor: spec.background)
            if let img = own ?? Thumbnails.cached(key) { Image(uiImage: img).resizable().scaledToFill() }
        }
        .task(id: key) {
            let s = spec
            loaded = Loaded(key: key, image: await Thumbnails.load(key) { Thumbnails.stage(s) })
        }
    }
}
