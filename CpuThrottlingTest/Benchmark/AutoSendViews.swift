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
                Text(AutoSend.settingLabel).dsTitle(17).fixedSize(horizontal: false, vertical: true)
                Text(AutoSend.settingHelp(on: isOn.wrappedValue, noun: DS.deviceNoun)).dsBody(15)
            }
            .multilineTextAlignment(.leading)
        }
        .toggleStyle(MintSwitchStyle())
        .padding(.horizontal, DS.pad).padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
    }
}

/** The app's switch: 52 × 32, a green track when on, a white knob on it; the whole row is the target. */
struct MintSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 14) {
                configuration.label
                Spacer(minLength: 0)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? DS.mint : Color(hex: 0xAEB7BF)).frame(width: 52, height: 32)
                    Circle().fill(Forge.surface).shadow(color: Forge.ink0.opacity(0.18), radius: 2, y: 1).frame(width: 26, height: 26).padding(3)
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
