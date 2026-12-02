//
//  IslandBackgroundIntent.swift
//  NetPulse
//
//  «Остров в фоне» для Команд (Shortcuts), Siri и кнопки Action Button: одно нажатие включает остров на нужное
//  время, не открывая приложение. Для каждого варианта (15 минут, 30 минут, 1, 2, 5, 7 и 8 часов) есть готовая команда:
//  в настройках iPhone «Action Button» → «Команда» выберите, например, «Остров на 5 часов». Отдельная команда
//  останавливает сеанс. Нужен iOS 26 и новее; остров входит в подписку PRO.
//

import AppIntents
import Foundation
import UIKit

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

/// Чем кончилась попытка включить «Остров в фоне» командой
enum IslandBackgroundLaunchResult: Equatable {
    /// Сеанс идёт
    case started
    /// Остров входит в подписку PRO
    case needsPro
    /// Нет iOS 26 (или симулятор): системной фоновой задачи нет
    case notSupported
    /// Live Activities выключены в настройках iPhone
    case islandDisabled
    /// Без открытия приложения не вышло: острова ещё нет (создать его можно только при открытом приложении) или система
    /// не дала задачу свёрнутому приложению
    case needsForeground
    /// Приложение открыто, но система не дала задачу
    case failed
}

/// Запуск «Остров в фоне» из команды. Приложение при этом не открывается: остров подключается к уже живой активности,
/// система получает запрос на фоновую задачу, и цикл обновления идёт в свёрнутом приложении.
@MainActor
enum IslandBackgroundLauncher {
    static func start(seconds: Int) -> IslandBackgroundLaunchResult {
        let result = attempt(seconds: seconds)
        IslandDiagnostics.shared.log(
            "Команда «Остров в фоне» на \(IslandBackgroundSession.durationLabel(seconds: seconds)): \(result)",
            result == .started ? .info : .warning
        )
        return result
    }

    private static func attempt(seconds: Int) -> IslandBackgroundLaunchResult {
        let host = IslandBackgroundHost.shared
        guard IslandBackgroundHost.isAvailable else { return .notSupported }
        // Сеанс на это же время уже идёт (например, система открыла приложение и вызвала команду повторно)
        if let session = host.session, session.totalSeconds == seconds { return .started }
        guard ProStore.shared.isPro else { return .needsPro }
        guard ActivityManager.shared.areActivitiesEnabled else { return .islandDisabled }

        let inForeground = UIApplication.shared.applicationState == .active
        let islandReady = NetworkMonitorViewModel.shared.prepareIslandForBackgroundSession()
        guard islandReady else { return inForeground ? .islandDisabled : .needsForeground }
        guard host.start(durationSeconds: seconds) else { return inForeground ? .failed : .needsForeground }
        return .started
    }
}

/// Включает остров на выбранное время и не открывает приложение. Если без открытия не вышло (острова ещё нет или система
/// не дала задачу свёрнутому приложению), просит открыть KAP: тогда остров создаётся и сеанс включается.
struct StartIslandBackgroundIntent: AppIntent, ForegroundContinuableIntent {
    static let title: LocalizedStringResource = "Остров в фоне"
    static let description = IntentDescription("Включает остров на выбранное время, не открывая приложение: скорость в острове обновляется, даже когда KAP свёрнут. Нужен iOS 26 и подписка PRO.")
    static let openAppWhenRun: Bool = false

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
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let seconds = duration.seconds
        var result = IslandBackgroundLauncher.start(seconds: seconds)
        if result == .needsForeground {
            // Запасной вариант: просьба остаётся на случай, если система просто откроет приложение
            IslandBackgroundRequest.request(seconds: seconds)
            try await requestToContinueInForeground("Чтобы включить остров, нужно открыть KAP.")
            result = IslandBackgroundLauncher.start(seconds: seconds)
        }
        switch result {
        case .started:
            return .result(dialog: "Остров включён на \(IslandBackgroundSession.durationLabel(seconds: seconds)).")
        case .needsPro:
            return .result(dialog: "Остров входит в подписку PRO. Оформить её можно в KAP.")
        case .notSupported:
            return .result(dialog: "Для этого нужен iPhone с iOS 26 или новее.")
        case .islandDisabled:
            return .result(dialog: "Live Activities выключены в настройках iPhone, остров не покажется.")
        case .needsForeground, .failed:
            return .result(dialog: "Не удалось включить остров. Откройте KAP и включите «Остров в фоне» в настройках.")
        }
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
