import SwiftUI
import KeycordCore

/// A compact 75% layout (ANSI, ISO or JIS) coloured by press count (one hue, more = stronger).
/// Character keys show what the active keyboard layout puts on them.
struct Heatmap: View {
    let stats: DeviceStats
    var rows: [[KeyboardLayout.Key]] = KeyboardLayout.rows
    var color: (Double) -> Color = { Color.accentColor.opacity(0.18 + 0.82 * $0) }

    var body: some View {
        let maxCount = max(stats.perKey.values.max() ?? 1, 1)
        GeometryReader { geo in
            let unit = geo.size.width / 15
            let gap: CGFloat = max(1.5, unit * 0.06)
            VStack(alignment: .leading, spacing: gap) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: gap) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, key in
                            let count = stats.perKey[key.usage] ?? 0
                            let t = count == 0 ? 0 : sqrt(Double(count) / Double(maxCount))
                            RoundedRectangle(cornerRadius: unit * 0.12)
                                .fill(count == 0 ? AnyShapeStyle(.quaternary) : AnyShapeStyle(color(t)))
                                .overlay {
                                    // A tall ISO/JIS Return is drawn in two pieces; only the top one is labelled.
                                    Text(verbatim: key.label.isEmpty && key.usage == 0x28 ? "" : KeyNames.layoutLabels[key.usage] ?? key.label)
                                        .font(.system(size: max(6.5, unit * 0.26), weight: .medium))
                                        .foregroundStyle(t > 0.55 ? Color.white : Color.secondary)
                                }
                                .frame(width: unit * key.width - gap, height: unit * 0.86)
                                .help("\(KeyNames.displayName(key.usage)): \(CountUnit.presses.amount(count))")
                        }
                    }
                }
            }
        }
        .aspectRatio(15 / (6 * 0.86 + 0.2), contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Key press heatmap")
    }
}
