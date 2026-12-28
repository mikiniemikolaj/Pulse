import Observation
import SwiftUI

@MainActor @Observable
final class PanelState {
    static let closingTime = 0.16
    var isShown = false
}

private struct Entrance: ViewModifier {
    let index: Int
    let isShown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .geometryGroup()
            .opacity(isShown ? 1 : 0)
            .offset(y: isShown || reduceMotion ? 0 : -16)
            .animation(
                isShown ? .spring(duration: 0.45, bounce: 0.25).delay(Double(index) * 0.04) : .easeIn(duration: PanelState.closingTime),
                value: isShown
            )
    }
}

private struct PanelTransition: ViewModifier {
    let isShown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isShown || reduceMotion ? 1 : 0.9, anchor: .top)
            .opacity(isShown ? 1 : 0)
            .animation(
                isShown ? .spring(duration: 0.38, bounce: 0.24) : .easeIn(duration: PanelState.closingTime),
                value: isShown
            )
    }
}

extension View {
    func entrance(_ index: Int, isShown: Bool) -> some View {
        modifier(Entrance(index: index, isShown: isShown))
    }

    func panelTransition(isShown: Bool) -> some View {
        modifier(PanelTransition(isShown: isShown))
    }
}
