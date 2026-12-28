import SwiftUI

/// Karta z nagłówkiem, która po kliknięciu sprężyście się rozwija i pokazuje szczegóły.
struct ExpandableCard<Details: View>: View {
    let title: String
    let icon: String
    let color: Color
    let value: String
    let valueColor: Color
    let isOpen: Bool
    let toggle: () -> Void
    @ViewBuilder let details: Details

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.22), toggle)
            } label: {
                header
            }
            .buttonStyle(.plain)
            .accessibilityValue("\(value), \(isOpen ? tr("rozwinięte", "expanded") : tr("zwinięte", "collapsed"))")

            // Wysokość rośnie od zera, a treść jest przycięta, więc nie nachodzi na nagłówek.
            details
                .padding([.horizontal, .bottom], 12)
                .padding(.top, 2)
                .fixedSize(horizontal: false, vertical: true)
                .scaleEffect(isOpen || reduceMotion ? 1 : 0.94, anchor: .top)
                .opacity(isOpen ? 1 : 0)
                .frame(height: isOpen ? nil : 0, alignment: .top)
                .clipped()
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(isOpen || isHovered ? 0.09 : 0.05), in: .rect(cornerRadius: 14))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) { isHovered = hovering }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.16), in: .rect(cornerRadius: 8))
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                // Przenikanie zamiast przewijania cyfr, które zabierało około połowy czasu procesora zużywanego przez Pulse.
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: value)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.tertiary)
                .rotationEffect(.degrees(isOpen ? 90 : 0))
        }
        .padding(10)
        .contentShape(.rect)
    }
}

struct DetailRow: View {
    let label: String
    let value: String
    /// Kolor kropki, która łączy wiersz z częścią wykresu.
    var color: Color?

    var body: some View {
        HStack(spacing: 6) {
            if let color {
                Circle().fill(color).frame(width: 7, height: 7)
            }
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).monospacedDigit()
        }
        .font(.system(size: 12))
    }
}
