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
                Text("Hardware").dsTitle(17).accessibilityAddTraits(.isHeader)
                HardwareRows(rows: rows)
            }
            .dsCard()
        }
    }
}

/** The rows alone: a line above each, the label quiet on the left, the value on the right. */
struct HardwareRows: View {
    let rows: [BenchmarkDetail.Row]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                RowDivider(inset: 0)
                FactRow(label: r.label, value: r.value, minHeight: 48)
            }
        }
    }
}
