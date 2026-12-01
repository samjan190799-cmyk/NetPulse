//
//  NetPulseControlWidget.swift
//  NetPulseWidgets
//
//  Кнопка «Проверить связь» для Пункта управления (iOS 18+): одно касание, как у фонарика. Приложение не
//  открывается: проверка занимает пару секунд. Итог виден на самой кнопке: значок окрашивается по вердикту
//  (зелёный, жёлтый, оранжевый, красный), а в подписи стоит вердикт и пинг. Эту же кнопку можно назначить на
//  Action Button в настройках iPhone.
//
//  Значок — силуэт логотипа приложения (набор KapGlyph в каталоге ресурсов расширения), а не значок Wi-Fi:
//  рядом в Пункте управления стоит кнопка Wi-Fi, и их легко перепутать.
//

import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct NetPulseCheckControl: ControlWidget {
    static let kind = QuickCheckService.controlKind

    /// Читает итог последней проверки из общего снимка (его пишет и приложение, и сама кнопка)
    struct Provider: ControlValueProvider {
        var previewValue: QuickCheckControlState {
            QuickCheckControlState(verdict: nil, pingMs: nil)
        }

        func currentValue() async throws -> QuickCheckControlState {
            QuickCheckTrace.record("кнопка: состояние запрошено системой")
            let snapshot = WidgetDataManager.shared.loadLatestSnapshot()
            return QuickCheckControlState.make(
                pingMs: snapshot.pingMs,
                lossPercent: snapshot.lossPercent,
                lastUpdated: snapshot.lastUpdated
            )
        }
    }

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: Provider()) { state in
            ControlWidgetButton(action: ControlCheckConnectionIntent()) {
                Label(state.label, image: "KapGlyph")
            }
            .tint(Self.tint(for: state.verdict))
        }
        .displayName("Проверить связь")
        .description("Проверяет интернет за пару секунд, не открывая приложение. Цвет значка показывает итог.")
    }

    /// Цвет значка по вердикту; без вердикта — обычный цвет системы
    private static func tint(for verdict: QuickCheckVerdict?) -> Color? {
        switch verdict {
        case .excellent: return .green
        case .good: return .yellow
        case .poor: return .orange
        case .offline: return .red
        case nil: return nil
        }
    }
}
