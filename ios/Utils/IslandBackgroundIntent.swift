//
//  IslandBackgroundIntent.swift
//  NetPulse
//
//  «Остров в фоне» для Команд (Shortcuts), Siri и кнопки Action Button: одно нажатие открывает KAP и сразу включает
//  остров на нужное время. Для каждого варианта (15 минут, 30 минут, 1, 2, 5, 7 и 8 часов) есть готовая команда:
//  в настройках iPhone «Action Button» → «Команда» выберите, например, «Остров на 5 часов». Отдельная команда
//  останавливает сеанс. Нужен iOS 26 и новее; остров входит в подписку PRO.
//

import AppIntents
import Foundation

/// На сколько включить остров: те же варианты, что в настройках приложения
enum IslandBackgroundDuration: String, AppEnum, CaseIterable {
    case minutes15
    case minutes30
    case hours1
    case hours2
    case hours5
    case hours7
    case hours8

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Время работы острова"

    static let caseDisplayRepresentations: [IslandBackgroundDuration: DisplayRepresentation] = [
        .minutes15: "15 минут",
        .minutes30: "30 минут",
        .hours1: "1 час",
        .hours2: "2 часа",
        .hours5: "5 часов",
        .hours7: "7 часов",
        .hours8: "8 часов"
    ]

    var seconds: Int {
        switch self {
        case .minutes15: return 900
        case .minutes30: return 1800
        case .hours1: return 3600
        case .hours2: return 7200
        case .hours5: return 18_000
        case .hours7: return 25_200
        case .hours8: return 28_800
        }
    }
}

/// Просьба включить «Остров в фоне» после открытия приложения. Команда только оставляет отметку, а сеанс запускает
/// само приложение, когда окажется на экране: системная фоновая задача запрашивается только у открытого приложения.
enum IslandBackgroundRequest {
    static let key = "netpulse_pending_island_background"
    /// Отметка живёт столько секунд: забытая просьба не должна включить остров через час
    static let lifetime: TimeInterval = 60

    static func request(seconds: Int, defaults: UserDefaults = .standard, now: Date = Date()) {
        defaults.set(["at": now.timeIntervalSince1970, "seconds": seconds], forKey: key)
    }

    /// Забирает просьбу, если она свежая. Возвращает длительность сеанса в секундах или `nil`, если просьбы нет.
    static func consume(defaults: UserDefaults = .standard, now: Date = Date()) -> Int? {
        let stored = defaults.dictionary(forKey: key)
        defaults.removeObject(forKey: key)
        guard let at = stored?["at"] as? Double,
              let seconds = stored?["seconds"] as? Int,
              seconds > 0,
              now.timeIntervalSince1970 - at < lifetime else { return nil }
        return seconds
    }
}

/// Включает остров на выбранное время: открывает KAP, остальное делает приложение
struct StartIslandBackgroundIntent: AppIntent {
    static let title: LocalizedStringResource = "Остров в фоне"
    static let description = IntentDescription("Открывает KAP и включает остров на выбранное время: скорость в острове обновляется, даже когда приложение свёрнуто. Нужен iOS 26 и подписка PRO.")
    static let openAppWhenRun: Bool = true

    /// Без значения по умолчанию: когда команду запускают без выбора времени (пункт меню Action Button, Siri, Spotlight),
    /// система сама спрашивает «Сколько держать?» и показывает список вариантов. Готовые команды на конкретное время
    /// (см. `NetPulseShortcuts`) передают значение сами и ничего не спрашивают.
    @Parameter(title: "Сколько держать")
    var duration: IslandBackgroundDuration

    static var parameterSummary: some ParameterSummary {
        Summary("Остров в фоне на \(\.$duration)")
    }

    init() {}

    init(duration: IslandBackgroundDuration) {
        self.duration = duration
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        IslandBackgroundRequest.request(seconds: duration.seconds)
        return .result()
    }
}

/// Останавливает «Остров в фоне»
struct StopIslandBackgroundIntent: AppIntent {
    static let title: LocalizedStringResource = "Остановить остров в фоне"
    static let description = IntentDescription("Выключает «Остров в фоне», включённый на время.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let host = IslandBackgroundHost.shared
        guard host.session != nil else {
            return .result(dialog: "«Остров в фоне» сейчас не включён.")
        }
        host.stop(note: "Остановлено командой")
        return .result(dialog: "«Остров в фоне» остановлен.")
    }
}
