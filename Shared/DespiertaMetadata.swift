import AlarmKit
import Foundation

/// Metadatos que viajan con la alarma del sistema. Este archivo se compila
/// en la app Y en la extensión de widget: ambos deben usar exactamente el
/// mismo tipo para que la Live Activity se empareje con la alarma.
nonisolated struct DespiertaMetadata: AlarmMetadata {
    var alarmID: String
    var label: String
    var songName: String
}
