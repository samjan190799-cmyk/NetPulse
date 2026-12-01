//
//  YandexStickyBannerView.swift
//  NetPulse
//
//  Created for iOS (Swift 6.0+ / SwiftUI / Yandex Mobile Ads SDK 8) - 2026.
//

import SwiftUI

/// Единственный рекламный баннер на экране: закреплён над системным таб-баром (на главном экране — внутри нижней
/// панели). Пока объявления нет, места не занимает. Своей кнопки «скрыть» у баннера нет: крестик рядом с рекламой
/// путают с кнопкой закрытия самого объявления и нажимают по ошибке. Рекламу отключает подписка PRO.
@MainActor
struct YandexStickyBannerView: View {
    /// Высота баннера 320×50 вместе с тонкой разделительной линией сверху
    static let height: CGFloat = YandexAdConfig.bannerHeight + 1

    private let manager = YandexAdManager.shared
    private let reservesSpace: Bool
    @State private var isLoaded = false

    /// `reservesSpace`: баннер стоит поверх экрана вкладки (не в панели), поэтому экраны вкладок на его высоту
    /// сдвигают своё содержимое (см. `reservesStickyBannerSpace`), иначе баннер закрывал бы низ списка
    init(reservesSpace: Bool = false) {
        self.reservesSpace = reservesSpace
    }

    var body: some View {
        if manager.canShowAds {
            VStack(spacing: 0) {
                if isLoaded {
                    // Тонкая разделительная световая линия
                    Rectangle()
                        .fill(NPTheme.border)
                        .frame(height: 1)
                }

                YandexBannerSlot(isLoaded: $isLoaded)
                    .frame(maxWidth: .infinity)
                    .background {
                        if isLoaded {
                            NPTheme.backgroundDeep.opacity(0.95)
                                .background(.ultraThinMaterial)
                        }
                    }
            }
            .onChange(of: isLoaded) { _, loaded in
                if reservesSpace {
                    StickyBannerState.shared.isShown = loaded
                }
            }
            .onDisappear {
                if reservesSpace {
                    StickyBannerState.shared.isShown = false
                }
            }
        }
    }
}

// MARK: - Место под баннер

/// Занял ли закреплённый баннер место над таб-баром. Экраны вкладок отступают на его высоту, чтобы он не
/// закрывал содержимое.
@Observable
@MainActor
final class StickyBannerState {
    static let shared = StickyBannerState()
    var isShown = false
    private init() {}
}

@MainActor
private struct StickyBannerInset: ViewModifier {
    private let state = StickyBannerState.shared

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: state.isShown ? YandexStickyBannerView.height : 0)
        }
    }
}

extension View {
    /// Содержимое экрана вкладки не уходит под закреплённый рекламный баннер
    func reservesStickyBannerSpace() -> some View {
        modifier(StickyBannerInset())
    }
}
