import SceneKit
import simd
import UIKit

/// Hats and things for every friend. Built from simple shapes and placed on the head with a per-character anchor, so
/// one accessory fits the whole cast.
struct Accessory: Identifiable {
    let id: String
    let name: String
    let free: Bool
    let build: (_ anchor: SCNNode, _ headRadius: Float) -> Void
}

enum Wardrobe {
    static let all: [Accessory] = [party, crown, flowers, headphones, beret, halo]
    static func item(_ id: String?) -> Accessory? { all.first { $0.id == id } }

    /// Top of the head (head-node units) and its half width, per character.
    static func anchor(for character: String) -> (y: Float, r: Float) {
        switch character {
        case "pim": return (0.39, 0.23)
        case "juni": return (0.43, 0.26)
        case "mossy": return (0.5, 0.26)
        case "odette": return (0.5, 0.23)
        case "cosmo": return (0.5, 0.3)
        case "tuck": return (0.43, 0.25)
        case "kumo": return (0.45, 0.25)
        case "lumen": return (0.59, 0.27)
        case "ember": return (0.41, 0.22)
        case "opal": return (0.41, 0.25)
        case "miso": return (0.42, 0.24)
        case "orlo": return (0.37, 0.2)
        default: return (0.44, 0.25)
        }
    }

    static func attach(_ a: Accessory?, to rig: Rig, character: String) -> SCNNode? {
        // Someone who already wears a hat takes it off for another one.
        rig.extras["ownHat"]?.forEach { $0.isHidden = a != nil }
        guard let a else { return nil }
        let (y, r) = anchor(for: character)
        let node = SCNNode()
        node.name = "accessory"
        node.position = v(0, y, 0)
        a.build(node, r)
        rig.head.addChildNode(node)
        return node
    }

    static let party = Accessory(id: "party", name: String(localized: "Party Hat"), free: true) { n, _ in
        let hat = SCNNode()
        hat.eulerAngles = v(0, 0, -0.18)
        hat.position = v(0.03, 0.1, 0)
        n.addChildNode(hat)
        let colors: [UInt32] = [0xFF5D8F, 0xFFD23F, 0x3EC1D3]
        for (i, c) in colors.enumerated() {
            let h: CGFloat = 0.075, r0 = CGFloat(0.105 - Double(i) * 0.035), r1 = CGFloat(max(0.004, 0.105 - Double(i + 1) * 0.035))
            part(cone(r1, r0, h), Mat.clay(UIColor(hex: c), rough: 0.5), hat, at: v(0, Float(i) * 0.075 - 0.075, 0))
        }
        part(sphere(0.03, seg: 12), Mat.clay(.white, rough: 0.9), hat, at: v(0, 0.13, 0))
    }

    static let crown = Accessory(id: "crown", name: String(localized: "Crown"), free: false) { n, r in
        let gold = Mat.clay(UIColor(hex: 0xFFCB3D), rough: 0.35, metal: 0.45)
        gold.emission.contents = UIColor(hex: 0x6B4A00)
        let rr = CGFloat(r * 0.62)
        part(cyl(rr, 0.05), gold, n, at: v(0, 0.01, 0)).geometry?.materials = [gold]
        for k in 0..<6 {
            let a = Float(k) / 6 * 2 * .pi
            part(cone(0, 0.035, 0.07), gold, n, at: v(cos(a) * Float(rr), 0.06, sin(a) * Float(rr)))
            part(sphere(0.014, seg: 10), Mat.glow(k % 2 == 0 ? UIColor(hex: 0xE63946) : UIColor(hex: 0x3A86FF), intensity: 1.2),
                 n, at: v(cos(a) * Float(rr) * 1.02, 0.015, sin(a) * Float(rr) * 1.02), shadow: false)
        }
    }

    static let flowers = Accessory(id: "flowers", name: String(localized: "Flower Crown"), free: false) { n, r in
        let rr = CGFloat(r * 0.75)
        part(torus(rr, 0.014), Mat.clay(UIColor(hex: 0x4F8E52), rough: 0.8), n, at: v(0, -0.02, 0))
        let petals: [UInt32] = [0xFF8FA3, 0xFFC857, 0xFFFFFF, 0xC3A6FF, 0xFFADAD, 0xA0E8AF, 0xFF8FA3, 0xFFC857]
        for (k, c) in petals.enumerated() {
            let a = Float(k) / Float(petals.count) * 2 * .pi
            let f = SCNNode()
            f.position = v(cos(a) * Float(rr), -0.01, sin(a) * Float(rr))
            n.addChildNode(f)
            for p in 0..<5 {
                let b = Float(p) / 5 * 2 * .pi
                part(sphere(0.018, seg: 8), Mat.clay(UIColor(hex: c), rough: 0.9), f, at: v(cos(b) * 0.02, 0.008, sin(b) * 0.02), scale: v(1, 0.5, 1))
            }
            part(sphere(0.012, seg: 8), Mat.clay(UIColor(hex: 0xFFE08A)), f, at: v(0, 0.012, 0))
        }
    }

    static let headphones = Accessory(id: "headphones", name: String(localized: "Headphones"), free: false) { n, r in
        let dark = Mat.clay(UIColor(hex: 0x23252B), rough: 0.35)
        let accent = Mat.clay(UIColor(hex: 0x6FD3FF), rough: 0.3)
        // An arch over the head from ear to ear; the head's centre is 0.2 up, wherever the top of it is.
        let drop = n.position.y - 0.19
        let a = r + 0.015, b = drop + 0.012
        let steps = 14
        var last = SIMD2<Float>(a, 0)
        for k in 1...steps {
            let w = Float(k) / Float(steps) * .pi
            let q = SIMD2<Float>(cos(w) * a, sin(w) * b)
            let d = q - last
            part(capsule(0.017, CGFloat(simd_length(d)) + 0.034), dark, n, at: v((q.x + last.x) / 2, (q.y + last.y) / 2 - drop, 0), rot: v(0, 0, atan2(-d.x, d.y)))
            last = q
        }
        for sx: Float in [-1, 1] {
            part(cyl(0.07, 0.05), dark, n, at: v(sx * (r + 0.012), -drop, 0), rot: v(0, 0, .pi / 2))
            part(cyl(0.05, 0.054), accent, n, at: v(sx * (r + 0.02), -drop, 0), rot: v(0, 0, .pi / 2))
        }
    }

    static let beret = Accessory(id: "beret", name: String(localized: "Beret"), free: false) { n, r in
        let wool = Mat.clay(UIColor(hex: 0xB23A48), rough: 0.95)
        let b = part(sphere(CGFloat(r * 0.85), seg: 24), wool, n, at: v(0.04, 0.02, 0), scale: v(1.05, 0.32, 1.05), rot: v(0, 0, -0.25))
        _ = b
        part(cyl(0.008, 0.04), wool, n, at: v(0.03, 0.08, 0))
    }

    static let halo = Accessory(id: "halo", name: String(localized: "Halo"), free: false) { n, r in
        let t = torus(CGFloat(r * 0.55), 0.012)
        t.ringSegmentCount = 64
        part(t, Mat.glow(UIColor(hex: 0xFFE7A0), intensity: 2.2), n, at: v(0, 0.14, 0), rot: v(0.15, 0, 0), shadow: false)
        let g = SCNPlane(width: CGFloat(r * 2.2), height: CGFloat(r * 2.2))
        g.materials = [Mat.additive(Tex.glow(UIColor(hex: 0xFFD56B)), intensity: 0.45)]
        let gn = SCNNode(geometry: g)
        gn.position = v(0, 0.14, 0)
        gn.eulerAngles = v(-.pi / 2, 0, 0)
        gn.castsShadow = false
        n.addChildNode(gn)
    }
}
