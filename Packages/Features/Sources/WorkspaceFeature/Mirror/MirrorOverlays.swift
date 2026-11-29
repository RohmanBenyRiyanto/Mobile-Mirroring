import AppKit
import Components
import SwiftUI
import Theme

struct ToastView: View {
    let text: String
    var file: URL?
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.s2) {
            Text(text).font(Theme.Font.body).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let file {
                Button("Show") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    .buttonStyle(.plain)
                    .font(Theme.Font.body.weight(.medium))
                    .foregroundStyle(Theme.Palette.accentText.color)
                    .padding(.horizontal, Theme.Space.s3)
                    .frame(height: 24)
            }
            Button(action: dismiss) { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 24, height: 24) }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
        }
        .padding(.leading, Theme.Space.s3)
        .padding(.trailing, Theme.Space.s2)
        .padding(.vertical, Theme.Space.s2)
        .frame(maxWidth: 480)
        .glassSurface(in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
        .padding(.horizontal, Theme.Space.s3)
        .padding(.bottom, 32)
    }
}

struct NoticeToast: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let notice = model.notice {
            ToastView(text: notice, file: model.noticeFile) { model.notice = nil }
                .task(id: notice) {
                    try? await Task.sleep(for: .seconds(4))
                    model.notice = nil
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

struct RecordingPill: View {
    let startedAt: Date

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            HStack(spacing: Theme.Space.s2) {
                Circle().fill(Theme.Palette.redFill.color).frame(width: 8, height: 8)
                Text(Self.clock(context.date.timeIntervalSince(startedAt))).font(Theme.Font.monoCaption)
            }
            .padding(.horizontal, Theme.Space.s3)
            .frame(height: 24)
            .overVideo(in: Capsule())
            .padding(.top, Theme.Space.s3)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Recording")
            .accessibilityValue(Self.clock(context.date.timeIntervalSince(startedAt)))
        }
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let (h, m, s) = (total / 3600, total % 3600 / 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

struct QuickEditBar: View {
    let name: String
    let isDirty: Bool
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.s3) {
            Image(systemName: "hand.draw").font(.system(size: 13))
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name).font(Theme.Font.body.weight(.semibold)).lineLimit(1)
                Text("Drag the keys where you want them, then Save").font(Theme.Font.caption).foregroundStyle(.secondary)
            }
            Button("Cancel", action: onCancel).secondaryAction()
            Button("Save", action: onSave).prominentAction().disabled(!isDirty)
        }
        .padding(.horizontal, Theme.Space.s4)
        .frame(height: 44)
        .overVideo(in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        .padding(.top, Theme.Space.s3)
    }
}

struct StreamExitPill: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.s2) {
                Image(systemName: "rectangle.on.rectangle.slash").font(.system(size: 11))
                Text("Exit Stream Mode").font(Theme.Font.body.weight(.medium))
                Text(verbatim: "⇧⌘B").font(Theme.Font.mono).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Theme.Space.s4)
            .frame(height: 30)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .overVideo(in: Capsule())
        .padding(.top, Theme.Space.s3)
    }
}

struct StreamHint: View {
    var body: some View {
        HStack(spacing: Theme.Space.s2) {
            Text("Press")
            Text(verbatim: "⇧⌘B").font(Theme.Font.mono)
            Text("or Esc to show controls")
        }
        .font(Theme.Font.body)
        .padding(.horizontal, Theme.Space.s4)
        .frame(height: 32)
        .overVideo(in: Capsule())
        .padding(.bottom, Theme.Space.s8)
        .allowsHitTesting(false)
    }
}

struct HUDSizeKey: PreferenceKey {
    static let defaultValue = CGSize.zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

