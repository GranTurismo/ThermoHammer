import SwiftUI

/**
 What a device is made of, as plain rows (Cores, RAM): on My phone from this device's own reading (DeviceSpecs.rows), and
 on a leaderboard run's page from the `hardware` rows the server sends. Shows nothing when there are no rows: an older
 server, or a run whose app sent none.
 */
struct HardwareCard: View {
    let rows: [BenchmarkDetail.Row]

    var body: some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Hardware").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    HStack(alignment: .top) {
                        Text(r.label).font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
                        Spacer(minLength: 12)
                        Text(r.value).font(ThermoFont.mono(11, weight: .bold)).foregroundColor(Forge.ink0).multilineTextAlignment(.trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .dsCard(padding: 16, radius: 18)
        }
    }
}
