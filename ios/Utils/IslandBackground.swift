//
//  IslandBackground.swift
//  NetPulse
//
//  «Остров в фоне» (iOS 26 и новее): пользователь сам включает работу острова на выбранное время (от 15 минут
//  до 8 часов). Пока сеанс идёт, iOS не усыпляет свёрнутое приложение: оно каждую секунду читает
//  счётчики сети и обновляет остров, поэтому скорость в нём живая, как у открытого приложения.
//
//  Это системная фоновая задача, запущенная пользователем (BGContinuedProcessingTask), тот же механизм, что у теста
//  стабильности: система показывает свой индикатор с ходом сеанса и кнопкой «Остановить». Никаких приёмов удержания
//  процесса (тихого аудио, фиктивной геолокации) здесь нет. Замер идёт по счётчикам ядра и не тратит трафик.
//  До iOS 26 такого механизма нет: остров обновляется, пока приложение открыто или идёт запись маршрута.
//

import Foundation
import BackgroundTasks
import Observation

// MARK: - Сеанс (чистая логика)

/// Сеанс «Остров в фоне»: когда начался и сколько длится. Время считается от метки старта, поэтому тестируется
/// без системной задачи.
public struct IslandBackgroundSession: Equatable, Sendable {
    /// Варианты длительности в секундах: 15 минут, 30 минут, 1, 2, 5, 7 и 8 часов. Дольше 8 часов нельзя: столько
    /// iOS разрешает показывать Live Activity (остров), потом она заканчивается сама.
    public static let durationOptions: [Int] = [900, 1800, 3600, 7200, 18_000, 25_200, 28_800]
    public static let defaultDuration = 1800

    public let startedAt: Date
    public let totalSeconds: Int

    public init(startedAt: Date, totalSeconds: Int) {
        self.startedAt = startedAt
        self.totalSeconds = max(1, totalSeconds)
    }

    public var endsAt: Date {
        startedAt.addingTimeInterval(TimeInterval(totalSeconds))
    }

    /// Сколько секунд сеанса прошло (от 0 до длительности)
    public func completedSeconds(now: Date) -> Int {
        min(max(Int(now.timeIntervalSince(startedAt)), 0), totalSeconds)
    }

    public func remainingSeconds(now: Date) -> Int {
        totalSeconds - completedSeconds(now: now)
    }

    public func isFinished(now: Date) -> Bool {
        remainingSeconds(now: now) <= 0
    }

    /// «Осталось»: «5 мин», «1 ч», «1 ч 5 мин»; неполная минута считается за целую
    public func remainingText(now: Date) -> String {
        let minutes = max(1, (remainingSeconds(now: now) + 59) / 60)
        guard minutes >= 60 else { return "\(minutes) мин" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) ч" : "\(hours) ч \(rest) мин"
    }

    /// Подпись варианта длительности: «15 мин», «1 ч»
    public static func durationLabel(seconds: Int) -> String {
        seconds % 3600 == 0 ? "\(seconds / 3600) ч" : "\(seconds / 60) мин"
    }
}

// MARK: - Системная задача

@MainActor
@Observable
public final class IslandBackgroundHost {
    public static let shared = IslandBackgroundHost()

    /// Идентификатор задачи: он же записан в `BGTaskSchedulerPermittedIdentifiers` в Info.plist
    public nonisolated static let taskIdentifier = "com.samvel.netpulse.island"

    private static let taskTitle = "Остров KAP в фоне"

    /// Сеанс запрошен пользователем (система могла ещё не подтвердить)
    public private(set) var session: IslandBackgroundSession?
    /// Система приняла задачу, приложение можно сворачивать
    public private(set) var isActive = false
    /// Чем закончился прошлый сеанс (показывается в настройках)
    public private(set) var lastEndNote: String?

    @ObservationIgnored private var attachedBox: AnyObject?
    @ObservationIgnored private var ticker: Task<Void, Never>?

    private init() {}

    /// Есть ли на этом устройстве системная фоновая задача (нужен iOS 26+, в симуляторе её нет)
    public nonisolated static var isAvailable: Bool {
        guard #available(iOS 26.0, *) else { return false }
        return !ContinuedProcessingHost.isSimulator
    }

    /// При запуске приложения: регистрирует обработчик. Без регистрации запрос задачи завершил бы приложение аварийно.
    public nonisolated static func register() {
        guard #available(iOS 26.0, *) else { return }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let continued = task as? BGContinuedProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let box = ContinuedTaskBox(continued)
            Task { @MainActor in
                IslandBackgroundHost.shared.attach(box)
            }
        }
    }

    // MARK: - Управление

    /// Включает «Остров в фоне» на выбранное время. Вызывать только по нажатию пользователя при открытом приложении.
    @discardableResult
    public func start(durationSeconds: Int, now: Date = Date()) -> Bool {
        guard Self.isAvailable, #available(iOS 26.0, *) else {
            lastEndNote = "Нужен iPhone с iOS 26 или новее"
            return false
        }
        // Прежний сеанс (если был) заканчивается, начинается новый
        stop(note: nil)

        let request = BGContinuedProcessingTaskRequest(
            identifier: Self.taskIdentifier,
            title: Self.taskTitle,
            subtitle: "Скорость в острове обновляется"
        )
        // Не вставать в очередь: если система не может начать задачу сейчас, пользователь сразу видит отказ
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            IslandDiagnostics.shared.log(
                "Остров в фоне: система не дала фоновую задачу (\(error.localizedDescription))",
                .warning
            )
            lastEndNote = "Система не дала включить фоновую работу. Попробуйте ещё раз при открытом приложении"
            return false
        }

        session = IslandBackgroundSession(startedAt: now, totalSeconds: durationSeconds)
        lastEndNote = nil
        startTicker()
        IslandDiagnostics.shared.log(
            "Остров в фоне: запрошено на \(IslandBackgroundSession.durationLabel(seconds: durationSeconds))",
            .info
        )
        return true
    }

    /// Останавливает сеанс (кнопка «Остановить», время вышло или нужно начать новый)
    public func stop(note: String? = "Остановлено вами") {
        ticker?.cancel()
        ticker = nil
        let stored = attachedBox
        attachedBox = nil
        let hadSession = session != nil
        session = nil
        isActive = false
        if hadSession, let note {
            lastEndNote = note
            IslandDiagnostics.shared.log("Остров в фоне: \(note.lowercased())", .info)
        }
        guard #available(iOS 26.0, *), let box = stored as? ContinuedTaskBox else { return }
        box.complete(success: true)
    }

    // MARK: - События системы

    /// Система запустила задачу: сообщаем ей объём работы и подключаем обработчик отмены
    @available(iOS 26.0, *)
    private func attach(_ box: ContinuedTaskBox) {
        let now = Date()
        // Сеанс уже остановлен или кончился, пока система собиралась: задача не нужна
        guard let session, !session.isFinished(now: now) else {
            box.complete(success: true)
            return
        }
        attachedBox = box
        isActive = true

        let task = box.task
        task.progress.totalUnitCount = Int64(session.totalSeconds)
        task.progress.completedUnitCount = Int64(session.completedSeconds(now: now))
        task.updateTitle(Self.taskTitle, subtitle: "Осталось \(session.remainingText(now: now))")
        task.expirationHandler = {
            Task { @MainActor in
                IslandBackgroundHost.shared.systemEndedTask()
            }
        }
        IslandDiagnostics.shared.log("Остров в фоне: система приняла задачу, приложение можно свернуть", .info)
    }

    /// Задачу прекратила система или пользователь из системного окна
    private func systemEndedTask() {
        guard session != nil else { return }
        ticker?.cancel()
        ticker = nil
        let stored = attachedBox
        attachedBox = nil
        session = nil
        isActive = false
        lastEndNote = "Система остановила фоновую работу"
        IslandDiagnostics.shared.log("Остров в фоне: системная фоновая задача прекращена", .warning)
        if #available(iOS 26.0, *), let box = stored as? ContinuedTaskBox {
            box.complete(success: false)
        }
    }

    // MARK: - Ход сеанса

    /// Раз в несколько секунд сообщает системе, сколько сеанса прошло (без этого система считает задачу зависшей),
    /// и заканчивает сеанс, когда время вышло
    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self else { return }
                self.tick(now: Date())
            }
        }
    }

    private func tick(now: Date) {
        guard let session else { return }
        if session.isFinished(now: now) {
            stop(note: "Время вышло")
            return
        }
        guard #available(iOS 26.0, *), let box = attachedBox as? ContinuedTaskBox else { return }
        box.task.progress.completedUnitCount = Int64(session.completedSeconds(now: now))
        box.task.updateTitle(Self.taskTitle, subtitle: "Осталось \(session.remainingText(now: now))")
    }
}
