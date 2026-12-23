import SwiftUI
import AVFoundation
import simd

/// App Store screenshot tour, only when launched with `-shots` (scripts/sim-shots.sh). Sets each scene up with
/// simulated viewers, writes its name to Documents/shots/ready and waits for the script's answer in
/// Documents/shots/next. A name ending in "@<degrees>" asks the script to set the iPhone Duo simulator's hinge
/// first. For stage shots it also writes <name>.json with the eye and surface sizes, so the composer can draw the
/// half-open phone from exactly the viewer's point of view.
@MainActor
struct ShotsTour {
    nonisolated static var active: Bool { ProcessInfo.processInfo.arguments.contains("-shots") }
    nonisolated static var inner: Bool { ProcessInfo.processInfo.arguments.contains("-shotsInner") }
    nonisolated static var hideControls: Bool { active }
    /// Evidence run: first launch as a new user sees it (guide, no camera, no simulated viewer).
    nonisolated static var firstRun: Bool { ProcessInfo.processInfo.arguments.contains("-shotsFirstRun") }

    let engine: Engine

    private var dir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("shots")
    }

    func run() async {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("next"))
        engine.simulate = true
        engine.demoOrbit = false
        engine.musicOn = true
        try? await Task.sleep(for: .seconds(3))

        if ProcessInfo.processInfo.arguments.contains("-shotsBake") {
            // Draws every picker picture for Tinyfolk/Portraits (see scripts/bake-portraits.py).
            for c in Cast.all {
                for a in [nil] + Wardrobe.all.map({ Optional($0.id) }) {
                    let img = await Thumbnails.load("bake-" + Thumbnails.key(c, accessory: a)) { Thumbnails.character(c, accessory: a) }
                    try? img.pngData()?.write(to: dir.appendingPathComponent(Thumbnails.key(c, accessory: a) + ".png"))
                }
            }
            for s in Stages.all {
                let img = await Thumbnails.load("bake-" + Thumbnails.key(s)) { Thumbnails.stage(s) }
                try? img.pngData()?.write(to: dir.appendingPathComponent(Thumbnails.key(s) + ".png"))
            }
            write("ready", "done")
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-shotsCast") {
            await castCloseups()
            write("ready", "done")
            return
        }
        if Self.firstRun {
            await evidence()
            write("ready", "done")
            return
        }
        if Self.inner {
            // On the inner display the tall window (fold across) is "portrait".
            orient(.portrait)
            try? await Task.sleep(for: .seconds(2))
            await stage(name: "1-stage@112", character: "pim", stage: "studio", song: "lantern", hinge: 112,
                        a: SIMD3(-0.02, 0.21, 0.36), b: nil, greet: true)
            await stage(name: "2-two@118", character: "juni", stage: "garden", song: "boats", hinge: 118,
                        a: SIMD3(-0.08, 0.2, 0.37), b: SIMD3(0.2, 0.17, 0.33), greet: false)
            await stage(name: "3-dance@106", character: "odette", stage: "rooftop", song: "bossa", hinge: 106,
                        a: SIMD3(0.06, 0.18, 0.35), b: nil, greet: false)
            await stage(name: "4-tide@120", character: "cosmo", stage: "tide", song: "tide", hinge: 120,
                        a: SIMD3(0.0, 0.22, 0.34), b: nil, greet: false)
            // Fully open: the floor gives way and the friend lands in the lantern well.
            orient(.landscape)
            engine.hingeOverride = 180
            engine.presentationOverride = .well
            engine.simA = SIMD3(0, -0.1, 0.3)
            try? await Task.sleep(for: .seconds(9))
            await step("5-well@180")
            engine.presentationOverride = nil
        } else {
            await window(name: "1-box", presentation: .diorama, character: "pim", stage: "studio", song: "lantern",
                         a: SIMD3(-0.03, -0.02, 0.32), b: nil, greet: true)
            await window(name: "2-two", presentation: .diorama, character: "juni", stage: "garden", song: "boats",
                         a: SIMD3(-0.05, -0.03, 0.33), b: SIMD3(0.13, 0.0, 0.3), greet: false)
            await window(name: "3-well", presentation: .well, character: "lumen", stage: "rooftop", song: "tide",
                         a: SIMD3(0.0, -0.1, 0.3), b: nil, greet: false, wait: 10)
            await window(name: "4-snow", presentation: .diorama, character: "kumo", stage: "winter", song: "wiegenlied",
                         a: SIMD3(0.04, 0.0, 0.32), b: nil, greet: false)
        }

        // Picker and paywall.
        engine.presentationOverride = nil
        engine.characterID = "mossy"
        engine.stageID = "garden"
        engine.shotSheet = .picker(.cast)
        await step("6-friends")
        engine.shotSheet = nil
        try? await Task.sleep(for: .seconds(1))
        engine.shotSheet = .paywall
        await step("7-paywall")
        engine.shotSheet = nil
        write("ready", "done")
    }

    /// What a new user sees: first launch with the guide, then the half-open stage with no face seen (idle sway),
    /// two frames 3 s apart to show it keeps moving.
    private func evidence() async {
        engine.simulate = false
        engine.firstRunEvidence = true
        try? await Task.sleep(for: .seconds(3))
        await step("e1-guide", settle: false)
        engine.firstRunEvidence = false
        if Self.inner {
            orient(.portrait)
            engine.hingeOverride = 110
            engine.presentationOverride = .stage
            try? await Task.sleep(for: .seconds(4))
            await step("e2-noface-a@110", settle: false)
            try? await Task.sleep(for: .seconds(2.7))
            await step("e3-noface-b@110", settle: false)
        } else {
            engine.presentationOverride = .diorama
            try? await Task.sleep(for: .seconds(3))
            await step("e2-noface-a", settle: false)
            try? await Task.sleep(for: .seconds(2.7))
            await step("e3-noface-b", settle: false)
        }
        // New Pro features: a duet with hats, then a dance party.
        engine.simulate = true
        engine.demoOrbit = false
        engine.accessoryID = "crown"
        engine.partnerID = "juni"
        try? await Task.sleep(for: .seconds(3))
        await step(Self.inner ? "e4-duet@110" : "e4-duet", settle: false)
        engine.world.party()
        try? await Task.sleep(for: .seconds(2.5))
        await step(Self.inner ? "e5-party@110" : "e5-party", settle: false)
        // A real share clip, made the way the button makes it; its length and size go to clip.json.
        if let v = engine.holoView {
            let clip = ShareClip()
            clip.start(from: v)
            for _ in 0..<60 where clip.ready == nil { try? await Task.sleep(for: .seconds(0.5)) }
            var json = "{\"made\":false}"
            if let u = clip.ready {
                let asset = AVURLAsset(url: u)
                let d = (try? await asset.load(.duration))?.seconds ?? 0
                let track = try? await asset.loadTracks(withMediaType: .video).first
                let sz = (try? await track?.load(.naturalSize)) ?? .zero
                let bytes = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
                json = String(format: "{\"made\":true,\"seconds\":%.2f,\"width\":%.0f,\"height\":%.0f,\"bytes\":%d}", d, sz.width, sz.height, bytes)
                try? FileManager.default.copyItem(at: u, to: dir.appendingPathComponent("clip.mp4"))
            }
            write("clip.json", json)
        }
    }

    /// Close looks at the showpieces, captured in the app itself so a trick is caught at its best moment.
    private func castCloseups() async {
        engine.simulate = true
        engine.demoOrbit = false
        engine.musicOn = false
        engine.accessoryID = ""
        engine.partnerID = ""
        if Self.inner {
            orient(.portrait)
            engine.hingeOverride = 110
            engine.presentationOverride = .stage
        } else {
            engine.presentationOverride = .diorama
        }
        try? await Task.sleep(for: .seconds(2))
        let stages = ["ember": "rooftop", "opal": "tide", "miso": "library", "orlo": "garden"]
        for c in Showpieces.all {
            engine.stageID = stages[c.id] ?? "studio"
            engine.characterID = c.id
            try? await Task.sleep(for: .seconds(3.5))
            capture("c-\(c.id)-1-idle")
            engine.simA.x += 0.12
            try? await Task.sleep(for: .seconds(1.5))
            capture("c-\(c.id)-2-side")
            engine.simA.x -= 0.12
            engine.world.tapCharacter()
            try? await Task.sleep(for: .seconds(0.95))
            capture("c-\(c.id)-3-trick")
            try? await Task.sleep(for: .seconds(2.5))
        }
        engine.characterID = "miso"
        engine.partnerID = "ember"
        try? await Task.sleep(for: .seconds(3))
        capture("c-duet")
        engine.partnerID = ""
        engine.shotSheet = .paywall
        await step("c-paywall")
        engine.shotSheet = .picker(.cast)
        await step("c-picker")
    }

    private func capture(_ name: String) {
        guard let img = engine.holoView?.clipFrame(pixelHeight: 1800) else { return }
        try? img.pngData()?.write(to: dir.appendingPathComponent(name + ".png"))
    }

    private func configure(character: String, stage: String, song: String, a: SIMD3<Float>, b: SIMD3<Float>?) async {
        engine.characterID = character
        engine.stageID = stage
        engine.songID = song
        engine.simBOn = false
        try? await Task.sleep(for: .seconds(0.5))
        engine.simA = a
        if let b { engine.simB = b }
    }

    private func stage(name: String, character: String, stage: String, song: String, hinge: Double,
                       a: SIMD3<Float>, b: SIMD3<Float>?, greet: Bool) async {
        engine.hingeOverride = hinge
        engine.presentationOverride = .stage
        await configure(character: character, stage: stage, song: song, a: a, b: b)
        try? await Task.sleep(for: .seconds(3))
        engine.simA = a
        if b != nil {
            engine.simBOn = true
            try? await Task.sleep(for: .seconds(1.2))
        } else if greet {
            engine.world.greetNewcomer()
            try? await Task.sleep(for: .seconds(0.5))
        } else {
            try? await Task.sleep(for: .seconds(2))
        }
        writeGeometry(name: String(name.split(separator: "@")[0]), eye: a, hinge: hinge)
        await step(name, settle: false)
    }

    private func window(name: String, presentation: Presentation, character: String, stage: String, song: String,
                        a: SIMD3<Float>, b: SIMD3<Float>?, greet: Bool, wait: Double = 3) async {
        engine.presentationOverride = presentation
        await configure(character: character, stage: stage, song: song, a: a, b: b)
        try? await Task.sleep(for: .seconds(wait))
        engine.simA = a
        if b != nil {
            engine.simBOn = true
            try? await Task.sleep(for: .seconds(1.2))
        } else if greet {
            engine.world.greetNewcomer()
            try? await Task.sleep(for: .seconds(0.5))
        }
        await step(name, settle: false)
    }

    private func writeGeometry(name: String, eye: SIMD3<Float>, hinge: Double) {
        let g = engine.geometry
        let fold = g.fold ?? .zero
        var json = String(format: "{\"hinge\":%.2f,\"eye\":[%.4f,%.4f,%.4f],\"size\":[%.1f,%.1f],\"fold\":[%.1f,%.1f,%.1f,%.1f],\"interface\":%ld,\"scale\":%.2f",
                          hinge, eye.x, eye.y, eye.z, g.size.width, g.size.height, fold.minX, fold.minY, fold.width, fold.height,
                          g.interface.rawValue, g.nativeScale)
        if let l = engine.world.layout, let up = l.upper {
            json += String(format: ",\"presentation\":\"stage\",\"upper\":[%.4f,%.4f],\"lower\":[%.4f,%.4f]", up.width, up.height, l.lower.width, l.lower.height)
        } else {
            json += ",\"presentation\":\"\(engine.world.layout.map { "\($0.presentation)" } ?? "none")\""
        }
        json += "}"
        write("\(name).json", json)
    }

    private func step(_ name: String, settle: Bool = true) async {
        if settle { try? await Task.sleep(for: .seconds(2.5)) }
        write("ready", name)
        for _ in 0..<1200 {
            if let s = try? String(contentsOf: dir.appendingPathComponent("next"), encoding: .utf8), s == name { return }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    /// Asks the scene for an interface orientation (the half-open stage needs the fold running across the window).
    private func orient(_ mask: UIInterfaceOrientationMask) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    private func write(_ file: String, _ text: String) {
        try? text.write(to: dir.appendingPathComponent(file), atomically: true, encoding: .utf8)
    }
}
