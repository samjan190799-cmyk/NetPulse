//
//  SettingsView.swift
//  NetPulse
//
//  Created for iOS (Swift 6.0+ / SwiftUI) - 2026.
//

import SwiftUI

/// Экран настроек приложения NetPulse 2026
@MainActor
public struct SettingsView: View {
    @Bindable var viewModel: NetworkMonitorViewModel

    @State private var newHostName: String = ""
    @State private var newHostAddress: String = ""
    @State private var newHostPort: String = "443"
    @State private var showResetTrafficAlert: Bool = false
    @State private var showIslandDiagnostics: Bool = false
    @State private var addHostError: String?
    /// Зоны покрытия на карте (тот же ключ, что у главного экрана)
    @AppStorage("netpulse_map_zones") private var zonesOn = true
    /// Режим экономии заряда (читают циклы приложения: PowerProfile)
    @AppStorage(PowerSaver.defaultsKey) private var powerSaver = false
    /// Оповещения PRO: выбор пользователя и отказ iOS в разрешении
    @State private var alertsEnabled: Bool = AlertNotifier.shared.isEnabled
    @State private var morningSummaryOn: Bool = MorningSummarySettings.shared.isEnabled
    @State private var morningSummaryDenied = false
    /// Сколько держать остров живым в фоне («Остров в фоне»), секунды
    @State private var islandBackgroundSeconds = IslandBackgroundSession.defaultDuration
    @State private var quickCheckTrace: [String] = []
    @State private var morningSummaryTime: Date = {
        let settings = MorningSummarySettings.shared
        return Calendar.current.date(bySettingHour: settings.hour, minute: settings.minute, second: 0, of: Date()) ?? Date()
    }()
    @State private var alertsDenied: Bool = false
    #if DEBUG || NETPULSE_TESTER
    /// Зеркало тестового выключателя PRO: чтобы переключатель сразу отражал выбор
    @State private var testOverride: ProTestOverride = ProStore.shared.testOverride
    /// Счётчик кадров и нагрузки поверх приложения (тот же ключ читает ContentView)
    @AppStorage("netpulse_perf_overlay") private var perfOverlayEnabled = false
    #endif

    /// Версия и сборка из Info.plist (раньше выводилась выдуманная «2.2.0 (Build 2026.08)»)
    private var appVersionText: String {
        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "—"
        let build = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "—"
        return "\(version) (\(build))"
    }

    /// Подсказка под островом: он в фоне обновляется только пока приложение остаётся активным из-за записи маршрута
    private var islandRecordingNote: String {
        let recorder = RouteRecorder.shared
        if !recorder.recordsInBackground {
            return "Свёрнутое приложение обновляет остров, только если включена фоновая запись маршрута («Записывать маршрут в фоне» в разделе «Запись маршрута») или кнопка «Остров в фоне» выше."
        }
        return recorder.isActive
            ? "Идёт запись маршрута: приложение активно и в фоне, остров обновляется"
            : "Свёрнутое приложение обновляет остров, пока на главном экране идёт запись маршрута («Записать маршрут») или включён «Остров в фоне»."
    }

    /// «Остров в фоне»: пользователь сам включает работу острова в свёрнутом приложении на выбранное время.
    /// Система показывает свой индикатор с кнопкой «Остановить». Нужен iOS 26 и новее.
    @ViewBuilder
    private var islandBackgroundRow: some View {
        let host = IslandBackgroundHost.shared
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "bolt.horizontal.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(NPTheme.accentPrimary)
                Text("Остров в фоне")
                    .font(.system(size: 14, weight: .semibold))
            }

            if !IslandBackgroundHost.isAvailable {
                Text("Нужен iPhone с iOS 26 или новее. На других версиях остров обновляется, пока приложение открыто или идёт запись маршрута.")
                    .font(.system(size: 12))
                    .foregroundStyle(NPTheme.textSecondary)
            } else if let session = host.session {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(host.isActive
                         ? "Идёт: осталось \(session.remainingText(now: context.date)), до \(session.endsAt.formatted(date: .omitted, time: .shortened)). Приложение можно свернуть: остров обновляется каждую секунду."
                         : "Просим систему разрешить работу в фоне…")
                        .font(.system(size: 12))
                        .foregroundStyle(NPTheme.textSecondary)
                }
                Button("Остановить") {
                    HapticManager.shared.impactMedium()
                    host.stop()
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(NPTheme.accentPrimary)
                .accessibilityIdentifier("islandBackgroundStopButton")
            } else {
                Text("Свёрнутое приложение обычно засыпает, и остров замирает. Включите на нужное время: остров будет показывать живую скорость, пока вы пользуетесь другими приложениями. Трафик не тратится. Чем дольше сеанс, тем больше уходит заряда; дольше 8 часов нельзя, столько iOS разрешает держать остров. iOS может остановить сеанс раньше (низкий заряд, перегрев).")
                    .font(.system(size: 12))
                    .foregroundStyle(NPTheme.textSecondary)
                Picker("Сколько держать", selection: $islandBackgroundSeconds) {
                    ForEach(IslandBackgroundSession.durationOptions, id: \.self) { seconds in
                        Text(IslandBackgroundSession.durationLabel(seconds: seconds)).tag(seconds)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("islandBackgroundDuration")
                Button("Включить") {
                    HapticManager.shared.impactMedium()
                    host.start(durationSeconds: islandBackgroundSeconds)
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(NPTheme.accentPrimary)
                .accessibilityIdentifier("islandBackgroundStartButton")
                Text("На кнопку Action Button: «Настройки» iPhone → «Action Button» → «Команда» → «Остров на 5 часов» (или другое время). Те же команды есть в приложении «Команды» и для Siri.")
                    .font(.system(size: 11))
                    .foregroundStyle(NPTheme.textSecondary)
                if let note = host.lastEndNote {
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(NPTheme.textSecondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }

    /// Пояснение под тумблером «Продолжать запись после закрытия»: что произойдёт и чего не хватает
    private var continueAfterCloseCaption: String {
        let recorder = RouteRecorder.shared
        guard recorder.recordsInBackground else {
            return "Закрытое приложение работает только в фоне: сначала включите «Записывать маршрут в фоне»."
        }
        guard recorder.continuesAfterClose else {
            return "Если смахнуть приложение во время записи, запись оборвётся. Включите, и iOS запустит приложение снова, когда вы переместитесь примерно на полкилометра."
        }
        if recorder.hasAlwaysAuthorization {
            return "Работает. Если приложение закроют во время записи, iOS запустит его при перемещении примерно на полкилометра, и запись продолжится; на маршруте будет пропуск. Запуск остаётся на усмотрение iOS."
        }
        return "Нужен доступ к геолокации «Всегда»: iOS предложит его сама или включите в Настройки iOS → KAP → Геопозиция."
    }

    /// Через сколько минут без движения запись останавливается сама (в режиме экономии заряда раньше)
    private var idleStopMinutes: TimeInterval {
        (powerSaver ? PowerProfile.saver : PowerProfile.normal).routeIdleStopSeconds / 60
    }

    /// Подпись под разделом зон: сколько маршрутов уже есть и когда зоны появятся
    private var zonesFooter: String {
        if powerSaver {
            return "Сейчас включён режим экономии заряда: зоны на карте не рисуются. Выключите его, и зоны появятся, когда маршрутов хватит."
        }
        let saved = ZoneBuilder.usableRouteCount(in: RouteRecorder.shared.history)
        let word = RussianPlural.form(saved, one: "маршрут", few: "маршрута", many: "маршрутов")
        let rules = "Зоны строятся по сохранённым маршрутам (хранится до \(RouteStorage.maxRoutes) последних) и пропадают вместе с ними. Вокруг замеров ничего не дорисовывается."
        if saved < ZoneBuilder.minRoutes {
            return "Сохранено: \(saved) \(word) из \(ZoneBuilder.minRoutes) нужных, зоны появятся на карте, когда маршрутов хватит. \(rules)"
        }
        return "Сохранено: \(saved) \(word). Зона рисуется там, где было не меньше \(ZoneBuilder.minRoutesPerCell) разных маршрутов и \(ZoneBuilder.minSamplesPerCell) замеров. \(rules)"
    }

    /// Строка подписки: статус и цена
    private var proRow: some View {
        let store = ProStore.shared
        return HStack(spacing: 10) {
            Image(systemName: "star.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(NPTheme.accentPrimary)
            VStack(alignment: .leading, spacing: 2) {
                Text("KAP PRO")
                    .font(.system(size: 15, weight: .semibold))
                Text(store.isPro
                     ? "Подписка активна: остров, HUD, AI-аудит, отчёт, сервисы и другое"
                     : "Остров, HUD, AI-аудит, отчёт и другое" + (store.priceText.map { " · \($0)" } ?? ""))
                    .font(.system(size: 12))
                    .foregroundStyle(NPTheme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settingsProRow")
    }

    public var body: some View {
        NavigationStack {
            Form {
                // 0. Подписка PRO
                Section(header: Label("Подписка", systemImage: "star.fill")) {
                    proRow
                    if ProStore.shared.isPro {
                        Link("Управлять подпиской", destination: AppLinks.manageSubscriptions)
                            .accessibilityIdentifier("settingsManageSubscription")
                    } else {
                        Button("Оформить KAP PRO") {
                            ProStore.shared.paywall = .general
                        }
                        .accessibilityIdentifier("settingsOpenPaywall")
                    }
                    Button("Восстановить покупки") {
                        Task {
                            await ProStore.shared.restore()
                        }
                    }
                    .accessibilityIdentifier("settingsRestorePurchases")
                }

                // Режим экономии заряда: один выключатель вместо десятка настроек
                Section(
                    header: Label("Экономия заряда", systemImage: "leaf.fill"),
                    footer: Text("Включён: маршрут пишется реже и грубее (около 100 м), скорость на маршруте не замеряется, запись останавливается после 10 минут простоя; скорость и остров обновляются раз в 3–5 секунд; узлы проверяются втрое реже; виджеты и фоновые задачи iOS обновляются реже; на карте нет зон покрытия, а линий прежних маршрутов не больше 80. Выключен: всё работает как обычно.")
                ) {
                    Toggle(isOn: $powerSaver) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Режим экономии заряда")
                                .font(.system(size: 15, weight: .medium))
                            Text(powerSaver
                                 ? "Включён: приложение работает реже и грубее, зато батарея держится дольше."
                                 : "Выключен: всё работает в обычном режиме.")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("powerSaverToggle")
                    .onChange(of: powerSaver) { _, _ in
                        HapticManager.shared.selectionChanged()
                        RouteRecorder.shared.powerSaverChanged()
                        BackgroundTelemetryKeeper.shared.rescheduleIfActive()
                    }
                }

                #if DEBUG || NETPULSE_TESTER
                // Тестовый режим: только в тестовых сборках, в сборке для App Store его нет
                Section(
                    header: Label("Тестовый режим", systemImage: "wrench.and.screwdriver.fill"),
                    footer: Text("Только для проверки в тестовой сборке. «PRO включён» открывает платные возможности без покупки, «PRO выключен» показывает приложение, как у пользователя без подписки. Реклама (если появится) показывается только при выключенном PRO.")
                ) {
                    Picker("Режим PRO", selection: $testOverride) {
                        ForEach(ProTestOverride.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("settingsTestProPicker")
                    .onChange(of: testOverride) { _, newValue in
                        ProStore.shared.testOverride = newValue
                        HapticManager.shared.selectionChanged()
                    }

                    Toggle("Счётчик кадров и нагрузки", isOn: $perfOverlayEnabled)
                        .accessibilityIdentifier("settingsPerfOverlayToggle")

                    HStack {
                        Text("Сейчас")
                        Spacer()
                        Text(ProStore.shared.isPro ? "PRO активен" : "Без подписки")
                            .foregroundStyle(ProStore.shared.isPro ? NPTheme.accentPrimary : NPTheme.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("settingsTestProState")
                }
                #endif

                // Оповещения о проблемах сети (PRO)
                Section(
                    header: Label("Оповещения", systemImage: "bell.badge.fill"),
                    footer: Text(alertsDenied
                                 ? "iOS не разрешила уведомления. Включите их в Настройки iOS → KAP → Уведомления."
                                 : "Уведомление приходит, когда узел перестал отвечать или потери пакетов критические, и напоминание, если запись маршрута идёт больше часа. Работает, пока приложение живо в фоне (запись маршрута, остров): iOS не даёт следить за сетью в закрытом приложении.")
                ) {
                    Toggle(isOn: Binding(
                        get: { alertsEnabled && ProStore.shared.isPro },
                        set: { enabled in
                            if enabled {
                                guard ProStore.shared.requirePro(.alerts) else { return }
                                Task {
                                    let granted = await AlertNotifier.shared.enable()
                                    alertsEnabled = granted
                                    alertsDenied = !granted
                                }
                            } else {
                                AlertNotifier.shared.disable()
                                alertsEnabled = false
                                alertsDenied = false
                            }
                        }
                    )) {
                        HStack(spacing: 6) {
                            Text("Уведомления о проблемах сети")
                            if !ProStore.shared.isPro {
                                ProBadge()
                            }
                        }
                    }
                    .accessibilityIdentifier("settingsAlertsToggle")
                }

                // Каждый день: утренняя сводка и быстрая проверка без открытия приложения
                Section(
                    header: Label("Каждый день", systemImage: "sun.max.fill"),
                    footer: Text(morningSummaryDenied
                                 ? "iOS не разрешила уведомления. Включите их в Настройки iOS → KAP → Уведомления."
                                 : "Один раз в день уведомление с итогом связи за сутки: средний пинг, обрывы и самый слабый час. Данные берутся из замеров на этом телефоне и никуда не отправляются. Чем чаще работают приложение и виджеты, тем точнее сводка.")
                ) {
                    Toggle(isOn: Binding(
                        get: { morningSummaryOn },
                        set: { enabled in
                            if enabled {
                                Task {
                                    let granted = await MorningSummaryScheduler.enable()
                                    morningSummaryOn = granted
                                    morningSummaryDenied = !granted
                                }
                            } else {
                                MorningSummaryScheduler.disable()
                                morningSummaryOn = false
                                morningSummaryDenied = false
                            }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Утренняя сводка")
                                .font(.system(size: 15, weight: .medium))
                            Text("Как держалась связь за последние сутки")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("morningSummaryToggle")

                    if morningSummaryOn {
                        DatePicker(
                            "Время сводки",
                            selection: Binding(
                                get: { morningSummaryTime },
                                set: { newValue in
                                    morningSummaryTime = newValue
                                    let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                                    MorningSummarySettings.shared.hour = parts.hour ?? MorningSummarySettings.defaultHour
                                    MorningSummarySettings.shared.minute = parts.minute ?? MorningSummarySettings.defaultMinute
                                    Task { await MorningSummaryScheduler.reschedule() }
                                }
                            ),
                            displayedComponents: .hourAndMinute
                        )
                        .accessibilityIdentifier("morningSummaryTime")
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Проверить связь одним касанием")
                            .font(.system(size: 15, weight: .medium))
                        Text("Пункт управления → «Изменить» → «Добавить элемент» → KAP → «Проверить связь» (iOS 18). На iPhone с кнопкой Action: Настройки → Кнопка действия → Команда → «Проверить связь». Можно и спросить Siri: «Как связь в KAP».")
                            .font(.system(size: 12))
                            .foregroundStyle(NPTheme.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("quickCheckHint")

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Журнал кнопки «Проверить связь»")
                            .font(.system(size: 15, weight: .medium))
                        if quickCheckTrace.isEmpty {
                            Text("Пусто: кнопку ещё ни разу не нажимали, или система не запустила её действие.")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        } else {
                            ForEach(Array(quickCheckTrace.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(NPTheme.textSecondary)
                            }
                        }
                        HStack(spacing: 16) {
                            Button("Обновить") { quickCheckTrace = QuickCheckTrace.lines().reversed() }
                            Button("Очистить", role: .destructive) {
                                QuickCheckTrace.clear()
                                quickCheckTrace = []
                            }
                        }
                        .font(.system(size: 13))
                        .buttonStyle(.borderless)
                    }
                    .onAppear { quickCheckTrace = QuickCheckTrace.lines().reversed() }
                    .accessibilityIdentifier("quickCheckTrace")
                }

                // 3. Статус и параметры опроса
                Section(header: Label("Мониторинг сети", systemImage: "waveform.path.ecg")) {
                    HStack {
                        Text("Статус службы")
                        Spacer()
                        HStack(spacing: 5) {
                            Circle()
                                .fill(viewModel.isMonitoringActive ? NPTheme.accentPrimary : NPTheme.textTertiary)
                                .frame(width: 8, height: 8)
                            Text(viewModel.isMonitoringActive ? "Активен" : "Остановлен")
                                .foregroundStyle(viewModel.isMonitoringActive ? NPTheme.accentPrimary : NPTheme.textSecondary)
                                .font(.system(size: 14, weight: .semibold))
                        }
                    }

                    Picker("Пауза между проверками", selection: $viewModel.pollingInterval) {
                        Text("1 сек").tag(1.0)
                        Text("2 сек").tag(2.0)
                        Text("4 сек (по умолч.)").tag(4.0)
                        Text("10 сек").tag(10.0)
                        Text("30 сек").tag(30.0)
                    }
                    .onChange(of: viewModel.pollingInterval) { _, _ in
                        HapticManager.shared.selectionChanged()
                    }
                }

                // 3. Целевые узлы мониторинга
                Section(header: Label("Узлы мониторинга", systemImage: "server.rack"), footer: Text("Добавьте IP-адреса или домены для постоянного мониторинга задержки, джиттера и потерь.")) {
                    ForEach(viewModel.targets) { target in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(target.name)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(NPTheme.textPrimary)
                                Text("\(target.address):\(target.tcpPort)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(NPTheme.textSecondary)
                            }

                            Spacer()

                            if target.isGateway {
                                Text("ШЛЮЗ")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(NPTheme.accentSoft)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(NPTheme.accentSoft.opacity(0.1))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .onDelete { indexSet in
                        // Вместе с узлом удаляются и его метрики (раньше они оставались и влияли на средние значения)
                        viewModel.removeTargets(atOffsets: indexSet)
                        HapticManager.shared.notificationWarning()
                    }

                    // Добавление нового узла
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Добавить новый узел")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(NPTheme.accentPrimary)

                        TextField("Название (например: Мой Сервер)", text: $newHostName)
                        TextField("IP или Домен (например: 1.1.1.1)", text: $newHostAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("TCP Порт", text: $newHostPort)
                            .keyboardType(.numberPad)

                        Button("Добавить узел") {
                            // Порт обязан быть 1–65535: значение вне диапазона раньше приводило к аварийному
                            // завершению приложения при ближайшей проверке
                            guard let port = Int(newHostPort.trimmingCharacters(in: .whitespaces)), (1...65_535).contains(port) else {
                                addHostError = "Порт должен быть числом от 1 до 65535"
                                HapticManager.shared.notificationWarning()
                                return
                            }
                            switch viewModel.addTarget(name: newHostName, address: newHostAddress, port: port) {
                            case .added:
                                newHostName = ""
                                newHostAddress = ""
                                newHostPort = "443"
                                addHostError = nil
                                HapticManager.shared.impactMedium()
                            case .invalidAddress:
                                addHostError = "Введите корректный IP-адрес или доменное имя (без пробелов и спецсимволов)"
                                HapticManager.shared.notificationWarning()
                            case .invalidPort:
                                addHostError = "Порт должен быть числом от 1 до 65535"
                                HapticManager.shared.notificationWarning()
                            case .duplicate:
                                addHostError = "Такой узел уже есть в списке"
                                HapticManager.shared.notificationWarning()
                            }
                        }
                        .disabled(newHostAddress.isEmpty)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(NPTheme.accentPrimary)

                        if let addHostError {
                            Text(addHostError)
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.semanticCritical)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // 4. Пороги сетевых алертов
                Section {
                    DisclosureGroup("Пороги оповещений") {
                    HStack {
                        Text("Задержка: предупреждение")
                        Spacer()
                        Text("\(Int(viewModel.latencyWarnThreshold)) мс")
                            .foregroundStyle(NPTheme.textSecondary)
                    }
                    Slider(value: $viewModel.latencyWarnThreshold, in: 30...300, step: 10)

                    HStack {
                        Text("Задержка: критический порог")
                        Spacer()
                        Text("\(Int(viewModel.latencyCritThreshold)) мс")
                            .foregroundStyle(NPTheme.textSecondary)
                    }
                    Slider(value: $viewModel.latencyCritThreshold, in: 80...500, step: 10)

                    HStack {
                        Text("Критические потери пакетов")
                        Spacer()
                        Text("\(Int(viewModel.lossCritThreshold)) %")
                            .foregroundStyle(NPTheme.textSecondary)
                    }
                    Slider(value: $viewModel.lossCritThreshold, in: 1...20, step: 1)
                                    }
                }

                // 5. Фоновый мониторинг трафика (24/7)
                Section("Фоновая работа и учет трафика") {
                    Toggle(isOn: $viewModel.backgroundMonitoringEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Фоновый учет трафика")
                                .font(.system(size: 15, weight: .semibold))
                            Text("iOS приостанавливает свернутые приложения. Трафик за время «сна» KAP не теряет: при возвращении он сверяется со счетчиками сетевых интерфейсов ядра iOS и добавляется в статистику.")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }

                    HStack {
                        Label("Счетчик сетевого адаптера", systemImage: "cpu")
                            .font(.system(size: 13))
                        Spacer()
                        Text("Darwin BSD Kernel")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(NPTheme.accentPrimary)
                    }
                }

                // 5.1 Запись маршрута: работа в фоне и расход заряда
                Section(
                    header: Label("Запись маршрута", systemImage: "map.fill"),
                    footer: Text("Запись идёт только по кнопке «Записать маршрут» на главном экране, маршруты хранятся на этом устройстве. В фоне и при включённом энергосбережении iOS точки пишутся реже: так запись тратит меньше заряда.")
                ) {
                    Toggle(isOn: Binding(
                        get: { RouteRecorder.shared.recordsInBackground },
                        set: { enabled in
                            RouteRecorder.shared.recordsInBackground = enabled
                            HapticManager.shared.selectionChanged()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Записывать маршрут в фоне")
                                .font(.system(size: 15, weight: .medium))
                            Text(RouteRecorder.shared.recordsInBackground
                                 ? "Запись идёт, пока приложение свёрнуто или экран заблокирован; в строке состояния виден значок геолокации. Заряд тратится заметнее."
                                 : "Когда приложение свёрнуто, запись ждёт, а при возвращении продолжается. Заряд в фоне не тратится.")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("routeBackgroundToggle")

                    Toggle(isOn: Binding(
                        get: { RouteRecorder.shared.stopsWhenIdle },
                        set: { enabled in
                            RouteRecorder.shared.stopsWhenIdle = enabled
                            HapticManager.shared.selectionChanged()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Останавливать, если телефон стоит на месте")
                                .font(.system(size: 15, weight: .medium))
                            Text("Если \(Int(idleStopMinutes)) минут нет движения, маршрут сохраняется и запись останавливается сама: забытая запись не посадит батарею.")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("routeAutoStopToggle")

                    Toggle(isOn: Binding(
                        get: { RouteRecorder.shared.continuesAfterClose },
                        set: { enabled in
                            RouteRecorder.shared.continuesAfterClose = enabled
                            HapticManager.shared.selectionChanged()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Продолжать запись после закрытия приложения")
                                .font(.system(size: 15, weight: .medium))
                            Text(continueAfterCloseCaption)
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .disabled(!RouteRecorder.shared.recordsInBackground)
                    .accessibilityIdentifier("routeContinueAfterCloseToggle")

                    Toggle(isOn: Binding(
                        get: { RouteRecorder.shared.tripWarningsEnabled },
                        set: { enabled in
                            RouteRecorder.shared.tripWarningsEnabled = enabled
                            HapticManager.shared.selectionChanged()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Режим «Поездка»: слабая связь впереди")
                                .font(.system(size: 15, weight: .medium))
                            Text("Во время записи приложение предупредит, если по ходу движения на ваших прошлых маршрутах была слабая связь. Используются только ваши записи, ничего нового не собирается.")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("tripWarningsToggle")
                }

                // 5.2 Зоны покрытия: появляются на карте, когда накопится достаточно маршрутов
                Section(
                    header: Label("Зоны на карте", systemImage: "square.grid.3x3.fill"),
                    footer: Text(zonesFooter)
                ) {
                    Toggle(isOn: $zonesOn) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Показывать зоны покрытия")
                                .font(.system(size: 15, weight: .medium))
                            Text("Цветные квадраты 100 × 100 м там, где вы бывали не меньше двух раз. Цвет — по большинству замеров.")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("zonesToggle")
                }

                // 6. Виджеты и Оверлеи
                Section("Виджеты и мониторинг") {
                    Toggle(isOn: Binding(
                        get: { viewModel.liveActivityEnabled },
                        set: { viewModel.toggleLiveActivity(enabled: $0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("Dynamic Island (Спидометр скорости)")
                                    .font(.system(size: 15, weight: .medium))
                                if !ProStore.shared.isPro {
                                    ProBadge()
                                }
                            }
                            Text("Индикатор скорости передачи данных (↓ Скачивание / ↑ Отдача) в вырезе экрана и на Lock Screen")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("dynamicIslandToggle")

                    if !ActivityManager.shared.areActivitiesEnabled {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(NPTheme.semanticCritical)
                                Text("Live Activities отключены в системе")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(NPTheme.semanticCritical)
                            }
                            Text("Разрешите показ Live Activities для KAP в Настройках iOS, чтобы спидометр отображался в вырезе экрана.")
                                .font(.system(size: 11))
                                .foregroundStyle(NPTheme.textSecondary)

                            Button("Открыть Настройки iOS") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(NPTheme.accentPrimary)
                        }
                        .padding(.vertical, 4)
                    } else if viewModel.liveActivityEnabled {
                        HStack {
                            Circle()
                                .fill(ActivityManager.shared.isLiveActivityActive ? Color.green : Color.orange)
                                .frame(width: 8, height: 8)
                            Text("Статус: \(ActivityManager.shared.statusDescription)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(NPTheme.textSecondary)
                                .accessibilityIdentifier("islandStatus")
                            Spacer()
                            Button("Перезапустить") {
                                HapticManager.shared.impactMedium()
                                viewModel.restartLiveActivity()
                            }
                            .accessibilityIdentifier("islandRestartButton")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(NPTheme.accentPrimary)
                        }

                        // Остров в фоне на выбранное время (iOS 26 и новее)
                        islandBackgroundRow

                        // Запись маршрута (кнопка «Записать маршрут» на главном экране): пока она идёт,
                        // приложение активно в фоне и остров обновляется
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "map.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(NPTheme.accentPrimary)
                            Text(islandRecordingNote)
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("islandRecordingNote")

                        // Журнал: что происходило с островом, пока приложение было свёрнуто
                        Button {
                            showIslandDiagnostics = true
                        } label: {
                            HStack {
                                Label("Диагностика острова", systemImage: "waveform.path.ecg")
                                    .font(.system(size: 13, weight: .medium))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(NPTheme.textSecondary)
                            }
                        }
                        .accessibilityIdentifier("islandDiagnosticsButton")
                    }

                    // Плавающий игровой оверлей (HUD): входит в подписку PRO
                    Toggle(isOn: Binding(
                        get: { viewModel.floatingHUDEnabled },
                        set: { enabled in
                            if enabled && !ProStore.shared.requirePro(.hud) { return }
                            viewModel.floatingHUDEnabled = enabled
                            if enabled {
                                BackgroundTelemetryKeeper.shared.startKeepAlive()
                                viewModel.startBandwidthTask()
                                if viewModel.hapticsEnabled {
                                    HapticManager.shared.impactMedium()
                                }
                            } else if !viewModel.liveActivityEnabled && !viewModel.backgroundMonitoringEnabled {
                                BackgroundTelemetryKeeper.shared.stopKeepAlive()
                            }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("Плавающий игровой оверлей (HUD)")
                                    .font(.system(size: 15, weight: .medium))
                                if !ProStore.shared.isPro {
                                    ProBadge()
                                }
                            }
                            Text("Мини-панель пинга, джиттера, потерь и скорости поверх экранов KAP; остров переходит в игровой режим")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                }

                // 8. Обратная связь
                Section {
                    DisclosureGroup("Тактильная отдача и звуки") {
                    Toggle("Тактильный отклик (Haptics)", isOn: $viewModel.hapticsEnabled)
                    Toggle(isOn: $viewModel.soundEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Звуковые предупреждения")
                            Text("Один тихий щелчок, когда узел перестал отвечать, пока приложение открыто; не чаще раза в 5 минут. Если звук на телефоне выключен боковой кнопкой, щелчка не будет.")
                                .font(.system(size: 12))
                                .foregroundStyle(NPTheme.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("soundAlertsToggle")
                    }
                }

                // 8. Управление хранилищем трафика
                Section {
                    DisclosureGroup("Хранилище трафика") {
                    Button(role: .destructive) {
                        showResetTrafficAlert = true
                    } label: {
                        Label("Сбросить историю трафика", systemImage: "trash")
                    }
                                    }
                }

                // 9. О приложении
                Section("О приложении") {
                    HStack {
                        Text("Версия")
                            .foregroundStyle(NPTheme.textPrimary)
                        Spacer()
                        Text(appVersionText)
                            .foregroundStyle(NPTheme.textSecondary)
                    }

                    HStack {
                        Text("Метод проверки узлов")
                        Spacer()
                        Text("TCP-соединение (Network.framework)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(NPTheme.accentPrimary)
                    }

                    HStack {
                        Text("Источник данных о трафике")
                        Spacer()
                        Text("Счётчики интерфейсов (getifaddrs)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(NPTheme.accentPrimary)
                    }

                    Link(destination: AppLinks.privacyPolicy) {
                        HStack {
                            Text("Политика конфиденциальности")
                                .foregroundStyle(NPTheme.textPrimary)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(NPTheme.textTertiary)
                        }
                    }
                    .accessibilityIdentifier("settingsPrivacyPolicyLink")

                    Link(destination: AppLinks.support) {
                        HStack {
                            Text("Поддержка")
                                .foregroundStyle(NPTheme.textPrimary)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(NPTheme.textTertiary)
                        }
                    }
                    .accessibilityIdentifier("settingsSupportLink")
                }
            }
            // Тот же фон, что и на остальных вкладках, вместо стандартного чёрного списка iOS
            .scrollContentBackground(.hidden)
            .background(NPTheme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Настройки")
            .confirmationDialog(
                "Сбросить историю трафика?",
                isPresented: $showResetTrafficAlert,
                titleVisibility: .visible
            ) {
                Button("Очистить все данные", role: .destructive) {
                    Task {
                        await viewModel.resetTrafficHistory()
                    }
                    HapticManager.shared.notificationWarning()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Все сохраненные сессии и графики расхода трафика будут безвозвратно удалены.")
            }
            .sheet(isPresented: $showIslandDiagnostics) {
                IslandDiagnosticsView()
            }
        }
    }
}
