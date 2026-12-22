import FreefallCore
import Testing
@testable import FreefallApp

/// Regression (#759): onboarding's Configure manually list was its own
/// hard-coded copy and left out DeepSeek, so a built-in key provider could not
/// be set up there and its key and model fields never showed.

@MainActor
@Test func everyKeyProviderCanBeConfiguredManuallyInOnboarding() {
    let offered = Set(OnboardingView.manualProviders.map(\.value))
    for provider in BrainLaunch.providers where provider.keyAccount != nil {
        #expect(offered.contains(provider.name), "\(provider.name) is missing from Configure manually")
    }
}

@MainActor
@Test func configureManuallyOffersDeepSeek() {
    #expect(OnboardingView.manualProviders.contains { $0.value == "DeepSeek" && $0.title == "DeepSeek" })
}

@MainActor
@Test func configureManuallyOffersCustomOpenAICompatibleProvider() {
    #expect(OnboardingView.manualProviders.contains { $0.value == "Custom" })
    #expect(BrainLaunch.provider(named: "Custom").vendor == "openai-compatible")
    #expect(BrainLaunch.provider(named: "Custom").keyAccount == "OPENAI_COMPATIBLE_API_KEY")
}

@MainActor
@Test func everyManualChoiceIsAKnownProvider() {
    let known = Set(BrainLaunch.providers.map(\.name))
    for choice in OnboardingView.manualProviders {
        #expect(known.contains(choice.value), "\(choice.value) is not in BrainLaunch.providers")
    }
}

@MainActor
@Test func customProviderFormPresentsAddressKeyAndModelTogether() async {
    let state = onboardingState()
    state.provider = "Custom"
    state.model = "deepseek-chat"
    state.agentAccounts = [.codex: .signedOut, .claude: .missing, .antigravity: .missing]
    let labels = await spoken(.agent, state).map(\.label)
    #expect(labels.contains("API base URL"))
    #expect(labels.contains("Custom provider API key"))
    #expect(labels.contains("Model name"))
    #expect(labels.contains("Fetch models"))
    #expect(labels.contains("Test and save key"))
}
