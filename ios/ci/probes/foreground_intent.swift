// Проба: команда без открытия приложения и запасной вариант «открыть приложение, если иначе нельзя».
import AppIntents

struct ProbeContinueError: AppIntent, ForegroundContinuableIntent {
    static let title: LocalizedStringResource = "Проба 1"
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        throw needsToContinueInForegroundError("Откройте приложение", alwaysConfirm: false)
    }
}

struct ProbeContinueRequest: AppIntent, ForegroundContinuableIntent {
    static let title: LocalizedStringResource = "Проба 2"
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await requestToContinueInForeground("Откройте приложение")
        return .result()
    }
}
