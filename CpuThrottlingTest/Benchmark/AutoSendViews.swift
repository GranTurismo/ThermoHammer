import SwiftUI

/**
 My phone's switch for auto-send ("Share results with the rankings"). It shows ON for a phone that never touched it
 (auto-send is on by default) and always writes an explicit on or off, so an "off" survives. Turning it on only stores
 the choice: runs already made are not sent (they have their own button); the next ones are.
 */
struct AutoSendSettingRow: View {
    @ObservedObject private var store = AutoSendStore.shared

    private var isOn: Binding<Bool> {
        Binding(get: { store.state.isOn },
                set: { on in
                    store.set(on ? .on : .off)
                    AppTelemetry.logAutoSendSetting(on: on)
                })
    }

    var body: some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(AutoSend.settingLabel).bodyFont(16, weight: .semibold).foregroundColor(Forge.ink0)
                    .fixedSize(horizontal: false, vertical: true)
                Text(AutoSend.settingHelp(on: isOn.wrappedValue, noun: DS.deviceNoun)).bodyFont(13).foregroundColor(Forge.ink1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(MintSwitchStyle())
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
    }
}

/** The design's switch: 52 × 32, a mint track when on, a dark knob on it; the whole row is the target. */
struct MintSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 14) {
                configuration.label
                Spacer(minLength: 0)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? DS.teal : Color.white.opacity(0.16)).frame(width: 52, height: 32)
                    Circle().fill(configuration.isOn ? Forge.bg : Forge.ink1).frame(width: 26, height: 26).padding(3)
                }
                .animation(.easeOut(duration: 0.15), value: configuration.isOn)
                .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}
