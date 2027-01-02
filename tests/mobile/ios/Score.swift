import SwiftUI
import WaveletCore

@main
struct ScoreApp: App {
    var body: some Scene {
        WindowGroup { ScoreView() }
    }
}

struct ScoreView: View {
    @State private var number = "13"
    @State private var change = "3"
    @State private var message = ""
    @AppStorage("recentScore") private var recent = "No score yet"
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Wavelet Score").font(.largeTitle.bold())
            Text(message.isEmpty ? recent : message)
                .font(.title2.monospacedDigit())
                .accessibilityIdentifier("result")
            TextField("Starting value", text: $number)
                .accessibilityIdentifier("number")
            TextField("Adjustment", text: $change)
                .accessibilityIdentifier("change")
            HStack {
                Button("Calculate", action: calculate)
                    .buttonStyle(.borderedProminent)
                Button("Clear") {
                    number = ""
                    change = ""
                    message = ""
                }
                .buttonStyle(.bordered)
            }
            Spacer()
        }
        .textFieldStyle(.roundedBorder)
        .focused($editing)
        .padding(24)
    }

    private func calculate() {
        editing = false
        guard let x = Int64(number), let y = Int64(change) else {
            message = "Enter two integers"
            return
        }
        let result = wavelet_apply(x, y)
        switch result.status {
        case 0:
            recent = "Score: \(result.value)"
            message = ""
        case 1:
            message = "Adjustment must be nonnegative"
        case 3:
            message = "Score out of range"
        default:
            message = "Calculation failed"
        }
    }
}
