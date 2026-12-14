import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

/// Live Activity de la alarma: pantalla de bloqueo, Dynamic Island y StandBy
/// mientras la alarma está pospuesta (cuenta atrás) o pausada. Cuando suena,
/// la interfaz prominente con Apagar/Posponer la pone el sistema.
struct DespiertaWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<DespiertaMetadata>.self) { context in
            LockScreenView(context: context)
                .padding(16)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.metadata?.label ?? "Despierta",
                          systemImage: "alarm.fill")
                        .font(.caption.bold()).foregroundStyle(.red).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(stateText(context.state))
                        .font(.caption.bold()).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ControlsView(context: context)
                }
            } compactLeading: {
                Image(systemName: "alarm.fill").foregroundStyle(.red)
            } compactTrailing: {
                Text(stateText(context.state)).font(.caption2.bold())
            } minimal: {
                Image(systemName: "alarm.fill").foregroundStyle(.red)
            }
        }
    }
}

private func stateText(_ state: AlarmPresentationState) -> String {
    switch state.mode {
    case .alert: return "¡Sonando!"
    case .countdown: return "Pospuesta"
    case .paused: return "En pausa"
    @unknown default: return "Despierta"
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<AlarmAttributes<DespiertaMetadata>>
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "alarm.fill").foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.metadata?.label ?? "¡A despertarse!")
                        .font(.headline).foregroundStyle(.white).lineLimit(1)
                    Text("♪ \(context.attributes.metadata?.songName ?? "") · \(stateText(context.state))")
                        .font(.footnote).foregroundStyle(.gray).lineLimit(1)
                }
                Spacer()
            }
            ControlsView(context: context)
        }
    }
}

private struct ControlsView: View {
    let context: ActivityViewContext<AlarmAttributes<DespiertaMetadata>>
    var body: some View {
        let id = UUID(uuidString: context.attributes.metadata?.alarmID ?? "") ?? UUID()
        HStack(spacing: 12) {
            switch context.state.mode {
            case .countdown:
                Button(intent: PauseDespiertaIntent(alarmID: id)) {
                    Label("Pausar", systemImage: "pause.fill")
                }
                Button(intent: StopDespiertaIntent(alarmID: id)) {
                    Label("Apagar", systemImage: "stop.fill")
                }
                .tint(.red)
            case .paused:
                Button(intent: ResumeDespiertaIntent(alarmID: id)) {
                    Label("Seguir", systemImage: "play.fill")
                }
                Button(intent: StopDespiertaIntent(alarmID: id)) {
                    Label("Apagar", systemImage: "stop.fill")
                }
                .tint(.red)
            default:
                Text("Apaga o pospón desde la alerta de la alarma.")
                    .font(.footnote).foregroundStyle(.gray)
            }
        }
        .buttonStyle(.borderedProminent)
        .font(.subheadline.bold())
    }
}

@main
struct DespiertaWidgetBundle: WidgetBundle {
    var body: some Widget {
        DespiertaWidget()
    }
}
