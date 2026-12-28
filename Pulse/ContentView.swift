import SwiftUI

struct ContentView: View {
    @State private var reader = CPUReader()
    @State private var cpu: CPUUsage?

    var body: some View {
        VStack(spacing: 6) {
            Label("Procesor", systemImage: "cpu")
                .foregroundStyle(.secondary)
            Text(percent(cpu?.total))
                .font(.system(size: 44, weight: .semibold, design: .rounded))
            Text("aplikacje \(percent(cpu?.user)) · system \(percent(cpu?.system))")
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .padding(30)
        .frame(minWidth: 280)
        .task {
            while !Task.isCancelled {
                cpu = reader.read()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func percent(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded()))%" } ?? "—"
    }
}

#Preview {
    ContentView()
}
