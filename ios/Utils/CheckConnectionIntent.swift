//
//  CheckConnectionIntent.swift
//  NetPulse
//
//  «Проверить связь» без открытия приложения: Siri, Команды, кнопка Action Button, кнопка в Пункте управления
//  и кнопка «Проверить» в виджетах. Проверка занимает пару секунд, итог записывается в общий журнал и в снимок
//  для виджетов. Файл входит и в приложение, и в расширение виджетов, поэтому intent работает там, где его запустила
//  система.
//

import AppIntents
import Foundation
import UserNotifications
import WidgetKit

/// Короткий замер скорости: вынесен в протокол, чтобы тесты подставляли готовые цифры вместо настоящей сети
protocol QuickSpeedMeasuring: Sendable {
    func measure() async -> (downloadMbps: Double, uploadMbps: Double)
}

struct EngineQuickSpeedMeter: QuickSpeedMeasuring {
    func measure() async -> (downloadMbps: Double, uploadMbps: Double) {
        await SpeedtestEngine.shared.measureQuickSpeed()
    }
}

/// Сама проверка с записью итога: общая для всех способов запуска
enum QuickCheckService {
    /// Идентификатор кнопки в Пункте управления (общий для расширения виджетов и приложения)
    static let controlKind = "com.samvel.netpulse.control.check"

    /// Просит систему перерисовать кнопку в Пункте управления: цвет значка и подпись берутся из последней проверки
    static func reloadControl() {
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadControls(ofKind: controlKind)
        }
    }

    /// Снимок виджета после проверки: пинг, потери, тип сети и узлы берутся из проверки. Скорость берётся из
    /// свежего замера (`speed`), а если замера не было, остаётся прежней; трафик и остальное тоже прежние
    /// (их знает только приложение).
    static func merged(
        _ result: QuickCheckResult,
        into old: NetPulseWidgetData,
        speed: (downloadMbps: Double, uploadMbps: Double)? = nil
    ) -> NetPulseWidgetData {
        let hasOldData = old.lastUpdated != .distantPast
        // Пустой замер (ничего не скачано) не затирает прежнюю скорость нулём
        let freshSpeed: (downloadMbps: Double, uploadMbps: Double)? = (speed?.downloadMbps ?? 0) > 0 ? speed : nil
        return NetPulseWidgetData(
            downloadSpeedMbps: freshSpeed?.downloadMbps ?? old.downloadSpeedMbps,
            uploadSpeedMbps: freshSpeed?.uploadMbps ?? old.uploadSpeedMbps,
            pingMs: result.medianMs,
            jitterMs: nil,
            lossPercent: result.lossPercent,
            ispName: hasOldData ? old.ispName : result.connection,
            connectionType: result.connection,
            todayTrafficBytes: old.todayTrafficBytes,
            budgetTotalBytes: old.budgetTotalBytes,
            budgetUsedBytes: old.budgetUsedBytes,
            healthScore: result.verdict.healthScore,
            dnsHosts: result.probes.map {
                WidgetDNSHost(name: $0.host.name, address: $0.host.host, latencyMs: $0.latencyMs, isOK: $0.latencyMs != nil)
            },
            lastUpdated: result.time
        )
    }

    /// Проверяет связь, записывает итог в журнал и в снимок виджета и пересчитывает утреннюю сводку.
    /// `reloadWidgets: false` — для вызова из самого виджета: перезагрузка внутри обновления виджета зациклилась бы.
    /// `measureSpeed: true` — после проверки связи ещё и коротко замерить скорость (кнопка «Обновить» в виджете).
    /// Замер качает десятки мегабайт, поэтому идёт только по обычному Wi-Fi или кабелю: по мобильной сети, раздаче
    /// с другого телефона и в режиме экономии данных прежняя скорость остаётся на экране без обновления.
    @discardableResult
    static func runAndRecord(
        reloadWidgets: Bool = true,
        measureSpeed: Bool = false,
        connector: any QuickCheckConnecting = TCPQuickCheckConnector(),
        speedMeter: any QuickSpeedMeasuring = EngineQuickSpeedMeter(),
        path: QuickCheckPathInfo? = nil,
        now: Date = Date()
    ) async -> QuickCheckResult {
        let result = await QuickCheck.run(connector: connector, now: now)
        QuickCheckLog.shared.append(result.sample)
        var speed: (downloadMbps: Double, uploadMbps: Double)?
        if measureSpeed {
            if result.reached == 0 {
                QuickCheckTrace.record("скорость: пропущена, связи нет")
            } else {
                let info: QuickCheckPathInfo
                if let path {
                    info = path
                } else {
                    info = await QuickCheckNetwork.currentInfo()
                }
                if info.allowsSpeedTest {
                    speed = await speedMeter.measure()
                    QuickCheckTrace.record("скорость: ↓ \(speed?.downloadMbps ?? 0) ↑ \(speed?.uploadMbps ?? 0) Мбит/с")
                } else {
                    QuickCheckTrace.record("скорость: пропущена, \(info.label), экономия трафика")
                }
            }
        }
        let snapshot = merged(result, into: WidgetDataManager.shared.loadLatestSnapshot(), speed: speed)
        WidgetDataManager.shared.saveSnapshot(snapshot, reloadTimelines: reloadWidgets)
        // Итог уже записан: кнопка в Пункте управления сразу показывает его цветом и подписью
        if reloadWidgets { reloadControl() }
        await MorningSummaryScheduler.reschedule(now: now)
        return result
    }

    /// Уведомление с итогом: нужно кнопке в Пункте управления, у которой нет места для ответа.
    /// Приходит только если уведомления уже разрешены (разрешение просит экран «Настройки»).
    static func postResult(_ result: QuickCheckResult) async {
        guard await SystemNotificationScheduler().isAuthorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = result.notificationTitle
        content.body = result.notificationBody
        content.sound = nil
        // Человек сам нажал кнопку и ждёт ответа: баннер, а не тихая запись в списке уведомлений
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: "netpulse.check.result", content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

/// Для Siri, Команд и Action Button: проверяет и отвечает фразой
struct CheckConnectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Проверить связь"
    static let description = IntentDescription("Быстро проверяет интернет за пару секунд, не открывая приложение.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        QuickCheckTrace.record("Siri/Команды: запущена")
        let result = await QuickCheckService.runAndRecord()
        QuickCheckTrace.record("Siri/Команды: \(result.verdict.title)")
        return .result(dialog: "\(result.spokenText)")
    }
}

/// Кнопка в Пункте управления: ответ виден на самой кнопке (цвет значка и подпись), плюс баннер, если уведомления разрешены
struct ControlCheckConnectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Проверить связь"
    static let description = IntentDescription("Проверяет интернет и присылает итог уведомлением.")
    static let openAppWhenRun: Bool = false
    static let isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        QuickCheckTrace.record("кнопка: нажата")
        let started = Date()
        let result = await QuickCheckService.runAndRecord()
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        QuickCheckTrace.record("кнопка: проверка готова: \(result.verdict.title), узлов \(result.reached) из \(result.total), \(ms) мс")
        await QuickCheckService.postResult(result)
        QuickCheckTrace.record("кнопка: готово")
        return .result()
    }
}

/// Кнопка «Проверить» в виджете: ответ видно прямо в виджете, который перерисовывается
struct WidgetCheckConnectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Проверить связь"
    static let description = IntentDescription("Обновляет данные виджета: связь, потери и скорость.")
    static let openAppWhenRun: Bool = false
    static let isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        QuickCheckTrace.record("кнопка в виджете: нажата")
        // «Обновить» в виджете обновляет всё: связь, потери, узлы и скорость
        let result = await QuickCheckService.runAndRecord(measureSpeed: true)
        QuickCheckTrace.record("кнопка в виджете: \(result.verdict.title)")
        return .result()
    }
}
