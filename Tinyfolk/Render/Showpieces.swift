import SceneKit
import UIKit

/// What happens when a showpiece friend is tapped. Everyone else giggles.
enum Trick: Equatable {
    case none
    case flame      // hovers and breathes a cloud of embers
    case glow       // a wave of light runs from the bell down the tentacles
    case purr       // purrs when petted, pounces on taps next to it
    case spell      // raises the staff and recolours the stage

    var duration: Float {
        switch self {
        case .none: return 0
        case .flame: return 2.4
        case .glow: return 2.2
        case .purr: return 2.4
        case .spell: return 1.8
        }
    }
}

/// Everything a showpiece needs to move its own parts for one frame.
struct PartMotion {
    var t: Float = 0
    /// Seconds since it was tapped (large when never).
    var sinceTap: Float = 1000
    /// Seconds since anyone touched the screen.
    var idle: Float = 0
    var pose = Pose()

    /// 0→1→0 over a trick, with soft ends.
    func envelope(_ duration: Float) -> Float {
        guard sinceTap >= 0, sinceTap < duration else { return 0 }
        let u = sinceTap / duration
        return smooth(min(1, min(u * 6, (1 - u) * 4)))
    }
}

func smooth(_ x: Float) -> Float { let c = max(0, min(1, x)); return c * c * (3 - 2 * c) }

/// Jointed chain of tapering capsules (tails, tentacles). Each node is the child of the one before, so a small bend
/// at every joint adds up to a flowing curve. The chain grows along its base's +y.
func chain(_ parent: SCNNode, count: Int, segment: Float, from r0: Float, to r1: Float, materials: [SCNMaterial],
           shadow: Bool = true) -> [SCNNode] {
    var out: [SCNNode] = []
    var p = parent
    for i in 0..<count {
        let u = count > 1 ? Float(i) / Float(count - 1) : 0
        let r = r0 + (r1 - r0) * u
        let joint = SCNNode()
        joint.position = v(0, i == 0 ? 0 : segment, 0)
        p.addChildNode(joint)
        let g = capsule(CGFloat(r), CGFloat(segment + r * 2))
        g.radialSegmentCount = 14
        g.capSegmentCount = 8
        part(g, materials[min(i, materials.count - 1)], joint, at: v(0, segment / 2, 0), shadow: shadow)
        out.append(joint)
        p = joint
    }
    return out
}

func starPath(points: Int = 5, outer: CGFloat, inner: CGFloat) -> UIBezierPath {
    let p = UIBezierPath()
    for i in 0..<(points * 2) {
        let r = i % 2 == 0 ? outer : inner
        let a = CGFloat(i) / CGFloat(points * 2) * 2 * .pi + .pi / 2
        let q = CGPoint(x: cos(a) * r, y: sin(a) * r)
        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
    }
    p.close()
    return p
}

extension UIColor {
    func mixed(_ other: UIColor, _ k: CGFloat) -> UIColor {
        var a: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0), b = a
        getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        other.getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return UIColor(red: a.0 + (b.0 - a.0) * k, green: a.1 + (b.1 - a.1) * k, blue: a.2 + (b.2 - a.2) * k, alpha: a.3 + (b.3 - a.3) * k)
    }
}

/// The Pro centrepieces: more parts, their own motion, and a trick each. Original designs.
enum Showpieces {
    static let all: [CharacterSpec] = [ember, opal, miso, orlo]

    // MARK: Ember, a jade dragon hatchling

    static let ember = CharacterSpec(
        id: "ember", name: "Ember", free: false, style: .bounce, voice: 0.95, tint: UIColor(hex: 0x3FB68B), trick: .flame,
        adjust: { p, m in
            let e = m.envelope(Trick.flame.duration)
            guard e > 0 else { return }
            p.float += 0.24 * e
            p.lean += 0.12 * e
            p.headPitch = p.headPitch * (1 - e) - 0.12 * e
            p.armPlus += 0.5 * e
            p.armMinus += 0.5 * e
            p.legPlus += 0.35 * e
            p.legMinus -= 0.25 * e
        },
        animate: { r, m in
            let e = m.envelope(Trick.flame.duration)
            // Slow resting beats, a strong fast beat while flying.
            let rest = 0.16 + 0.12 * sin(m.t * 1.9)
            let beat = 0.25 + 0.75 * sin(m.t * 21)
            let a = rest * (1 - e) + beat * e
            r.extras["wings"]?.enumerated().forEach { i, w in w.eulerAngles = v(0, i == 0 ? -0.35 : 0.35, i == 0 ? a : -a) }
            r.extras["tail"]?.enumerated().forEach { i, n in
                let k = Float(i)
                n.eulerAngles = v(i == 0 ? -1.95 : 0.2, 0, sin(m.t * 1.7 - k * 0.6) * (0.08 + k * 0.03))
            }
            r.extras["jaw"]?.first?.eulerAngles = v(0.5 * e, 0, 0)
        }
    ) { r in
        let jade = Mat.clay(UIColor(hex: 0x5CCB9A), rough: 0.5)
        let deep = Mat.clay(UIColor(hex: 0x2E8F74), rough: 0.5)
        let belly = Mat.clay(UIColor(hex: 0xFFE9B8), rough: 0.6)
        let horn = Mat.clay(UIColor(hex: 0xE9B44C), rough: 0.3)
        let dark = Mat.clay(UIColor(hex: 0x143A33), rough: 0.4)
        // Body with overlapping belly plates.
        part(sphere(0.19), jade, r.body, at: v(0, 0.29, 0), scale: v(1, 1.12, 0.98))
        for i in 0..<5 {
            let y = 0.17 + Float(i) * 0.055
            let w = 0.125 - abs(Float(i) - 1.8) * 0.014
            part(sphere(CGFloat(w), seg: 24), belly, r.body, at: v(0, y, 0.095 + 0.012 * sin(Float(i) / 4 * .pi)), scale: v(1, 0.42, 0.75))
        }
        // Head: skull, snout, jaw, nostrils, brows, cheek frills.
        part(sphere(0.225), jade, r.head, at: v(0, 0.2, -0.01), scale: v(1.04, 0.94, 0.98))
        part(sphere(0.125), jade, r.head, at: v(0, 0.135, 0.17), scale: v(1.12, 0.72, 1.05))
        let jaw = SCNNode()
        jaw.position = v(0, 0.1, 0.1)
        r.head.addChildNode(jaw)
        part(sphere(0.105), jade, jaw, at: v(0, -0.002, 0.07), scale: v(1.08, 0.42, 1.0))
        part(sphere(0.09), belly, jaw, at: v(0, -0.02, 0.07), scale: v(1.05, 0.4, 1.0))
        // A small smile, following the curve of the snout.
        for k in -3...3 {
            let x = Float(k) * 0.017, y = 0.112 + Float(k * k) * 0.0022
            let q = 1 - pow(x / 0.14, 2) - pow((y - 0.135) / 0.09, 2)
            part(sphere(0.0075, seg: 10), dark, r.head, at: v(x, y, 0.17 + 0.131 * sqrt(max(0, q))), scale: v(1.5, 0.8, 0.6), shadow: false)
        }
        r.extras["jaw"] = [jaw]
        for sx: Float in [-1, 1] {
            part(sphere(0.02, seg: 12), jade, r.head, at: v(sx * 0.045, 0.185, 0.28))
            part(sphere(0.009, seg: 8), dark, r.head, at: v(sx * 0.047, 0.19, 0.297), shadow: false)
            // Two-step curved horns.
            let h = SCNNode()
            h.position = v(sx * 0.1, 0.36, -0.06)
            h.eulerAngles = v(-0.55, 0, -sx * 0.32)
            r.head.addChildNode(h)
            part(cone(0.02, 0.034, 0.09), horn, h, at: v(0, 0.035, 0))
            let h2 = SCNNode()
            h2.position = v(0, 0.078, 0)
            h2.eulerAngles = v(0.5, 0, 0)
            h.addChildNode(h2)
            part(cone(0.001, 0.021, 0.085), horn, h2, at: v(0, 0.038, 0))
            // Cheek frill: three soft spines.
            for k in 0..<3 {
                part(cone(0.002, 0.03, 0.12), k == 1 ? deep : jade, r.head, at: v(sx * 0.225, 0.13 + Float(k) * 0.055, -0.06),
                     scale: v(1, 1, 0.5), rot: v(-0.3, 0, -sx * (1.95 - Float(k) * 0.4)))
            }
        }
        // Spikes down the crown and back.
        for k in 0..<3 {
            let a = Float(k) * 0.45 + 0.05
            part(cone(0.002, 0.036, 0.085), horn, r.head, at: v(0, 0.2 + cos(a) * 0.225, -0.01 - sin(a) * 0.235),
                 scale: v(0.55, 1, 1), rot: v(-a, 0, 0))
        }
        for k in 0..<3 {
            part(cone(0.002, 0.032, 0.075), horn, r.body, at: v(0, 0.42 - Float(k) * 0.085, -0.165 - Float(k % 2) * 0.018),
                 scale: v(0.55, 1, 1), rot: v(-1.2 - Float(k) * 0.18, 0, 0))
        }
        showEyes(r, y: 0.235, z: 0.165, spread: 0.105, size: 0.056, iris: UIColor(hex: 0xFFC24D), slit: true)
        // Wings: a scalloped membrane with finger bones.
        let skin = Mat.clay(UIColor(hex: 0xF2A65A), rough: 0.7)
        skin.isDoubleSided = true
        skin.emission.contents = UIColor(hex: 0x4A2208)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: 0.03))
        path.addQuadCurve(to: CGPoint(x: 0.19, y: 0.23), controlPoint: CGPoint(x: 0.07, y: 0.18))
        path.addQuadCurve(to: CGPoint(x: 0.45, y: 0.17), controlPoint: CGPoint(x: 0.34, y: 0.27))
        path.addQuadCurve(to: CGPoint(x: 0.35, y: -0.02), controlPoint: CGPoint(x: 0.36, y: 0.09))
        path.addQuadCurve(to: CGPoint(x: 0.22, y: -0.09), controlPoint: CGPoint(x: 0.26, y: 0.02))
        path.addQuadCurve(to: CGPoint(x: 0.0, y: -0.07), controlPoint: CGPoint(x: 0.12, y: 0.01))
        path.close()
        path.flatness = 0.002
        var wings: [SCNNode] = []
        for side in 0..<2 {
            let pivot = SCNNode()
            pivot.position = v(side == 0 ? 0.08 : -0.08, 0.36, -0.13)
            r.body.addChildNode(pivot)
            let holder = SCNNode()
            holder.eulerAngles = v(0, side == 0 ? 0 : .pi, 0)
            pivot.addChildNode(holder)
            part(SCNShape(path: path, extrusionDepth: 0.006), skin, holder)
            func bone(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ rad: CGFloat) {
                let d = b - a
                let len = simd_length(d)
                part(capsule(rad, CGFloat(len) + rad), deep, holder, at: v((a.x + b.x) / 2, (a.y + b.y) / 2, 0), rot: v(0, 0, atan2(-d.x, d.y)))
            }
            bone(SIMD2(0, 0.02), SIMD2(0.19, 0.225), 0.014)
            bone(SIMD2(0.19, 0.225), SIMD2(0.445, 0.17), 0.01)
            bone(SIMD2(0.19, 0.225), SIMD2(0.35, -0.01), 0.008)
            bone(SIMD2(0.19, 0.225), SIMD2(0.22, -0.08), 0.008)
            part(cone(0.001, 0.014, 0.05), horn, holder, at: v(0.19, 0.255, 0))
            wings.append(pivot)
        }
        r.extras["wings"] = wings
        // Tail with spikes and a leaf tip.
        let base = SCNNode()
        base.position = v(0, 0.2, -0.13)
        r.body.addChildNode(base)
        let tail = chain(base, count: 6, segment: 0.07, from: 0.075, to: 0.022, materials: [jade])
        for (i, n) in tail.enumerated() where i > 0 && i < 5 {
            part(cone(0.002, 0.022, 0.05), horn, n, at: v(0, 0.035, 0.05 - Float(i) * 0.006), scale: v(0.5, 1, 1), rot: v(.pi / 2, 0, 0))
        }
        part(sphere(0.05, seg: 20), deep, tail[5], at: v(0, 0.1, 0), scale: v(1.05, 1.25, 0.35))
        r.extras["tail"] = tail
        // Arms and feet with little claws.
        for arm in [r.armPlus, r.armMinus] {
            part(capsule(0.038, 0.19), jade, arm, at: v(0, -0.08, 0.01))
            part(sphere(0.046), jade, arm, at: v(0, -0.175, 0.015))
            for k in -1...1 { part(cone(0.001, 0.011, 0.034), horn, arm, at: v(Float(k) * 0.022, -0.215, 0.03), rot: v(.pi - 0.4, 0, 0)) }
        }
        for leg in [r.legPlus, r.legMinus] {
            part(sphere(0.08), jade, leg, at: v(0, -0.05, 0), scale: v(0.95, 1.2, 1.1))
            part(sphere(0.07), jade, leg, at: v(0, -0.145, 0.035), scale: v(1, 0.5, 1.45))
            for k in -1...1 { part(cone(0.001, 0.013, 0.04), horn, leg, at: v(Float(k) * 0.034, -0.15, 0.14), rot: v(1.5, 0, 0)) }
        }
        let mouth = SCNNode()
        mouth.position = v(0, 0.11, 0.3)
        r.head.addChildNode(mouth)
        r.extras["emit"] = [mouth]
    }

    // MARK: Opal, a glowing jellyfish

    static let opal = CharacterSpec(
        id: "opal", name: "Opal", free: false, style: .float, voice: 1.25, tint: UIColor(hex: 0xB79CFF), floats: true, trick: .glow,
        adjust: { p, m in
            // A jellyfish drifts: a slow roll, and it surges upward on every contraction.
            p.roll += sin(m.t * 0.7) * 0.06
            p.hop = p.hop * 0.4 + 0.035 * pulse(m.t)
            p.squash = 0
            p.float += 0.1 * m.envelope(Trick.glow.duration)
        },
        animate: { r, m in
            let c = pulse(m.t)
            r.extras["bell"]?.first?.scale = v(1 - 0.13 * c, 1 + 0.12 * c, 1 - 0.13 * c)
            r.extras["tentacle"]?.enumerated().forEach { i, n in
                let seg = Float(i % 6), k = Float(i / 6)
                let wave = sin(m.t * 1.5 + k * 1.3 - seg * 0.6)
                let wave2 = cos(m.t * 1.1 + k * 2.1 - seg * 0.5)
                let down: Float = i % 6 == 0 ? .pi : 0
                n.eulerAngles = v(down + wave * 0.14, 0, wave2 * 0.14 + c * 0.05)
            }
            r.extras["ribbon"]?.enumerated().forEach { i, n in
                let seg = Float(i % 5), k = Float(i / 5)
                let down: Float = i % 5 == 0 ? .pi : 0
                let a = sin(m.t * 1.2 + k * 1.6 - seg * 0.8) * 0.2
                let b = cos(m.t * 0.9 + k - seg * 0.7) * 0.16
                n.eulerAngles = v(down + a, 0, b)
            }
            // The light wave: down through the bell, then each tentacle ring in turn.
            for (i, mat) in r.glows.enumerated() {
                let x = m.sinceTap * 3.6 - Float(i) * 0.75
                let flash = m.sinceTap < 3 ? exp(-x * x * 1.6) : 0
                mat.emission.intensity = CGFloat(0.55 + 0.25 * sin(m.t * 1.6 - Float(i) * 0.7) + 2.6 * flash)
            }
        }
    ) { r in
        func jelly(_ c: UInt32, _ e: UInt32) -> SCNMaterial {
            let m = Mat.clay(UIColor(hex: c), rough: 0.25)
            m.emission.contents = UIColor(hex: e)
            return m
        }
        let levels = [jelly(0xD9C6FF, 0x7A5CFF), jelly(0xCDBBFF, 0x6E6BFF), jelly(0xBFC4FF, 0x5A86FF), jelly(0xB0D4FF, 0x46A3FF),
                      jelly(0xA6E6FF, 0x36C2FF), jelly(0xA8F4F4, 0x2FE0E0), jelly(0xB8FFF0, 0x35F2D0)]
        r.glows = levels
        let bell = SCNNode()
        bell.position = v(0, 0.1, 0)
        r.head.addChildNode(bell)
        r.extras["bell"] = [bell]
        // Glowing heart, then the translucent dome over it.
        part(sphere(0.14), levels[0], bell, at: v(0, 0.1, -0.02), scale: v(1, 0.9, 1), shadow: false)
        let skin = SCNMaterial()
        skin.lightingModel = .physicallyBased
        skin.diffuse.contents = UIColor(hex: 0xC9B4FF, alpha: 0.42)
        skin.emission.contents = UIColor(hex: 0x2B1A66)
        skin.roughness.contents = 0.12
        skin.blendMode = .alpha
        skin.writesToDepthBuffer = false
        let dome = part(sphere(0.27, seg: 48), skin, bell, at: v(0, 0.09, 0), scale: v(1, 0.86, 1))
        dome.renderingOrder = 10
        // Freckles on the dome.
        for k in 0..<14 {
            let a = Float(k) * 2.4, e = 0.55 + Float(k % 5) * 0.16
            let d = SIMD3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
            if d.z > 0.62 && d.y < 0.75 { continue }
            let q = SIMD3(d.x * 0.268, 0.09 + d.y * 0.23, d.z * 0.268)
            part(sphere(CGFloat(0.009 + Double(k % 3) * 0.004), seg: 8), Mat.glow(UIColor(hex: 0xF3E9FF), intensity: 1.3), bell, at: v(q.x, q.y, q.z), shadow: false)
        }
        // Frilled rim.
        for k in 0..<22 {
            let a = Float(k) / 22 * 2 * .pi
            part(sphere(0.036, seg: 14), levels[1], bell, at: v(cos(a) * 0.25, -0.005 + (k % 2 == 0 ? 0.008 : -0.006), sin(a) * 0.25), scale: v(1, 0.8, 1))
        }
        showEyes(r, on: bell, y: 0.08, z: 0.245, spread: 0.085, size: 0.044, iris: nil, slit: false)
        Face.cheeks(on: bell, y: 0.03, z: 0.25, spread: 0.14, color: UIColor(hex: 0xFF9BD2))
        r.headHeight = 0.68
        // Ten fine tentacles from the rim, four ruffled ribbons from the middle.
        var tentacles: [SCNNode] = []
        for k in 0..<10 {
            let a = Float(k) / 10 * 2 * .pi + 0.2
            let b = SCNNode()
            b.position = v(cos(a) * 0.2, -0.01, sin(a) * 0.2)
            bell.addChildNode(b)
            tentacles += chain(b, count: 6, segment: 0.066, from: 0.0125, to: 0.005, materials: Array(levels[1...6]), shadow: k % 2 == 0)
        }
        r.extras["tentacle"] = tentacles
        var ribbons: [SCNNode] = []
        for k in 0..<4 {
            let a = Float(k) / 4 * 2 * .pi
            let b = SCNNode()
            b.position = v(cos(a) * 0.06, 0, sin(a) * 0.06)
            bell.addChildNode(b)
            let c = chain(b, count: 5, segment: 0.062, from: 0.026, to: 0.012, materials: Array(levels[0...4]))
            for (i, n) in c.enumerated() {
                part(sphere(CGFloat(0.034 - Double(i) * 0.004), seg: 12), levels[min(i + 1, 6)], n, at: v(i % 2 == 0 ? 0.014 : -0.014, 0.03, 0), scale: v(1, 0.7, 0.6))
            }
            ribbons += c
        }
        r.extras["ribbon"] = ribbons
        r.extras["emit"] = [bell]
    }

    /// Jellyfish contraction: a quick squeeze, then a slow release, every 2.4 s.
    private static func pulse(_ t: Float) -> Float {
        let u = (t / 2.4).truncatingRemainder(dividingBy: 1)
        return u < 0.22 ? smooth(u / 0.22) : 1 - smooth((u - 0.22) / 0.6)
    }

    // MARK: Miso, a cat

    /// When Miso washes a paw (0…1): a couple of seconds, every so often, only when left alone.
    static func grooming(_ m: PartMotion) -> Float {
        guard m.idle > 6, dozing(m) == 0 else { return 0 }
        let u = m.t.truncatingRemainder(dividingBy: 13)
        return u < 3 ? smooth(min(1, min(u * 3, (3 - u) * 3))) : 0
    }

    /// Left alone for a while, Miso takes a short nap, wakes up and watches again. Any touch or newcomer wakes it.
    static func dozing(_ m: PartMotion) -> Float {
        let u = m.idle.truncatingRemainder(dividingBy: 75)
        return smooth(min((u - 40) / 2.5, (60 - u) / 1.2))
    }

    static let miso = CharacterSpec(
        id: "miso", name: "Miso", free: false, style: .sway, voice: 1.4, tint: UIColor(hex: 0xF3C9A0), trick: .purr,
        adjust: { p, m in
            let pet = m.envelope(Trick.purr.duration)
            if pet > 0 {
                p.eyesOpen = min(p.eyesOpen, 1 - 0.88 * pet)
                p.headRoll += (0.22 + 0.05 * sin(m.t * 3)) * pet
                p.headPitch = p.headPitch * (1 - pet) - 0.12 * pet
                p.squash += 0.012 * sin(m.t * 60) * pet
            }
            let g = grooming(m)
            if g > 0 {
                let lick = sin(m.t * 9)
                p.armPlus = p.armPlus * (1 - g) + 0.55 * g
                p.swingPlus = p.swingPlus * (1 - g) + (-2.25 + 0.12 * lick) * g
                p.headPitch = p.headPitch * (1 - g) + (0.22 + 0.09 * lick) * g
                p.headYaw = p.headYaw * (1 - g) + 0.32 * g
                p.headRoll = p.headRoll * (1 - g) + 0.12 * g
                p.eyesOpen = min(p.eyesOpen, 1 - 0.75 * g)
            }
            let z = dozing(m)
            if z > 0 {
                let breath = sin(m.t * 1.5)
                var s = Pose()
                s.squash = 0.07 + 0.025 * breath
                s.headPitch = 0.42 + 0.03 * breath
                s.headRoll = 0.16
                s.armPlus = 0.05
                s.armMinus = 0.05
                s.eyesOpen = 0
                p.squash += (s.squash - p.squash) * z
                p.headPitch += (s.headPitch - p.headPitch) * z
                p.headYaw *= 1 - z
                p.headRoll += (s.headRoll - p.headRoll) * z
                p.armPlus += (s.armPlus - p.armPlus) * z
                p.armMinus += (s.armMinus - p.armMinus) * z
                p.eyesOpen *= 1 - z
                p.hop *= 1 - z; p.roll *= 1 - z; p.twist *= 1 - z; p.bob *= 1 - z; p.legPlus *= 1 - z; p.legMinus *= 1 - z
            }
        },
        animate: { r, m in
            let z = dozing(m)
            r.extras["tail"]?.enumerated().forEach { i, n in
                let k = Float(i)
                let sway = sin(m.t * 1.9 - k * 0.5) * (0.05 + k * 0.022) * (1 - z * 0.8)
                // Rises in an S, hooked at the tip.
                let curl: Float = i == 0 ? -1.75 : (i < 4 ? 0.36 : -0.14 - 0.04 * k)
                n.eulerAngles = v(curl, 0, sway)
            }
            // Ears flick now and then, one at a time.
            r.extras["ears"]?.enumerated().forEach { i, n in
                let u = (m.t + Float(i) * 2.7).truncatingRemainder(dividingBy: 5.3)
                let flick = u < 0.3 ? sin(u / 0.3 * .pi * 2) * 0.28 : 0
                let side: Float = i == 0 ? 1 : -1
                n.eulerAngles = v(-0.08 - 0.12 * z, side * flick, -side * (0.24 + 0.1 * z))
            }
        }
    ) { r in
        let cream = Mat.clay(UIColor(hex: 0xF7E7D0), rough: 0.9)
        let ginger = Mat.clay(UIColor(hex: 0xE59A56), rough: 0.88)
        let pink = Mat.clay(UIColor(hex: 0xF29A9A), rough: 0.7)
        let dark = Mat.clay(UIColor(hex: 0x54433F), rough: 0.88)
        // Calico: a cream coat with ginger and dark patches laid just proud of it.
        part(sphere(0.175), cream, r.body, at: v(0, 0.29, 0), scale: v(1, 1.18, 0.95))
        part(sphere(0.11), ginger, r.body, at: v(0.083, 0.345, -0.012), scale: v(0.95, 1.05, 1.15))
        part(sphere(0.11), dark, r.body, at: v(-0.08, 0.255, -0.05), scale: v(1, 1.05, 1.1))
        part(sphere(0.07), ginger, r.body, at: v(-0.02, 0.4, -0.09), scale: v(1, 0.9, 0.9))
        // Head, cheeks, muzzle.
        part(sphere(0.235), cream, r.head, at: v(0, 0.2, 0), scale: v(1.1, 0.93, 0.94))
        part(sphere(0.165), ginger, r.head, at: v(0.106, 0.262, 0.018), scale: v(0.95, 0.95, 1.06))
        part(sphere(0.15), dark, r.head, at: v(-0.12, 0.285, -0.03), scale: v(0.94, 0.9, 1.05))
        for sx: Float in [-1, 1] {
            part(sphere(0.1), cream, r.head, at: v(sx * 0.115, 0.13, 0.115), scale: v(1.05, 0.78, 0.85))
            part(sphere(0.052, seg: 24), cream, r.head, at: v(sx * 0.036, 0.125, 0.2), scale: v(1, 0.8, 0.82))
            for k in 0..<3 {
                part(cyl(0.0022, 0.16), Mat.clay(.white, rough: 0.6), r.head, at: v(sx * 0.15, 0.135 - Float(k) * 0.017, 0.2),
                     rot: v(0, sx * 0.3, .pi / 2 + sx * (0.16 - Float(k) * 0.15)), shadow: false)
            }
        }
        part(sphere(0.03, seg: 16), cream, r.head, at: v(0, 0.092, 0.195), scale: v(1.1, 0.7, 0.9))
        part(sphere(0.02, seg: 16), pink, r.head, at: v(0, 0.158, 0.235), scale: v(1.25, 0.8, 0.7))
        var ears: [SCNNode] = []
        for sx: Float in [1, -1] {
            let ear = SCNNode()
            ear.position = v(sx * 0.145, 0.34, -0.01)
            r.head.addChildNode(ear)
            part(cone(0.012, 0.085, 0.16), sx > 0 ? ginger : dark, ear, at: v(0, 0.06, 0), scale: v(1, 1, 0.55))
            part(cone(0.006, 0.055, 0.115), pink, ear, at: v(0, 0.05, 0.028), scale: v(1, 1, 0.4))
            ears.append(ear)
        }
        r.extras["ears"] = ears
        showEyes(r, y: 0.222, z: 0.187, spread: 0.1, size: 0.056, iris: UIColor(hex: 0x7CC47F), slit: true)
        // Collar with a bell.
        part(torus(0.122, 0.017), Mat.clay(UIColor(hex: 0x2F7F86), rough: 0.5), r.body, at: v(0, 0.455, 0.012), rot: v(0.12, 0, 0))
        let gold = Mat.clay(UIColor(hex: 0xF2C14E), rough: 0.25, metal: 0.5)
        part(sphere(0.03, seg: 20), gold, r.body, at: v(0, 0.415, 0.148))
        part(box(0.032, 0.005, 0.012, 0.002), dark, r.body, at: v(0, 0.408, 0.173), shadow: false)
        // Tail, dark at the tip.
        let base = SCNNode()
        base.position = v(0, 0.17, -0.12)
        r.body.addChildNode(base)
        r.extras["tail"] = chain(base, count: 8, segment: 0.058, from: 0.034, to: 0.028,
                                 materials: [cream, ginger, ginger, cream, ginger, ginger, dark, dark])
        for (i, arm) in [r.armPlus, r.armMinus].enumerated() {
            part(capsule(0.038, 0.2), i == 0 ? cream : ginger, arm, at: v(0, -0.085, 0))
            part(sphere(0.047), cream, arm, at: v(0, -0.185, 0.005))
            part(sphere(0.018, seg: 12), pink, arm, at: v(0, -0.2, 0.038), scale: v(1.1, 0.9, 0.5), shadow: false)
        }
        for (i, leg) in [r.legPlus, r.legMinus].enumerated() {
            part(capsule(0.05, 0.2), i == 0 ? ginger : cream, leg, at: v(0, -0.06, 0))
            part(sphere(0.06), cream, leg, at: v(0, -0.145, 0.035), scale: v(1, 0.55, 1.5))
        }
        let nose = SCNNode()
        nose.position = v(0.1, 0.34, 0.2)
        r.head.addChildNode(nose)
        r.extras["emit"] = [nose]
    }

    // MARK: Orlo, a hedge wizard

    static let orlo = CharacterSpec(
        id: "orlo", name: "Orlo", free: false, style: .sway, voice: 0.75, tint: UIColor(hex: 0xC98BDB), trick: .spell,
        adjust: { p, m in
            let e = m.envelope(Trick.spell.duration)
            guard e > 0 else { return }
            p.armPlus = p.armPlus * (1 - e) + 1.75 * e
            p.swingPlus = p.swingPlus * (1 - e) - 0.5 * e
            p.armMinus += 0.8 * e
            p.headPitch -= 0.16 * e
            p.lean -= 0.06 * e
            p.hop += 0.03 * e
        },
        animate: { r, m in
            // The staff stays upright whatever the arm does.
            r.extras["staff"]?.first?.eulerAngles = v(-m.pose.swingPlus * 0.9, 0, -m.pose.armPlus * 0.93)
            r.extras["hat"]?.enumerated().forEach { i, n in
                let k = Float(i)
                let bend: Float = i == 0 ? 0.05 : 0.2 + k * 0.1
                let sway = sin(m.t * 1.4 - k * 0.7) * 0.05 * k
                n.eulerAngles = v(-0.1 - k * 0.07, 0, bend + sway - m.pose.headRoll * 0.25 * k)
            }
            r.extras["beard"]?.enumerated().forEach { i, n in
                let k = Float(i)
                let lift: Float = i == 0 ? 0.08 : 0
                n.eulerAngles = v(sin(m.t * 1.3 - k * 0.6) * 0.05 - lift, 0, sin(m.t * 0.9 - k * 0.5) * 0.05)
            }
            let e = m.envelope(Trick.spell.duration)
            for g in r.glows { g.emission.intensity = CGFloat(1.5 + 0.4 * sin(m.t * 2.6) + 2.5 * e) }
            r.extras["orb"]?.first?.scale = v(1 + 0.35 * e, 1 + 0.35 * e, 1 + 0.35 * e)
        }
    ) { r in
        let robe = Mat.clay(UIColor(hex: 0x6B3F7F), rough: 0.85)
        let robeDark = Mat.clay(UIColor(hex: 0x4B2A5C), rough: 0.9)
        let trim = Mat.clay(UIColor(hex: 0xD9A441), rough: 0.45)
        let skin = Mat.clay(UIColor(hex: 0xF1C7A1), rough: 0.65)
        let white = Mat.clay(UIColor(hex: 0xF4F1EA), rough: 0.95)
        let wood = Mat.clay(UIColor(hex: 0x7A5233), rough: 0.8)
        let orb = Mat.glow(UIColor(hex: 0x9DF3C4), intensity: 1.6)
        r.glows = [orb]
        // Robe in two flares with a hem, belt and pouch.
        part(cone(0.12, 0.235, 0.36), robe, r.body, at: v(0, 0.23, 0))
        part(sphere(0.15), robe, r.body, at: v(0, 0.39, 0), scale: v(1, 0.75, 0.88))
        part(torus(0.232, 0.014), trim, r.body, at: v(0, 0.06, 0))
        part(torus(0.17, 0.016), Mat.clay(UIColor(hex: 0x5A3A22), rough: 0.7), r.body, at: v(0, 0.265, 0))
        part(box(0.045, 0.04, 0.015, 0.008), trim, r.body, at: v(0, 0.265, 0.178))
        part(sphere(0.045), wood, r.body, at: v(-0.13, 0.215, 0.12), scale: v(1, 1.1, 0.7))
        // Embroidered stars around the hem.
        for k in 0..<7 {
            let a = Float(k) / 7 * 2 * .pi + 0.45
            let y: Float = k % 2 == 0 ? 0.125 : 0.19
            let rad = 0.235 - (y - 0.05) * 0.32 + 0.004
            let s = SCNShape(path: starPath(outer: 0.022, inner: 0.01), extrusionDepth: 0.003)
            part(s, trim, r.body, at: v(sin(a) * rad, y, cos(a) * rad), rot: v(-0.3, a, 0), shadow: false)
        }
        // Collar and cloak.
        part(torus(0.115, 0.026), robeDark, r.body, at: v(0, 0.475, 0))
        part(sphere(0.2), robeDark, r.body, at: v(0, 0.27, -0.075), scale: v(1.02, 1.25, 0.62))
        // Head: ears, round nose, bushy brows, moustache.
        part(sphere(0.195), skin, r.head, at: v(0, 0.19, 0), scale: v(1.02, 0.96, 0.96))
        part(sphere(0.042, seg: 24), Mat.clay(UIColor(hex: 0xEBA98C), rough: 0.55), r.head, at: v(0, 0.165, 0.2))
        for sx: Float in [-1, 1] {
            part(sphere(0.045, seg: 20), skin, r.head, at: v(sx * 0.198, 0.18, 0), scale: v(0.5, 1, 0.8))
            part(capsule(0.017, 0.085), white, r.head, at: v(sx * 0.08, 0.28, 0.163), rot: v(0, 0, .pi / 2 - sx * 0.2))
            let m1 = part(sphere(0.045, seg: 20), white, r.head, at: v(sx * 0.048, 0.118, 0.192), scale: v(1.45, 0.6, 0.6), rot: v(0, 0, -sx * 0.32))
            m1.name = "moustache"
            part(sphere(0.026, seg: 16), white, r.head, at: v(sx * 0.115, 0.098, 0.172), scale: v(1.4, 0.55, 0.6), rot: v(0, 0, sx * 0.35))
            // Side whiskers.
            part(sphere(0.06, seg: 20), white, r.head, at: v(sx * 0.15, 0.09, 0.075), scale: v(0.75, 1.15, 0.8))
        }
        showEyes(r, y: 0.215, z: 0.168, spread: 0.078, size: 0.036, iris: nil, slit: false)
        Face.cheeks(on: r.head, y: 0.15, z: 0.165, spread: 0.115)
        // Beard: three soft lobes on a short chain.
        var beard: [SCNNode] = []
        var parent = r.head
        for k in 0..<3 {
            let n = SCNNode()
            n.position = k == 0 ? v(0, 0.075, 0.13) : v(0, -0.085, 0.008)
            parent.addChildNode(n)
            let w = CGFloat(0.105 - Double(k) * 0.03)
            part(sphere(w, seg: 28), white, n, at: v(0, -0.02, 0), scale: v(1, 0.95, 0.55))
            beard.append(n)
            parent = n
        }
        r.extras["beard"] = beard
        // Floppy patched hat with a tiny glowing mushroom on the brim.
        let hat = SCNNode()
        hat.position = v(0, 0.31, -0.012)
        r.head.addChildNode(hat)
        r.extras["ownHat"] = [hat]
        part(cyl(0.285, 0.014), robe, hat, scale: v(1, 1, 0.94), rot: v(-0.08, 0, 0.03))
        part(torus(0.284, 0.01), trim, hat, scale: v(1, 1, 0.94), rot: v(-0.08, 0, 0.03))
        var bends: [SCNNode] = []
        var hp = hat
        let sizes: [(CGFloat, CGFloat, CGFloat)] = [(0.135, 0.182, 0.115), (0.082, 0.134, 0.1), (0.04, 0.083, 0.09), (0.006, 0.042, 0.085)]
        for (i, s) in sizes.enumerated() {
            let n = SCNNode()
            n.position = v(0, i == 0 ? 0.005 : Float(sizes[i - 1].2) - 0.008, 0)
            hp.addChildNode(n)
            part(cone(s.0, s.1, s.2), robe, n, at: v(0, Float(s.2) / 2, 0))
            part(sphere(s.0 * 1.01, seg: 24), robe, n, at: v(0, Float(s.2) - 0.004, 0))
            bends.append(n)
            hp = n
        }
        part(torus(0.178, 0.015), trim, bends[0], at: v(0, 0.014, 0))
        part(box(0.055, 0.055, 0.006, 0.003), Mat.clay(UIColor(hex: 0x3E8E7E), rough: 0.9), bends[1], at: v(-0.045, 0.045, 0.1), rot: v(-0.45, -0.4, 0.2))
        part(sphere(0.018, seg: 12), trim, bends[3], at: v(0, 0.088, 0))
        r.extras["hat"] = bends
        let shroom = SCNNode()
        shroom.position = v(0.17, 0.012, 0.135)
        shroom.eulerAngles = v(0.15, 0, -0.15)
        hat.addChildNode(shroom)
        part(cyl(0.012, 0.05), white, shroom, at: v(0, 0.022, 0))
        part(sphere(0.034, seg: 20), orb, shroom, at: v(0, 0.048, 0), scale: v(1, 0.65, 1), shadow: false)
        // Wide sleeves and hands; the staff hangs in its own joint at the hand.
        for (i, arm) in [r.armPlus, r.armMinus].enumerated() {
            part(cone(0.042, 0.075, 0.17), robe, arm, at: v(0, -0.085, 0))
            part(torus(0.073, 0.009), trim, arm, at: v(0, -0.165, 0))
            part(sphere(0.04, seg: 24), skin, arm, at: v(0, -0.19, 0))
            guard i == 0 else { continue }
            let staff = SCNNode()
            staff.position = v(0.012, -0.19, 0.012)
            arm.addChildNode(staff)
            part(cyl(0.012, 0.6), wood, staff, at: v(0, 0.08, 0.015))
            part(sphere(0.02, seg: 12), wood, staff, at: v(0, 0.375, 0.015))
            for k in 0..<3 {
                let a = Float(k) / 3 * 2 * .pi
                part(capsule(0.007, 0.085), wood, staff, at: v(cos(a) * 0.034, 0.415, 0.015 + sin(a) * 0.034), rot: v(sin(a) * 0.35, 0, -cos(a) * 0.35), shadow: false)
            }
            let ball = part(sphere(0.042, seg: 28), orb, staff, at: v(0, 0.44, 0.015), shadow: false)
            r.extras["staff"] = [staff]
            r.extras["orb"] = [ball]
            r.extras["emit"] = [ball]
        }
        for leg in [r.legPlus, r.legMinus] {
            part(sphere(0.062), Mat.clay(UIColor(hex: 0x5A3A22), rough: 0.7), leg, at: v(0, -0.14, 0.06), scale: v(1, 0.55, 1.6))
        }
    }

    // MARK: Eyes with an iris

    /// Large glossy eyes with an optional coloured iris and a slit pupil, two catch-lights, blinkable.
    private static func showEyes(_ r: Rig, on parent: SCNNode? = nil, y: Float, z: Float, spread: Float, size: CGFloat, iris: UIColor?, slit: Bool) {
        let host = parent ?? r.head
        let s = Float(size)
        for sx: Float in [-1, 1] {
            let pivot = SCNNode()
            pivot.position = v(sx * spread, y, z)
            pivot.eulerAngles = v(0, sx * 0.3, 0)
            host.addChildNode(pivot)
            let black = Mat.clay(UIColor(hex: 0x17141C), rough: 0.12)
            if let iris {
                part(sphere(size), black, pivot, scale: v(1, 1.1, 0.5), shadow: false)
                let im = Mat.clay(iris, rough: 0.12)
                im.emission.contents = iris.mixed(.black, 0.72)
                part(sphere(size * 0.86), im, pivot, at: v(0, 0, s * 0.13), scale: v(1, 1.1, 0.5), shadow: false)
                part(sphere(size * 0.62, seg: 24), black, pivot, at: v(0, 0, s * 0.31), scale: v(slit ? 0.62 : 0.9, 1.15, 0.5), shadow: false)
            } else {
                part(sphere(size), black, pivot, scale: v(0.95, 1.15, 0.55), shadow: false)
            }
            part(sphere(size * 0.27, seg: 14), Mat.glow(.white, intensity: 1.1), pivot, at: v(s * 0.3, s * 0.42, s * 0.52), shadow: false)
            part(sphere(size * 0.12, seg: 10), Mat.glow(.white, intensity: 0.9), pivot, at: v(-s * 0.26, -s * 0.34, s * 0.52), shadow: false)
            r.eyes.append(pivot)
        }
        r.headHeight = 0.5 + y
    }
}
