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
                Text("Hardware").font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
                    .accessibilityAddTraits(.isHeader)
                HardwareRows(rows: rows)
            }
            .dsCard(padding: 16)
        }
    }
}

/** The rows alone: a hairline above each, the label quiet on the left, the value on the right (40 high, as drawn). */
struct HardwareRows: View {
    let rows: [BenchmarkDetail.Row]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                Rectangle().fill(DS.divider).frame(height: 1)
                HStack(alignment: .firstTextBaseline) {
                    Text(r.label).bodyFont(14).foregroundColor(Forge.ink2)
                    Spacer(minLength: 12)
                    Text(r.value).bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0).multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 9)
                .frame(minHeight: 40)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
