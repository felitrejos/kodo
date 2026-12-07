import CoreAudio
import SwiftUI

/// The Mac's mic: its name and who's using it, a menu of every input to switch to, and a
/// button to mute it.
struct MicRow: View {
    let model: KodoModel
    let input: AudioDevice
    @Binding var highlight: String?

    static let id = "mic"

    private var microphone: Microphone {
        model.microphone
    }

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                Picker("Microphone", selection: Binding(get: { model.devices.defaultInputID }, set: choose)) {
                    ForEach(model.devices.inputs) { choice in
                        Text(choice.name).tag(Optional(choice.id))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 10) {
                    SpeakerSymbol(symbol: microphone.isSilent ? "mic.slash.fill" : "mic.fill", isActive: isListening)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(input.name)
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(isMuteUnavailable ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            Button(microphone.isMuted ? "Unmute" : "Mute", action: microphone.toggleMute)
                .controlSize(.small)
                .disabled(!microphone.canToggleMute)
                .help(microphone.canToggleMute ? "" : "\(input.name) has no mute switch")
        }
        .panelRow(Self.id, highlight: $highlight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(input.name), \(use)")
        .accessibilityValue(microphone.isSilent ? "Muted" : isMuteUnavailable ? "Live, can't be muted" : "Live")
        .accessibilityAction { microphone.toggleMute() }
        .accessibilityActions {
            if microphone.canToggleMute {
                Button(microphone.isMuted ? "Unmute" : "Mute", action: microphone.toggleMute)
            }
            ForEach(model.devices.inputs.filter { $0 != input }) { other in
                Button("Use \(other.name)") { microphone.choose(other) }
            }
        }
    }

    private var isListening: Bool {
        !microphone.isSilent && !model.mixer.recordingApps.isEmpty
    }

    /// You asked for mute, but the mic is live: it has no mute switch, or muting it failed.
    private var isMuteUnavailable: Bool {
        microphone.isMuted && !microphone.isSilent
    }

    private var use: String {
        let users = model.mixer.recordingApps.map(\.name)
        return users.isEmpty ? "not in use" : "in use by \(users.formatted())"
    }

    /// Like "Muted · in use by Zoom and FaceTime".
    private var detail: String {
        if microphone.isSilent {
            return "Muted · \(use)"
        }
        if isMuteUnavailable {
            return "Can't be muted · \(use)"
        }
        return use.prefix(1).uppercased() + use.dropFirst()
    }

    private func choose(_ id: AudioObjectID?) {
        if let choice = model.devices.inputs.first(where: { $0.id == id }) {
            microphone.choose(choice)
        }
    }
}
