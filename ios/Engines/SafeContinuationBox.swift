//
//  SafeContinuationBox.swift
//  NetPulse
//
//  Однократное возобновление CheckedContinuation из любого потока. Вынесено из NetworkDiagnostics.swift, чтобы
//  входить и в приложение, и в расширение виджетов (им нужен движок замера скорости).
//

import Foundation

/// Потокобезопасный бокс однократного возобновления CheckedContinuation
public final class SafeContinuationBox<T: Sendable>: @unchecked Sendable {
    private var isResumed = false
    private let lock = NSLock()
    nonisolated(unsafe) private var continuation: CheckedContinuation<T, Never>?

    public init(_ continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    public func resumeOnce(_ value: T) {
        lock.lock()
        defer { lock.unlock() }
        if !isResumed {
            isResumed = true
            continuation?.resume(returning: value)
            continuation = nil
        }
    }
}
