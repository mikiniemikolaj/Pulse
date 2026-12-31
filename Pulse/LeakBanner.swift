import AppKit
import SwiftUI

struct LeakBanner: View {
    let leak: MemoryLeak
    let dismiss: () -> Void

    @State private var isConfirming = false
    @State private var isClosing = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "memorychip.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(leak.app.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(tr("Możliwy wyciek pamięci", "Possible memory leak"))
                    .font(.system(size: 11))
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let app = leak.app.closable {
                Button { close(app) } label: {
                    Text(isConfirming ? tr("Na pewno?", "Sure?") : tr("Zamknij", "Quit"))
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .foregroundStyle(.white)
                        .background(isConfirming ? .red : .orange, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
            }
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 24)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(tr("Ukryj to ostrzeżenie", "Hide this warning"))
            .accessibilityLabel(tr("Ukryj to ostrzeżenie", "Hide this warning"))
        }
        .padding(10)
        .background(.orange.opacity(0.14), in: .rect(cornerRadius: 14))
    }

    private var status: String {
        if isClosing { return tr("Czekam, aż się zamknie. Może pytać o zapis.", "Waiting for it to quit. It may ask to save.") }
        return tr(
            "+\(Format.processMemory(leak.grown)) w \(Format.duration(leak.minutes))",
            "+\(Format.processMemory(leak.grown)) in \(Format.duration(leak.minutes))"
        )
    }

    private func close(_ app: NSRunningApplication) {
        guard isConfirming else {
            isConfirming = true
            Task {
                try? await Task.sleep(for: .seconds(4))
                isConfirming = false
            }
            return
        }
        isConfirming = false
        isClosing = app.terminate()
    }
}

extension TrackedApp {
    @MainActor
    var closable: NSRunningApplication? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
              app.bundleIdentifier != "com.apple.finder", app != .current else { return nil }
        return app
    }
}
