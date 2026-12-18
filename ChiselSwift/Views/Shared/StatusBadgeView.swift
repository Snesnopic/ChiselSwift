import SwiftUI
internal import System

struct StatusBadgeView: View {
    let status: FileItem.ProcessingStatus

    var body: some View {
        switch status {
        case .pending:
            Image(systemName: "clock")
                .foregroundColor(.gray)
                .accessibilityLabel("Waiting")

        case .processing:
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel("Compressing")

        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
                .accessibilityLabel("Compressed")
                // the checkmark symbol says it is selected
                .accessibilityRemoveTraits(.isSelected)

        case .simulated:
            Image(systemName: "magnifyingglass.circle.fill")
                .foregroundColor(.blue)
                .accessibilityLabel("Simulated")

        case .noGain:
            Image(systemName: "equal.circle.fill")
                .foregroundColor(.blue)
                .accessibilityLabel("No gain")

        case .skipped:
            Image(systemName: "forward.end.circle.fill")
                .foregroundColor(.yellow)
                .accessibilityLabel("Skipped")

        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.red)
                .accessibilityLabel("Error")

        case .stopped:
            Image(systemName: "clock")
                .foregroundColor(.gray)
                .accessibilityLabel("Stopped")
        }
    }
}

#Preview("Light Mode") {
    VStack(spacing: 16) {
        StatusBadgeView(status: .pending)
        StatusBadgeView(status: .processing)
        StatusBadgeView(status: .completed(URL(filePath: "")!))
        StatusBadgeView(status: .simulated)
        StatusBadgeView(status: .noGain)
        StatusBadgeView(status: .skipped)
        StatusBadgeView(status: .error(""))
        StatusBadgeView(status: .stopped)
    }
    .padding()
    .preferredColorScheme(.light)
}

#Preview("Dark Mode") {
    VStack(spacing: 16) {
        StatusBadgeView(status: .pending)
        StatusBadgeView(status: .processing)
        StatusBadgeView(status: .completed(URL(filePath: "")!))
        StatusBadgeView(status: .simulated)
        StatusBadgeView(status: .noGain)
        StatusBadgeView(status: .skipped)
        StatusBadgeView(status: .error(""))
        StatusBadgeView(status: .stopped)
    }
    .padding()
    .preferredColorScheme(.dark)
}
