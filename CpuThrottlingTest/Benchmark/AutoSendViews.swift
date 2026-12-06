import SwiftUI

/**
 The one-time question on a result (AutoSend.decide said ask): ADD IT turns auto-send on and sends this run now through
 the caller's own send, so a challenge answer still carries its challenge; NOT NOW turns it off and leaves the manual
 button as it was. An alert has no other way out, so either answer is always stored.
 */
private struct AutoSendAlert: ViewModifier {
    @Binding var isPresented: Bool
    let onAdd: () -> Void

    func body(content: Content) -> some View {
        content.alert(AutoSend.askTitle, isPresented: $isPresented) {
            Button(AutoSend.askAdd) { answer(add: true) }
                .keyboardShortcut(.defaultAction)
            Button(AutoSend.askNotNow, role: .cancel) { answer(add: false) }
        } message: {
            Text(AutoSend.askMessage(noun: DS.deviceNoun))
        }
    }

    private func answer(add: Bool) {
        AutoSendStore.shared.set(add ? .on : .off)
        AppTelemetry.logAutoSendChoice(add: add)
        if add { onAdd() }
    }
}

extension View {
    /// The auto-send question (AutoSendAlert); `onAdd` sends the run on screen.
    func autoSendAlert(isPresented: Binding<Bool>, onAdd: @escaping () -> Void) -> some View {
        modifier(AutoSendAlert(isPresented: isPresented, onAdd: onAdd))
    }
}

/**
 My phone's switch for the same choice, at the bottom. Turning it on only stores the answer: runs already made are not
 sent (they have their own button); the next ones are.
 */
struct AutoSendSettingRow: View {
    @ObservedObject private var store = AutoSendStore.shared

    private var isOn: Binding<Bool> {
        Binding(get: { store.state == .on },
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
