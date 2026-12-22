import Foundation
import FreefallCore
import Testing
@testable import FreefallApp

@MainActor
@Suite struct CustomProviderTests {
    @Test func customProviderBuildsOpenAICompatibleSpecAndBrainEnvironment() {
        let suite = "CustomProviderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = AppState(store: defaults)

        state.provider = "Custom"
        state.model = "deepseek-chat"
        state.customBaseURL = " https://api.example.com/v1/ "

        #expect(state.providerSpec == "openai-compatible:deepseek-chat")
        #expect(state.brainEnvironment["FREEFALL_OPENAI_COMPATIBLE_BASE_URL"] == "https://api.example.com/v1")
        #expect(state.brainBaseURL(vendor: "openai-compatible") == "https://api.example.com/v1")
        #expect(state.customBaseURLProblem == nil)
    }

    @Test func pastedCustomURLsAreRepairedIntoTheBaseURL() {
        let suite = "CustomProviderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = AppState(store: defaults)
        state.provider = "Custom"

        state.customBaseURL = "api.example.com/v1"
        #expect(state.normalizedCustomBaseURL == "https://api.example.com/v1")
        #expect(state.customBaseURLProblem == nil)

        state.customBaseURL = "https://api.example.com/v1/chat/completions/"
        #expect(state.normalizedCustomBaseURL == "https://api.example.com/v1")
        #expect(state.customBaseURLProblem == nil)

        state.customBaseURL = "localhost:8000/v1/models/"
        #expect(state.normalizedCustomBaseURL == "http://localhost:8000/v1")
        #expect(state.customBaseURLProblem == nil)
    }

    @Test func customBaseURLRequiresHTTPSExceptForLoopback() {
        let suite = "CustomProviderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = AppState(store: defaults)
        state.provider = "Custom"

        state.customBaseURL = ""
        #expect(state.customBaseURLProblem != nil)
        state.customBaseURL = "http://api.example.com/v1"
        #expect(state.customBaseURLProblem != nil)
        state.customBaseURL = "http://127.0.0.1:8000/v1"
        #expect(state.customBaseURLProblem == nil)
        state.customBaseURL = "https://api.example.com/v1"
        #expect(state.customBaseURLProblem == nil)
    }
}
