//
//  ECGShape.swift
//  NetPulse
//
//  Линия-кардиограмма: общая для приложения (бегущая линия на главном экране, заставка) и виджетов.
//  Только SwiftUI и Foundation, поэтому файл входит и в приложение, и в расширение виджетов.
//

import SwiftUI
import Foundation

// MARK: - Линия-кардиограмма

/// Линия «пульса»: повторяющийся удар, как на кардиограмме. Из неё сделаны и бегущая линия на главном экране,
/// и заставка при запуске.
struct ECGShape: Shape {
    /// Сколько ударов помещается по ширине
    var cycles: Double = 2.5
    /// Сдвиг волны в долях периода: растёт со временем, и линия бежит вправо
    var phase: Double = 0
    /// Размах ударов, 0...1 (1 — почти до верхнего края)
    var amplitude: Double = 1
    /// Какая часть линии нарисована слева направо, 0...1 (для заставки)
    var drawn: Double = 1

    var animatableData: Double {
        get { drawn }
        set { drawn = newValue }
    }

    /// Форма одного удара: небольшой зубец, острый пик с провалами по бокам и пологая волна
    nonisolated static func wave(_ position: Double) -> Double {
        func bump(_ center: Double, _ width: Double, _ height: Double) -> Double {
            let distance = (position - center) / width
            return height * exp(-distance * distance)
        }
        return bump(0.18, 0.045, 0.14)
            + bump(0.31, 0.012, -0.16)
            + bump(0.345, 0.014, 1.0)
            + bump(0.385, 0.014, -0.3)
            + bump(0.62, 0.07, 0.22)
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 1, rect.height > 1 else { return path }

        let steps = max(2, Int(rect.width / 2))
        let lastStep = Int((Double(steps) * min(max(drawn, 0), 1)).rounded())
        guard lastStep >= 1 else { return path }

        let baseline = rect.minY + rect.height * 0.68
        let reach = rect.height * 0.62 * CGFloat(min(max(amplitude, 0), 1))

        for step in 0...lastStep {
            let fraction = Double(step) / Double(steps)
            var position = fraction * cycles - phase
            position -= floor(position)
            let x = rect.minX + rect.width * CGFloat(fraction)
            let y = baseline - CGFloat(Self.wave(position)) * reach
            if step == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }
}
