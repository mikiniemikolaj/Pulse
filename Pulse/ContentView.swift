import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack {
            Image(systemName: "waveform.path.ecg")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("Pulse")
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
