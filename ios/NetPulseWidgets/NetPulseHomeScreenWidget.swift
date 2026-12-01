//
//  NetPulseHomeScreenWidget.swift
//  NetPulseWidgets
//
//  Created for iOS (Swift 6.0+ / SwiftUI / WidgetKit) - 2026.
//

import SwiftUI
import WidgetKit

/// Запись таймлайна виджета NetPulse
public struct NetPulseWidgetEntry: TimelineEntry {
    public let date: Date
    public let data: NetPulseWidgetData
    /// Идёт обновление по кнопке «Обновить»: линия пульса яркая, вместо вывода стоит «Измеряю…»
    public let isRefreshing: Bool

    public init(date: Date, data: NetPulseWidgetData, isRefreshing: Bool = false) {
        self.date = date
        self.data = data
        self.isRefreshing = isRefreshing
    }
}

/// Поставщик таймлайна для домашних виджетов и экрана блокировки NetPulse (async/await, iOS 17+)
public struct NetPulseWidgetProvider: TimelineProvider {
    public init() {}

    public func placeholder(in context: Context) -> NetPulseWidgetEntry {
        NetPulseWidgetEntry(date: Date(), data: .placeholder)
    }

    public func getSnapshot(in context: Context, completion: @escaping @Sendable (NetPulseWidgetEntry) -> Void) {
        // Демонстрационные значения — только в галерее виджетов; в остальных случаях показываем реальные данные
        let snapshotData = context.isPreview ? NetPulseWidgetData.placeholder : WidgetDataManager.shared.loadLatestSnapshot()
        let refreshing = !context.isPreview && WidgetDataManager.shared.isRefreshing()
        let entry = NetPulseWidgetEntry(date: Date(), data: snapshotData, isRefreshing: refreshing)
        completion(entry)
    }

    public func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<NetPulseWidgetEntry>) -> Void) {
        let isPreview = context.isPreview
        Task {
            var currentData = WidgetDataManager.shared.loadLatestSnapshot()
            let refreshing = !isPreview && WidgetDataManager.shared.isRefreshing()
            // Закрытое приложение сеть не опрашивает, и данные «замерзают». Тогда виджет сам делает быструю проверку
            // (пару секунд) и пишет итог в общий журнал: виджет остаётся живым, а утренняя сводка — точной.
            // Перезагрузку виджетов отсюда просить нельзя: обновление запускало бы само себя. Пока идёт обновление
            // по кнопке, свою проверку не затеваем: её делает сама кнопка.
            if !isPreview && currentData.isStale && !refreshing {
                await QuickCheckService.runAndRecord(reloadWidgets: false)
                currentData = WidgetDataManager.shared.loadLatestSnapshot()
            }
            let currentDate = Date()
            var entries = [NetPulseWidgetEntry(date: currentDate, data: currentData, isRefreshing: refreshing)]
            if refreshing {
                // Если обновление оборвала система, виджет сам вернётся к обычному виду, а не застрянет на «Измеряю…»
                entries.append(NetPulseWidgetEntry(
                    date: currentDate.addingTimeInterval(WidgetRefreshState.window),
                    data: currentData
                ))
            }

            // Обновление таймлайна каждые 15 минут
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: currentDate) ?? currentDate.addingTimeInterval(900)
            completion(Timeline(entries: entries, policy: .after(nextUpdate)))
        }
    }
}


// MARK: - Вспомогательные функции представления

/// Цвет индекса здоровья; серый — данных нет (раньше «здоровье» всегда было зелёным)
private func healthColor(_ score: Int?) -> Color {
    guard let score else { return .gray }
    if score >= 80 { return .green }
    if score >= 50 { return .orange }
    return .red
}

/// Вывод по свежему снимку; `nil` — данных нет или они устарели (серый «—», а не «всё хорошо»)
private func verdict(of data: NetPulseWidgetData) -> QuickCheckVerdict? {
    guard !data.isStale else { return nil }
    return QuickCheckVerdict.fromSnapshot(pingMs: data.pingMs, lossPercent: data.lossPercent)
}

private func verdictColor(_ verdict: QuickCheckVerdict?) -> Color {
    switch verdict {
    case .excellent: return .green
    case .good: return .orange
    case .poor, .offline: return .red
    case nil: return .gray
    }
}

/// Кнопка «Проверить»: быстрая проверка связи прямо из виджета, приложение не открывается
private struct CheckButton: View {
    var size: CGFloat = 11

    var body: some View {
        Button(intent: WidgetCheckConnectionIntent()) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size + 14, height: size + 14)
                .background(Color.white.opacity(0.14))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

/// Линия-кардиограмма из приложения («пульс сети»): цвет — вывод о связи, размах — качество. Виджет не умеет
/// рисовать бегущую анимацию сам, поэтому «идёт процесс» показан двумя способами: пока идёт обновление, линия
/// яркая, толстая и со свечением, а вся картинка дышит (`invalidatableContent` на самом виджете).
private struct WidgetPulseLine: View {
    let data: NetPulseWidgetData
    var isBusy = false

    /// Цвет и размах ударов по выводу; без связи линия ровная
    private var look: (color: Color, amplitude: Double) {
        switch verdict(of: data) {
        case .excellent: return (.green, 1.0)
        case .good: return (.orange, 0.8)
        case .poor: return (.red, 0.55)
        case .offline: return (.red, 0.02)
        case nil: return (.gray, 0.45)
        }
    }

    var body: some View {
        let color = look.color
        // Пока идёт замер, линия живая даже без связи: человеку важно видеть, что процесс идёт
        let amplitude = isBusy ? 1.0 : look.amplitude
        ECGShape(cycles: 2.5, phase: 0.08, amplitude: amplitude)
            .stroke(
                color.opacity(isBusy ? 1.0 : 0.7),
                style: StrokeStyle(lineWidth: isBusy ? 3 : 2, lineCap: .round, lineJoin: .round)
            )
            .shadow(color: color.opacity(isBusy ? 0.9 : 0.45), radius: isBusy ? 5 : 3)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.15),
                        .init(color: .black, location: 0.85),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .accessibilityHidden(true)
    }
}

/// Значок типа подключения (раньше всегда рисовался Wi-Fi, даже в мобильной сети и без сети)
private func connectionIcon(_ type: String) -> String {
    if type.contains("Wi-Fi") { return "wifi" }
    if type.contains("Мобильная") || type.contains("5G") || type.contains("LTE") { return "antenna.radiowaves.left.and.right" }
    if type.contains("Ethernet") { return "cable.connector" }
    return "wifi.slash"
}

// MARK: - Представление виджета для всех семейств экранов

public struct NetPulseWidgetEntryView: View {
    public var entry: NetPulseWidgetProvider.Entry
    @Environment(\.widgetFamily) var family

    public var body: some View {
        Group {
            switch family {
            case .systemSmall:
                SmallWidgetView(data: entry.data, isRefreshing: entry.isRefreshing)
            case .systemMedium:
                MediumWidgetView(data: entry.data, isRefreshing: entry.isRefreshing)
            case .systemLarge:
                LargeWidgetView(data: entry.data, isRefreshing: entry.isRefreshing)
            case .accessoryCircular:
                AccessoryCircularView(data: entry.data)
            case .accessoryRectangular:
                AccessoryRectangularView(data: entry.data, isRefreshing: entry.isRefreshing)
            case .accessoryInline:
                AccessoryInlineView(data: entry.data)
            default:
                SmallWidgetView(data: entry.data, isRefreshing: entry.isRefreshing)
            }
        }
        // После нажатия «Обновить» система сама заставляет содержимое «дышать», пока идёт обновление
        .invalidatableContent()
        .containerBackground(for: .widget) {
            if family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline {
                Color.clear
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.07, green: 0.08, blue: 0.12),
                        Color(red: 0.02, green: 0.03, blue: 0.05)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
}

// MARK: - 1. Компактный виджет (Small: 2x2)

private struct SmallWidgetView: View {
    let data: NetPulseWidgetData
    var isRefreshing = false

    // Нет свежего пинга — серый индикатор, а не «зелёный, всё хорошо»
    private var statusColor: Color {
        verdictColor(verdict(of: data))
    }

    /// Скорость уже мерили (в приложении или кнопкой «Обновить»); 0 означает «замера не было»
    private var hasSpeed: Bool {
        data.downloadSpeedMbps > 0 || data.uploadSpeedMbps > 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Верх: Иконка и тип подключения, справа кнопка «Обновить»
            HStack(spacing: 5) {
                Image(systemName: connectionIcon(data.connectionType))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)

                Text(data.connectionType)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)

                Spacer()

                CheckButton()
            }

            Spacer()

            // Центр: Крупная задержка RTT, рядом вывод («Отлично», «Нормально», «Плохо», «Нет связи»)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text("ПИНГ")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.5))
                        .tracking(0.5)
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)
                        .shadow(color: statusColor.opacity(0.6), radius: 3)
                    Text(isRefreshing ? "ИЗМЕРЯЮ…" : (verdict(of: data)?.title.uppercased() ?? "НЕТ ДАННЫХ"))
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(isRefreshing ? Color.cyan : statusColor)
                        .lineLimit(1)
                }

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(data.pingValueText)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.white)

                    Text("мс")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            // Линия пульса идёт за цифрами, как на главном экране приложения
            .background {
                WidgetPulseLine(data: data, isBusy: isRefreshing)
                    .frame(height: 46)
                    .opacity(isRefreshing ? 1 : 0.5)
            }

            Spacer()

            // Низ: скорость (если уже мерили), иначе джиттер; справа Health Score
            HStack(spacing: 6) {
                if hasSpeed {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 8, weight: .bold))
                        Text(NetPulseWidgetData.speedText(data.downloadSpeedMbps, decimals: 0))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Image(systemName: "arrow.up")
                            .font(.system(size: 8, weight: .bold))
                        Text(NetPulseWidgetData.speedText(data.uploadSpeedMbps, decimals: 0))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.cyan)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.cyan.opacity(0.12))
                    .clipShape(Capsule())
                } else {
                    HStack(spacing: 3) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.cyan)
                        Text(data.formattedJitter)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.cyan)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.cyan.opacity(0.12))
                    .clipShape(Capsule())
                }

                Spacer()

                HStack(spacing: 2) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(healthColor(data.isStale ? nil : data.healthScore))
                    Text(data.isStale ? "—" : (data.healthScore.map { "\($0)" } ?? "—"))
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(healthColor(data.isStale ? nil : data.healthScore))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(healthColor(data.isStale ? nil : data.healthScore).opacity(0.12))
                .clipShape(Capsule())
            }
        }
        .padding(14)
    }
}

// MARK: - 2. Средний виджет (Medium: 4x2)

private struct MediumWidgetView: View {
    let data: NetPulseWidgetData
    var isRefreshing = false

    private var formattedTrafficMB: String {
        let mb = Double(data.todayTrafficBytes) / 1_048_576.0
        if mb >= 1024.0 {
            return String(format: "%.1f ГБ", mb / 1024.0)
        }
        return String(format: "%.0f МБ", mb)
    }

    var body: some View {
        HStack(spacing: 14) {
            // Левая колонка: Скорость и задержка
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "speedometer")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.cyan)
                    Text(isRefreshing ? "ИЗМЕРЯЮ…" : "СКОРОСТЬ")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(isRefreshing ? Color.cyan : Color.white.opacity(0.6))
                        .tracking(0.5)
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                            Text("DOWN")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        Text(NetPulseWidgetData.speedText(data.downloadSpeedMbps))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text("Мбит/с")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.cyan)
                            Text("UP")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.cyan.opacity(0.7))
                        }
                        Text(NetPulseWidgetData.speedText(data.uploadSpeedMbps))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.cyan)
                        Text("Мбит/с")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.cyan.opacity(0.6))
                    }
                }

                HStack(spacing: 6) {
                    Text("Пинг: \(data.formattedPing)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.85))
                    Text(verdict(of: data)?.title ?? "—")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(verdictColor(verdict(of: data)))
                    CheckButton(size: 9)
                }
            }
            // Линия пульса за столбцом скорости
            .background {
                WidgetPulseLine(data: data, isBusy: isRefreshing)
                    .frame(height: 50)
                    .opacity(isRefreshing ? 0.9 : 0.35)
            }

            Divider()
                .background(Color.white.opacity(0.15))

            // Правая колонка: Трафик и лимит
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "chart.bar.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.green)
                        Text("ТРАФИК СЕГОДНЯ")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    if !data.isStale, let score = data.healthScore {
                        Text("Health \(score)")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(healthColor(score))
                    }
                }

                Text(formattedTrafficMB)
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)

                // Прогресс-бар лимита трафика (безопасный нативный ProgressView)
                VStack(alignment: .leading, spacing: 3) {
                    ProgressView(value: min(max(data.budgetProgress, 0.0), 1.0))
                        .progressViewStyle(.linear)
                        .tint(Color.cyan)
                        .frame(height: 5)
                        .clipShape(Capsule())

                    HStack {
                        Text(data.budgetTotalBytes > 0 ? "\(Int(data.budgetProgress * 100))% лимита" : "лимит не задан")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        Text(data.ispName)
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(14)
    }
}

// MARK: - 3. Большой виджет (Large: 4x4)

private struct LargeWidgetView: View {
    let data: NetPulseWidgetData
    var isRefreshing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Шапка: Имя провайдера, тип сети и Health Score
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Image(systemName: connectionIcon(data.connectionType))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.cyan)
                        Text(data.connectionType)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Text(isRefreshing ? "Измеряю связь и скорость…" : data.ispName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isRefreshing ? Color.cyan : Color.white.opacity(0.6))
                        .lineLimit(1)
                }

                Spacer()

                // Health Score бейдж
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(healthColor(data.isStale ? nil : data.healthScore))
                    Text(data.isStale ? "Health —" : (data.healthScore.map { "Health \($0)/100" } ?? "Health —"))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(healthColor(data.isStale ? nil : data.healthScore))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(healthColor(data.isStale ? nil : data.healthScore).opacity(0.12))
                .clipShape(Capsule())

                CheckButton(size: 12)
            }

            // Линия пульса, как на главном экране приложения: яркая, пока идёт замер
            WidgetPulseLine(data: data, isBusy: isRefreshing)
                .frame(height: 38)
                .opacity(isRefreshing ? 1 : 0.7)

            // Метрики качества в 4 ячейках
            HStack(spacing: 8) {
                LargeMetricCell(title: "Скачивание", value: NetPulseWidgetData.speedText(data.downloadSpeedMbps), unit: "Мбит/с", icon: "arrow.down", color: .white)
                LargeMetricCell(title: "Отдача", value: NetPulseWidgetData.speedText(data.uploadSpeedMbps), unit: "Мбит/с", icon: "arrow.up", color: .cyan)
                LargeMetricCell(title: "Пинг", value: data.pingValueText, unit: "мс", icon: "network", color: .green)
                LargeMetricCell(title: "Джиттер", value: data.jitterValueText, unit: "мс", icon: "waveform.path.ecg", color: .orange)
            }

            Divider()
                .background(Color.white.opacity(0.15))

            // Статус целевых DNS-узлов
            VStack(alignment: .leading, spacing: 6) {
                Text("МОНИТОРИНГ УЗЛОВ И DNS")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.5))
                    .tracking(0.5)

                if data.dnsHosts.isEmpty {
                    // Раньше здесь всегда писалось «1.1.1.1, 8.8.8.8, Шлюз LAN онлайн», даже без единой проверки
                    Text("Нет данных о проверках узлов — откройте KAP")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(data.dnsHosts.prefix(4)) { host in
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(data.isStale ? Color.gray : (host.isOK ? Color.green : Color.red))
                                    .frame(width: 6, height: 6)
                                Text(host.name)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text(data.isStale ? "—" : (host.latencyMs.map { String(format: "%.0f мс", $0) } ?? "—"))
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
            }

            Spacer()

            // Нижняя плашка времени обновления
            HStack {
                Text(data.lastUpdated == Date.distantPast
                     ? "Обновлено: —"
                     : "Обновлено: \(data.lastUpdated.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                Spacer()
                Text("KAP 2026")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.cyan.opacity(0.8))
            }
        }
        .padding(14)
    }
}

private struct LargeMetricCell: View {
    let title: String
    let value: String
    let unit: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(unit)
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - 4. Виджеты экрана блокировки (Accessory Widgets)

private struct AccessoryCircularView: View {
    let data: NetPulseWidgetData

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: verdict(of: data)?.symbolName ?? "bolt.fill")
                    .font(.system(size: 10, weight: .bold))
                Text(data.formattedPing)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text("мс")
                    .font(.system(size: 8, weight: .bold))
            }
        }
    }
}

private struct AccessoryRectangularView: View {
    let data: NetPulseWidgetData
    var isRefreshing = false

    /// Скорость показываем, только если её уже измеряли (в приложении или кнопкой «Обновить»)
    private var hasSpeed: Bool {
        data.downloadSpeedMbps > 0 || data.uploadSpeedMbps > 0
    }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: verdict(of: data)?.symbolName ?? "bolt.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(isRefreshing ? "KAP · измеряю…" : "KAP · \(verdict(of: data)?.title ?? data.connectionType)")
                        .font(.system(size: 12, weight: .bold))
                        .lineLimit(1)
                }

                Text("Пинг \(data.formattedPing) · потери \(String(format: "%.0f", data.lossPercent))%")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if hasSpeed {
                    Text("↓ \(NetPulseWidgetData.speedText(data.downloadSpeedMbps, decimals: 0)) · ↑ \(NetPulseWidgetData.speedText(data.uploadSpeedMbps, decimals: 0)) Мбит/с")
                        .font(.system(size: 10, weight: .regular))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Тонкая линия пульса за текстом: ярче, пока идёт замер
            .background {
                WidgetPulseLine(data: data, isBusy: isRefreshing)
                    .frame(height: 28)
                    .opacity(isRefreshing ? 0.8 : 0.3)
            }

            // «Обновить»: проверка связи и замер скорости одним касанием, приложение не открывается
            Button(intent: WidgetCheckConnectionIntent()) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.2), in: Circle())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct AccessoryInlineView: View {
    let data: NetPulseWidgetData

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: verdict(of: data)?.symbolName ?? "bolt.fill")
            Text("\(verdict(of: data)?.title ?? "KAP") • \(data.formattedPing)")
                .monospacedDigit()
        }
    }
}

// MARK: - Главная декларация домашнего виджета WidgetKit

public struct NetPulseHomeScreenWidget: Widget {
    public let kind: String = "NetPulseHomeScreenWidget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NetPulseWidgetProvider()) { entry in
            NetPulseWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("KAP Монитор")
        .description("Живой статус сети, задержка RTT, скорость соединения и расход трафика.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
        .contentMarginsDisabled()
    }
}
