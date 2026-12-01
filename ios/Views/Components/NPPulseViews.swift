//
//  NPPulseViews.swift
//  NetPulse
//
//  Created for iOS (Swift 6.0+ / SwiftUI) - 2026.
//

import SwiftUI
import UIKit
import Foundation

// MARK: - Пульс сети на главном экране

/// «Пульс сети»: тонкая бегущая линия-кардиограмма за цифрами скорости. Цвет — качество связи, размах — скорость,
/// без связи — ровная красная линия. Пока идёт замер, линия ярче. Бежит только когда бесконечное движение
/// разрешено (нет «Уменьшения движения» и энергосбережения, приложение на экране); иначе стоит на месте.
///
/// Как устроена плавность. Линия рисуется один раз (с запасом в два удара) и склеивается в одну картинку на GPU,
/// а бежит она сдвигом этой картинки ровно на один удар: сдвиг считает система, а не приложение, поэтому он идёт
/// с частотой экрана (120 Гц на ProMotion) и почти не грузит процессор. Раньше линия пересчитывалась в коде 24 раза
/// в секунду, и на ProMotion это выглядело рывками.
struct NetworkPulseLine: View {
    let color: Color
    /// Размах ударов, 0...1
    let intensity: Double
    /// Нет связи: линия ровная
    var isFlat = false
    /// Идёт замер скорости: линия ярче и толще
    var isBusy = false

    @Environment(\.npContinuousMotion) private var continuous
    @State private var shifted = false

    /// Сколько ударов видно по ширине
    private static let visibleCycles = 2.5
    /// За сколько секунд линия сдвигается на один удар
    private static let cycleSeconds = 2.0

    var body: some View {
        GeometryReader { proxy in
            let cycleWidth = proxy.size.width / Self.visibleCycles
            line
                .frame(width: cycleWidth * (Self.visibleCycles + 2), height: proxy.size.height)
                .offset(x: shifted ? 0 : -cycleWidth)
        }
        .clipped()
        .mask(edgeFade)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            updateMotion()
        }
        .onChange(of: continuous) { _, _ in
            updateMotion()
        }
    }

    /// Линия шире видимой части на два удара: сдвиг на один удар возвращает картинку в то же положение
    private var line: some View {
        let amplitude = isFlat ? 0.02 : 0.35 + 0.65 * min(max(intensity, 0), 1)
        return ZStack {
            ECGShape(cycles: Self.visibleCycles + 2, phase: 0, amplitude: amplitude)
                .stroke(color.opacity(isBusy ? 0.4 : 0.22), style: StrokeStyle(lineWidth: isBusy ? 7 : 5, lineCap: .round, lineJoin: .round))
                .blur(radius: 3)
            ECGShape(cycles: Self.visibleCycles + 2, phase: 0, amplitude: amplitude)
                .stroke(color.opacity(isBusy ? 0.95 : 0.7), style: StrokeStyle(lineWidth: isBusy ? 2.5 : 2, lineCap: .round, lineJoin: .round))
        }
        .drawingGroup()
    }

    /// Запускает или останавливает бесконечный сдвиг
    private func updateMotion() {
        if continuous {
            guard !shifted else { return }
            withAnimation(.linear(duration: Self.cycleSeconds).repeatForever(autoreverses: false)) {
                shifted = true
            }
        } else {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                shifted = false
            }
        }
    }

    /// Края линии растворяются, чтобы она не упиралась в границы панели
    private var edgeFade: some View {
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
    }
}

// MARK: - Заставка при запуске

/// Было ли уже показано вступление в этом запуске приложения: корневой экран может пересоздаваться
@MainActor
private enum NPIntroState {
    static var played = false
}

/// Короткая заставка: линия-пульс рисуется слева направо и проявляется название. Не мешает: касания проходят
/// сквозь неё к приложению, сама она занимает около секунды и один раз за запуск. При «Уменьшении движения» не
/// показывается.
@MainActor
struct NPIntroOverlay: View {
    @Environment(\.npOneShotMotion) private var oneShot
    @State private var isActive = !NPIntroState.played && !NPMotionSwitches.allOff
    @State private var titleOpacity = 0.0

    var body: some View {
        if isActive && oneShot {
            ZStack {
                NPTheme.backgroundDeep.ignoresSafeArea()
                VStack(spacing: 18) {
                    NPIntroPulseLine()
                        .frame(width: 220, height: 70)
                    Text("KAP")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(NPTheme.textPrimary)
                        .opacity(titleOpacity)
                }
            }
            .transition(.opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                await play()
            }
        }
    }

    private func play() async {
        NPIntroState.played = true
        withAnimation(.easeOut(duration: 0.4).delay(0.3)) {
            titleOpacity = 1
        }
        try? await Task.sleep(for: .milliseconds(1100))
        withAnimation(.easeIn(duration: 0.3)) {
            isActive = false
        }
    }
}

// MARK: - Линия заставки на Core Animation

/// Линия-пульс заставки рисуется анимацией слоя (`strokeEnd`), которую ведёт сама система, а не приложение. Пока главный
/// поток занят запуском (карта, данные, подписка), кадры анимации всё равно идут плавно: раньше линия пересчитывалась
/// на каждом кадре в приложении и дёргалась.
private struct NPIntroPulseLine: UIViewRepresentable {
    func makeUIView(context: Context) -> NPIntroPulseLayerView {
        NPIntroPulseLayerView()
    }

    func updateUIView(_ uiView: NPIntroPulseLayerView, context: Context) {}
}

private final class NPIntroPulseLayerView: UIView {
    private let gradient = CAGradientLayer()
    private let line = CAShapeLayer()
    private var started = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false

        gradient.colors = [UIColor(NPTheme.accentPrimary).cgColor, UIColor(NPTheme.accentSoft).cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)

        line.fillColor = nil
        line.strokeColor = UIColor.black.cgColor
        line.lineWidth = 3
        line.lineCap = .round
        line.lineJoin = .round
        line.strokeEnd = 0
        gradient.mask = line
        layer.addSublayer(gradient)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) не используется")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
        line.frame = bounds
        line.path = ECGShape(cycles: 1.6, phase: 0.05, amplitude: 1, drawn: 1).path(in: bounds).cgPath
        startIfNeeded()
    }

    private func startIfNeeded() {
        guard !started, bounds.width > 1, window != nil else { return }
        started = true
        let animation = CABasicAnimation(keyPath: "strokeEnd")
        animation.fromValue = 0
        animation.toValue = 1
        animation.duration = 0.75
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        line.strokeEnd = 1
        line.add(animation, forKey: "draw")
    }
}
