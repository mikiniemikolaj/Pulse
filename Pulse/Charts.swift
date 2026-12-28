import SwiftUI

struct ChartPoint: Equatable {
    let time: Date
    let value: Double
}

/// Wykres ostatnich dwóch minut. Punkty leżą tam, gdzie wypadł pomiar, także gdy odstępy są nierówne.
struct LineChart: View {
    static let span: TimeInterval = 120

    let points: [ChartPoint]
    /// Górna granica skali; nil dopasowuje ją do największej wartości.
    var maximum: Double?
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard let end = points.last?.time, points.count > 1 else { return }
            let top = max(maximum ?? points.map(\.value).max() ?? 1, 1)
            let line = points.map { point in
                CGPoint(
                    x: size.width * (1 - end.timeIntervalSince(point.time) / Self.span),
                    y: 1 + (size.height - 2) * (1 - min(point.value, top) / top)
                )
            }
            var stroke = Path()
            stroke.addLines(line)
            var area = stroke
            area.addLine(to: CGPoint(x: line[line.count - 1].x, y: size.height))
            area.addLine(to: CGPoint(x: line[0].x, y: size.height))

            let fill = Gradient(colors: [color.opacity(0.4), color.opacity(0.03)])
            context.fill(area, with: .linearGradient(fill, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(stroke, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        }
        .background(.primary.opacity(0.04))
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}

/// Po jednym słupku na każdy rdzeń procesora.
struct CoreBars: View {
    let loads: [Double]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(loads.indices, id: \.self) { index in
                GeometryReader { geometry in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.load(loads[index], normal: .blue).gradient)
                        .frame(height: max(2, geometry.size.height * loads[index] / 100))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .background(.primary.opacity(0.07), in: .rect(cornerRadius: 3))
                .help("\(tr("Rdzeń", "Core")) \(index + 1): \(Format.percent(loads[index]))")
            }
        }
        .animation(.smooth(duration: 0.6), value: loads)
        .accessibilityHidden(true)
    }
}

extension Color {
    /// Od 75% pomarańczowy, od 90% czerwony.
    static func load(_ percent: Double, normal: Color) -> Color {
        percent >= 90 ? .red : percent >= 75 ? .orange : normal
    }
}

/// Pasek podzielony na kolorowe części; reszta paska to wolne miejsce.
struct SegmentBar: View {
    struct Part {
        let fraction: Double
        let color: Color
    }

    let parts: [Part]

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                ForEach(parts.indices, id: \.self) { index in
                    parts[index].color
                        .frame(width: geometry.size.width * min(max(parts[index].fraction, 0), 1))
                }
            }
            .animation(.smooth(duration: 0.6), value: parts.map(\.fraction))
        }
        .frame(height: 9)
        .background(.primary.opacity(0.1))
        .clipShape(.capsule)
        .accessibilityHidden(true)
    }
}
