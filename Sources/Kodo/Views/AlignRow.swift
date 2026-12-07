import SwiftUI

/// Align: timing each speaker with a chirp and the Mac's microphone, then keeping them in
/// step by listening to the music now and then.
struct AlignRow: View {
    static let id = "align"

    let model: KodoModel
    @Binding var highlight: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.badge.mic")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: Design.symbolSize, height: Design.symbolSize)
                .accessibilityHidden(true)
            if let progress = model.alignment.calibration {
                VStack(alignment: .leading, spacing: 3) {
                    Text(progress.output.isEmpty ? "Getting ready…" : "Listening to \(progress.output)…")
                        .lineLimit(1)
                    ProgressView(value: progress.fraction)
                        .controlSize(.mini)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Cancel", action: cancel)
                    .controlSize(.small)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Align")
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .opacity(isAvailable ? 1 : 0.6)
        .panelRow(Self.id, highlight: $highlight)
        .onTapGesture(perform: calibrate)
        .disabled(!isAvailable)
        .help("Times each speaker with a short chirp and your Mac's microphone, then listens to the music every 10 minutes to keep them in step")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { calibrate() }
        .accessibilityActions {
            if model.alignment.isCalibrating {
                Button("Cancel", action: cancel)
            }
        }
    }

    private var isAvailable: Bool {
        model.alignment.canCalibrate || model.alignment.isCalibrating
    }

    private var note: String {
        if !model.alignment.canCalibrate {
            return "Add another speaker to sync"
        }
        // Sync already works from what each speaker reports about itself; measuring is the
        // optional step from close to exact.
        if model.rooms.needsCalibration {
            return "Approximate sync"
        }
        let group = model.rooms.group
        if let check = model.alignment.lastSyncCheck, check.groupID == group.id, check.date > group.calibratedAt ?? .distantPast {
            let when = check.date.formatted(.relative(presentation: .named))
            return check.result == .unclear ? "Couldn't check \(when)" : "Kept in sync \(when)"
        }
        guard let date = group.calibratedAt else {
            return "Aligned"
        }
        return "Aligned \(date.formatted(.relative(presentation: .named)))"
    }

    private func calibrate() {
        model.alignment.calibrate()
    }

    private func cancel() {
        model.alignment.cancelCalibration()
    }
}
