import SwiftUI

/// Align: timing each speaker with a chirp and the Mac's microphone, then keeping them in
/// step by listening to the music now and then. Shown while two or more speakers play in sync.
struct AlignRow: View {
    static let id = "align"

    let model: KodoModel
    @Binding var highlight: String?

    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.badge.mic")
                .font(.system(size: Design.symbolFontSize, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: Design.symbolSize, height: Design.symbolSize)
                .accessibilityHidden(true)
            if let progress = model.alignment.calibration {
                VStack(alignment: .leading, spacing: 3) {
                    Text(progress.output.isEmpty ? "Getting ready…" : "Listening to \(progress.output)…")
                        .lineLimit(1)
                        .truncationMode(.middle)
                    ProgressView(value: progress.fraction)
                        .controlSize(.mini)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Cancel", action: cancel)
                    .controlSize(.small)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Align Speakers")
                    if let problem = model.problems.problem(about: .align)?.message {
                        Text(problem)
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        TimelineView(.everyMinute) { _ in
                            Text(note)
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                if offersMicrophoneSettings {
                    Button("Open Settings", action: openMicrophoneSettings)
                        .controlSize(.small)
                }
            }
        }
        .panelRow(Self.id, highlight: $highlight)
        .onTapGesture(perform: model.alignment.calibrateOrCancel)
        .help("Times each speaker with a short chirp and your Mac's microphone, then listens to the music every 10 minutes to keep them in step")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.alignment.calibrateOrCancel() }
        .accessibilityActions {
            if model.alignment.isCalibrating {
                Button("Cancel", action: cancel)
            }
            if offersMicrophoneSettings {
                Button("Open Settings", action: openMicrophoneSettings)
            }
        }
    }

    private var offersMicrophoneSettings: Bool {
        model.problems.problem(about: .align)?.fix == .openMicrophoneSettings
    }

    private var note: String {
        if model.rooms.needsCalibration {
            return "Plays a short chirp on each to time them"
        }
        let calibratedAt = model.rooms.alignment?.calibratedAt
        if let check = model.alignment.lastSyncCheck, check.speakers == model.rooms.playingSet, check.date > calibratedAt ?? .distantPast {
            return "Kept in sync \(check.date.formatted(.relative(presentation: .named)))"
        }
        guard let date = calibratedAt else {
            return "Aligned"
        }
        return "Aligned \(date.formatted(.relative(presentation: .named)))"
    }

    private func cancel() {
        model.alignment.cancelCalibration()
    }

    private func openMicrophoneSettings() {
        openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
    }
}
