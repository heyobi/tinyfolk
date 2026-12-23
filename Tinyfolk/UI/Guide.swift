import SwiftUI

/// First-run guide: how to hold it, where to sit, and light for the camera. Three short steps; the last one asks
/// for the camera, because without it the 3D cannot follow the viewer. Also opens from Settings.
struct GuideView: View {
    @EnvironmentObject var engine: Engine
    let done: () -> Void
    @State private var step = 0

    private struct Page {
        let symbol: String
        let title: LocalizedStringKey
        let text: LocalizedStringKey
    }

    private var pages: [Page] {
        let duo = engine.hasHinge
        return [
            duo ? Page(symbol: "laptopcomputer", title: "Stand it like a tiny laptop",
                       text: "Open iPhone Duo about halfway and set it on a table, the fold running across. Your friend stands on the fold.")
                : Page(symbol: "iphone", title: "A window into a little box",
                       text: "Hold it at arm's length and the screen becomes a window into a tiny diorama. Lay it flat to look down into a well."),
            Page(symbol: "eye", title: "Sit right in front",
                 text: "The 3D is drawn for your eyes, about an arm's length away. Move your head slowly to look around. One person at a time gets the true view."),
            Page(symbol: "sun.max", title: "Let it see you",
                 text: "The front camera finds your eyes; nothing is recorded or sent. Keep some light on your face so it does not lose you."),
        ]
    }

    var body: some View {
        let p = pages[step]
        VStack(spacing: 16) {
            Image(systemName: p.symbol)
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(height: 50)
                .id(step)
                .transition(.scale.combined(with: .opacity))
            Text(p.title).font(.title3.bold()).multilineTextAlignment(.center)
            Text(p.text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(0..<pages.count, id: \.self) { i in
                    Circle().fill(i == step ? Color.primary : Color.primary.opacity(0.25)).frame(width: 6, height: 6)
                }
            }
            .accessibilityHidden(true)
            HStack {
                if step < pages.count - 1 {
                    Button("Skip", action: done).buttonStyle(.bordered)
                    Spacer()
                    Button { withAnimation(.spring(duration: 0.35)) { step += 1 } } label: { Text("Next").bold() }
                        .buttonStyle(.borderedProminent)
                } else {
                    if engine.tracking == .running || engine.tracking == .unavailable {
                        Spacer()
                        Button(action: done) { Text("Done").bold() }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Not now", action: done).buttonStyle(.bordered)
                        Spacer()
                        Button {
                            if engine.tracking == .denied, let u = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(u)
                            } else {
                                engine.enableTracking()
                            }
                            done()
                        } label: { Text("Follow my eyes").bold() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .padding(22)
        .glass(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .frame(maxWidth: 440)
    }
}

/// A small hint over the scene when the 3D cannot follow the viewer.
struct TrackingHint: View {
    @EnvironmentObject var engine: Engine
    let guideSeen: Bool

    var body: some View {
        Group {
            if engine.tooDark {
                Label("It's too dark for the camera to see you. Turn on a light or face a window.", systemImage: "lightbulb")
                    .pill()
            } else if engine.cantSeeViewer {
                Label("Can't see you. Face the screen, with some light on your face.", systemImage: "eye.slash")
                    .pill()
            } else if guideSeen && engine.presentation == .stage && (engine.tracking == .off || engine.tracking == .needsPermission || engine.tracking == .denied) {
                Button {
                    if engine.tracking == .denied, let u = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(u)
                    } else {
                        engine.enableTracking()
                    }
                } label: {
                    Label("Turn on head tracking for true 3D", systemImage: "eye")
                        .pill()
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: engine.cantSeeViewer)
    }
}

private extension View {
    func pill() -> some View {
        self.font(.footnote.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .glass(Capsule())
            .padding(.horizontal, 24)
    }
}
