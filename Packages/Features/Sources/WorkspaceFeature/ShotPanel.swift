import AppKit
import Components
import SwiftUI
import Theme

@MainActor
final class ShotPanelController {
    static let shared = ShotPanelController()

    private var panel: NSPanel?
    private let edge: CGFloat = 12

    func present(_ shot: PendingShot?, model: AppModel) {
        guard let shot else {
            dismiss()
            return
        }
        let host = NSHostingView(rootView: ShotPreview(shot: shot).environmentObject(model))
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = host
        panel.setContentSize(size)
        let screen = NSApp.keyWindow?.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - edge, y: visible.maxY - size.height - edge))
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func dismiss() {
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak panel] in
            MainActor.assumeIsolated {
                panel?.orderOut(nil)
                panel?.contentView = nil
            }
        })
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        return panel
    }
}

struct ShotPreview: View {
    @EnvironmentObject private var model: AppModel
    let shot: PendingShot

    private static let lifetime = 6.0

    @State private var appeared = false
    @State private var isHovering = false
    @State private var isSharing = false
    @State private var remaining = 1.0

    var body: some View {
        VStack(spacing: Theme.Space.s3) {
            thumbnail
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Screenshot").font(Theme.Font.body.weight(.medium))
                    Text("Drag it into any app").font(Theme.Font.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: Theme.Space.s2) {
                action("Save", symbol: "square.and.arrow.down", prominent: true) { model.savePendingShot() }
                action("Copy", symbol: "doc.on.doc") { model.copyPendingShot() }
                ShareLink(item: shot.shareURL) { pill("Share", symbol: "square.and.arrow.up", prominent: false) }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded { isSharing = true })
            }
            Capsule()
                .fill(.quaternary)
                .frame(height: 3)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule().fill(Color.accentColor).frame(width: proxy.size.width * remaining)
                    }
                }
                .opacity(isSharing ? 0 : 1)
        }
        .padding(Theme.Space.s3)
        .frame(width: 284)
        .glassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
        .padding(Theme.Space.s6)
        .offset(x: appeared ? 0 : 36)
        .opacity(appeared ? 1 : 0)
        .scaleEffect(appeared ? 1 : 0.96, anchor: .topTrailing)
        .onHover { isHovering = $0 }
        .onAppear { withAnimation(Theme.Motion.smooth) { appeared = true } }
        .task(id: shot.id) {
            while remaining > 0 {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
                if !isHovering, !isSharing { remaining -= 0.05 / Self.lifetime }
            }
            if model.pendingShot?.id == shot.id { model.savePendingShot() }
        }
        .accessibilityElement(children: .contain)
    }

    private var thumbnail: some View {
        Image(nsImage: shot.image)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity, maxHeight: 220)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.1)))
            .overlay(alignment: .topTrailing) {
                Button { model.savePendingShot() } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 22, height: 22).background(.regularMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .padding(Theme.Space.s2)
                .opacity(isHovering ? 1 : 0)
                .accessibilityLabel("Dismiss")
            }
            .onDrag { NSItemProvider(contentsOf: shot.shareURL) ?? NSItemProvider() }
    }

    private func action(_ title: LocalizedStringKey, symbol: String, prominent: Bool = false, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { pill(title, symbol: symbol, prominent: prominent) }.buttonStyle(.plain)
    }

    private func pill(_ title: LocalizedStringKey, symbol: String, prominent: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
            Text(title).font(Theme.Font.body.weight(.medium))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 30)
        .foregroundStyle(prominent ? Color.white : Color.primary)
        .background(prominent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: Capsule())
        .contentShape(Capsule())
    }
}
