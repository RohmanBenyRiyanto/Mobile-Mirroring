import Components
import Networking
import SwiftUI
import Theme

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var flow = OnboardingFlow()

    private var phone: OnboardingFlow.Phone { OnboardingFlow.phone(in: model.devices) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.Space.s5) {
                header
                heading
                stepList
                sample
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 40)
            .padding(.top, Theme.Space.s6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            footer.padding(.horizontal, Theme.Space.s5).frame(height: 64)
        }
        .frame(width: 520, height: 620)
        .animated(value: flow)
        .animated(value: phone)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Theme.Space.s3) {
            BrandTile(size: 48, variant: .darkBlue, style: .glass)
            Spacer(minLength: 0)
            Text("Step \(flow.step.rawValue + 1) of \(OnboardingFlow.Step.allCases.count)").font(Theme.Font.monoCaption).foregroundStyle(.secondary)
            HStack(spacing: Theme.Space.s1) {
                ForEach(Array(flow.dots.enumerated()), id: \.offset) { _, dot in
                    Capsule()
                        .fill(dot == .upcoming ? Theme.Palette.hairline.color : Color.accentColor)
                        .frame(width: dot == .current ? 24 : 8, height: 4)
                }
            }
        }
    }

    // MARK: Content

    private var isReady: Bool { if case .ready = phone { return true } else { return false } }

    @ViewBuilder private var heading: some View {
        switch flow.step {
        case .developerOptions: titles("Turn on Developer options", "Android keeps these settings hidden until you ask for them.")
        case .usbDebugging: titles("Turn on USB debugging", "This lets your Mac see and control the phone.")
        case .allowMac:
            switch phone {
            case let .ready(name, _): titles(LocalizedStringKey("\(name) is ready"), "You can start mirroring now.")
            case .unauthorized: titles("The Mac is not allowed yet", "The request on the phone was closed or declined.")
            case .waiting: titles("Allow this Mac", "The phone asks once for each new computer.")
            }
        }
    }

    private func titles(_ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s1) {
            Text(title).font(.system(size: 22, weight: .semibold))
            Text(detail).font(Theme.Font.body).foregroundStyle(.secondary)
        }
    }

    private var steps: [LocalizedStringKey] {
        switch flow.step {
        case .developerOptions: return ["Open Settings, then About phone.", "Tap Build number seven times.", "Enter your screen lock if the phone asks."]
        case .usbDebugging: return ["Open Settings › System › Developer options.", "Turn on USB debugging.", "Plug the phone into this Mac."]
        case .allowMac:
            switch phone {
            case .ready: return ["USB debugging is on.", "This Mac is allowed."]
            case .unauthorized: return ["Unplug the cable and plug it in again.", "Tap Allow when the phone asks."]
            case .waiting: return ["Unlock the phone.", "Tick “Always allow from this computer”.", "Tap Allow."]
            }
        }
    }

    private var stepList: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: Theme.Space.s2) {
                    Text(verbatim: "\(index + 1)")
                        .font(Theme.Font.monoCaption)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.secondary.opacity(0.6), lineWidth: 1))
                    Text(step).font(Theme.Font.body).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Sample

    @ViewBuilder private var sample: some View {
        switch phone {
        case let .ready(name, serial) where flow.isLast:
            card("This Mac sees") {
                HStack(spacing: Theme.Space.s3) {
                    Image(systemName: "iphone").font(.system(size: 22)).foregroundStyle(.secondary).frame(width: 28)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: name).font(Theme.Font.body.weight(.semibold))
                        Text(verbatim: serial).font(Theme.Font.monoCaption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(Theme.Space.s3)
            }
        case .unauthorized where flow.isLast:
            VStack(alignment: .leading, spacing: Theme.Space.s2) {
                card("This Mac sees") {
                    HStack(spacing: Theme.Space.s3) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 18)).foregroundStyle(.orange).frame(width: 28)
                        Text("Still unauthorized").font(Theme.Font.body.weight(.semibold))
                        Spacer(minLength: 0)
                    }
                    .padding(Theme.Space.s3)
                }
                Text("If no request appears, open Developer options and choose Revoke USB debugging authorizations.").font(Theme.Font.caption).foregroundStyle(.secondary)
            }
        default:
            card("On the phone") {
                switch flow.step {
                case .developerOptions:
                    sampleRow("Android version", value: "15")
                    sampleRow("Build number", value: "tap × 7", highlighted: true)
                    sampleRow("Model", value: "Pixel 8")
                case .usbDebugging:
                    sampleRow("Stay awake", isOn: false)
                    sampleRow("USB debugging", isOn: true, highlighted: true)
                    sampleRow("Wireless debugging", isOn: false)
                case .allowMac:
                    allowDialog
                }
            }
        }
    }

    private func card(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            Text(title).font(Theme.Font.caption.weight(.medium)).foregroundStyle(.secondary)
            VStack(spacing: 0) { content() }
                .padding(Theme.Space.s1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.Palette.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.Palette.hairline.color, lineWidth: 1))
        }
    }

    private func sampleRow(_ title: LocalizedStringKey, value: String? = nil, isOn: Bool? = nil, highlighted: Bool = false) -> some View {
        HStack(spacing: Theme.Space.s2) {
            Text(title).font(Theme.Font.body.weight(highlighted ? .semibold : .regular))
            Spacer(minLength: 0)
            if let value { Text(verbatim: value).font(Theme.Font.monoCaption).foregroundStyle(highlighted ? Color.white : Color.secondary) }
            if let isOn { switchGlyph(isOn, highlighted: highlighted) }
        }
        .foregroundStyle(highlighted ? Color.white : Color.primary)
        .padding(.horizontal, Theme.Space.s3)
        .frame(height: 44)
        .background(highlighted ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func switchGlyph(_ isOn: Bool, highlighted: Bool) -> some View {
        Capsule()
            .fill(isOn ? (highlighted ? Color.white.opacity(0.9) : Color.accentColor) : Color.secondary.opacity(0.35))
            .frame(width: 30, height: 18)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(isOn && highlighted ? Color.accentColor : Color.white).frame(width: 14, height: 14).padding(2)
            }
    }

    private var allowDialog: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            Text("Allow USB debugging?").font(Theme.Font.body.weight(.semibold))
            Text(verbatim: "RSA key fingerprint: 4F:9C:21:…:B8:07").font(Theme.Font.monoCaption).foregroundStyle(.secondary)
            HStack(spacing: Theme.Space.s2) {
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.accentColor).frame(width: 14, height: 14)
                    .overlay(Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.white))
                Text("Always allow from this computer").font(Theme.Font.body)
            }
            HStack(spacing: Theme.Space.s4) {
                Spacer(minLength: 0)
                Text("Cancel").font(Theme.Font.body).foregroundStyle(.secondary)
                Text("Allow").font(Theme.Font.body.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, Theme.Space.s3).padding(.vertical, Theme.Space.s1)
                    .background(Color.accentColor, in: Capsule())
            }
        }
        .padding(Theme.Space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: Theme.Space.s2) {
            if !(flow.isLast && isReady) { Button("Skip Setup") { finish() }.buttonStyle(.plain).font(Theme.Font.body.weight(.medium)) }
            Spacer(minLength: 0)
            if flow.isLast && !isReady && phone == .waiting {
                ProgressView().controlSize(.small)
                Text("Waiting for the phone").font(Theme.Font.body)
            }
            if !flow.isFirst { Button("Back") { flow.back() }.secondaryAction() }
            if !flow.isLast {
                Button("Continue") { flow.next() }.prominentAction().keyboardShortcut(.defaultAction)
            } else if isReady {
                Button("Start Mirroring") { finish(); model.connect() }.prominentAction().keyboardShortcut(.defaultAction)
            } else if phone == .unauthorized {
                Button("Try Again") { model.refreshDevicesNow() }.prominentAction()
            } else {
                Button("Done") { finish() }.prominentAction().disabled(true)
            }
        }
    }

    private func finish() {
        model.finishOnboarding()
        dismiss()
    }
}
