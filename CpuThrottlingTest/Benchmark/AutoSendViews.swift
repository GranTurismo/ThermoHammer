import SwiftUI

/**
 My phone's switch for auto-send, at the bottom. It shows ON for a phone that never touched it (auto-send is on by
 default) and always writes an explicit on or off, so an "off" survives. Turning it on only stores the choice: runs
 already made are not sent (they have their own button); the next ones are.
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
            VStack(alignment: .leading, spacing: 4) {
                Text(AutoSend.settingLabel).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    .fixedSize(horizontal: false, vertical: true)
                Text(AutoSend.settingHelp).dsBody(12, color: Forge.ink2)
            }
        }
        .tint(DS.teal)
        .dsCard(padding: 16)
    }
}
