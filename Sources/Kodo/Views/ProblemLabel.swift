import SwiftUI

/// The one thing that went wrong last, in orange.
struct ProblemLabel: View {
    let problem: String

    var body: some View {
        Label(problem, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}
