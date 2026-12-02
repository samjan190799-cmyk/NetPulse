//
//  NetPulseApp.swift
//  NetPulse
//
//  Created for iOS (Swift 6.0+ / SwiftUI) - 2026.
//

import SwiftUI
import UIKit

/// Делегат нужен ради одного: узнать, что iOS запустила закрытое приложение из-за перемещения телефона
/// (ключ `location` в параметрах запуска), и дописать идущий маршрут. Окон при таком запуске нет: приложение
/// работает в фоне, пока идёт запись.
final class NetPulseAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if launchOptions?[.location] != nil {
            Task { @MainActor in
                await RouteRecorder.shared.resumeAfterRelaunch()
            }
        }
        return true
    }
}

@main
struct NetPulseApp: App {
    @UIApplicationDelegateAdaptor(NetPulseAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Регистрация системных обработчиков фонового сбора трафика BGTaskScheduler
        BackgroundTaskManager.shared.registerBackgroundTasks()
        // Тест стабильности: на iOS 26 и новее система не усыпляет приложение, пока идёт тест, запущенный пользователем
        ContinuedProcessingHost.register()
        // «Остров в фоне»: такая же задача, которую пользователь запускает сам на выбранное время
        IslandBackgroundHost.register()
        // «Карта скорости»: автоматические замеры на маршруте входят в подписку PRO
        RouteRecorder.shared.speedSamplingAllowed = { ProStore.shared.isPro }
        AlertNotifier.shared.clearStaleReminder()
        // Кнопка «Обновить» на острове: система выполняет её в приложении, в том числе при запуске в фоне
        IslandRefresh.install()
        // Системные отчёты о сбоях и зависаниях пишутся в журнал «Диагностика острова» (остаются на устройстве)
        MetricsReporter.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear {
                    // Подписка PRO: слушает покупки и подтверждает статус (остров, HUD и AI-аудит входят в подписку)
                    ProStore.shared.start()
                    restoreLiveActivityIfNeeded()
                    runRequestedSpeedtest()
                    runRequestedIslandBackground()
                    refreshMorningSummary()
                    // Реклама Яндекса запускается, только когда приложение на экране (не при фоновом запуске) и
                    // подписки PRO нет: подписчикам реклама и окно разрешения на отслеживание не показываются
                    YandexAdManager.shared.start()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        restoreLiveActivityIfNeeded()
                        runRequestedSpeedtest()
                        runRequestedIslandBackground()
                        refreshMorningSummary()
                        YandexAdManager.shared.start()
                        // Окно разрешения на отслеживание показывается только у активного приложения: повторяем запрос
                        YandexAdManager.shared.requestTrackingAuthorization()
                    }
                }
        }
    }

    /// Утренняя сводка: текст уведомления пересчитывается по свежему журналу замеров
    private func refreshMorningSummary() {
        Task {
            await MorningSummaryScheduler.reschedule()
        }
    }

    /// Команда «Замерить скорость» (Siri, Команды, Action Button) оставила просьбу: открываем главный экран и меряем
    private func runRequestedSpeedtest() {
        guard SpeedTestRequest.consume() else { return }
        NotificationCenter.default.post(name: .netPulseShowHome, object: nil)
        NetworkMonitorViewModel.shared.startSpeedtest()
    }

    /// Команда «Остров в фоне» не смогла включить остров, не открывая приложение (острова ещё нет), и оставила просьбу:
    /// включаем остров, если он выключен (без подписки PRO откроется окно подписки), и запускаем сеанс. Только у
    /// активного приложения: остров создаётся и системная задача запрашивается при открытом приложении.
    private func runRequestedIslandBackground() {
        guard scenePhase == .active, let seconds = IslandBackgroundRequest.consume() else { return }
        // Сеанс уже идёт (команда включила его сама): ничего не перезапускаем
        guard IslandBackgroundHost.shared.session == nil else { return }
        let viewModel = NetworkMonitorViewModel.shared
        if !viewModel.liveActivityEnabled {
            viewModel.toggleLiveActivity(enabled: true)
        }
        guard viewModel.liveActivityEnabled else { return }
        _ = IslandBackgroundLauncher.start(seconds: seconds)
    }

    private func restoreLiveActivityIfNeeded() {
        let isLiveEnabled = (UserDefaults.standard.object(forKey: "netpulse_live_activity_enabled") as? Bool ?? true)
            && ProStore.shared.isPro
        let isBgEnabled = UserDefaults.standard.object(forKey: "netpulse_background_monitoring_enabled") as? Bool ?? true

        if isLiveEnabled || isBgEnabled {
            BackgroundTelemetryKeeper.shared.startKeepAlive()
        }

        // Dynamic Island, виджеты и учёт трафика обслуживает NetworkMonitorViewModel реальными измерениями
        // (запуск/восстановление сессии — в startMonitoring и цикле обновления). Раньше здесь дублировался
        // собственный замер: он перезаписывал снимок виджета выдуманными значениями (бюджет 5 ГБ, пинг 28 мс),
        // на каждую активацию создавал новый NetworkDiagnostics с HTTP-запросами и «воровал» дельту трафика
        // у общего BandwidthEngine, из-за чего часть трафика не попадала в учёт.
        if !isLiveEnabled {
            ActivityManager.shared.stopActivity()
        }
    }

}
