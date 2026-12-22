import FreefallClient
import FreefallCore
import SwiftUI

enum CustomProviderFormStyle { case onboarding, settings }

/// One coherent editor for an OpenAI-compatible third-party provider:
/// address, key and model in the order people have them, with examples,
/// URL repair, a connection check and one clear primary action.
struct CustomProviderForm: View {
    @ObservedObject var state: AppState
    let style: CustomProviderFormStyle

    @Environment(\.onboardingStatic) private var isStatic
    @ViewState private var keyDraft = KeychainDraft()
    @ViewState private var keyCheck: KeyCheckPhase = .idle

    private let account = "OPENAI_COMPATIBLE_API_KEY"

    private var saved: Bool { state.keyIsSaved(account) }
    private var rawURL: String { state.customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var normalizedURL: String { state.normalizedCustomBaseURL }
    private var urlMissing: Bool { normalizedURL.isEmpty }
    private var urlProblem: String? { urlMissing ? nil : state.customBaseURLProblem }
    private var normalizedNote: String? {
        guard !rawURL.isEmpty, normalizedURL != rawURL else { return nil }
        return L("Will use %@", normalizedURL)
    }
    private var canTest: Bool { !urlMissing && urlProblem == nil && keyDraft.canSave }

    private var labelFont: Font {
        style == .onboarding ? .system(.callout, weight: .semibold) : .system(size: 12, weight: .semibold)
    }
    private var helpFont: Font {
        style == .onboarding ? .callout : .system(size: 12)
    }
    private var labelColor: Color { style == .onboarding ? OB.ink2 : P.ink2 }
    private var helpColor: Color { style == .onboarding ? OB.ink2 : P.ink2 }
    private var errorColor: Color { style == .onboarding ? OB.accentText : P.cutaway }
    private var okColor: Color { style == .onboarding ? OB.ok : P.landed }
    private var fieldFont: Font { .system(.body, design: .monospaced) }

    var body: some View {
        if style == .settings {
            content
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(P.surfaceSunken))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(P.hairline, lineWidth: 0.5))
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            field(L("API base URL"), hint: baseURLHint, error: urlProblem) { baseURLField }
            field(L("API key"), hint: L("Paste the provider's key. It stays in your login Keychain, never in a file.")) { keyField }
            field(L("Model"), hint: L("The model ID from your provider, for example deepseek-chat or gpt-4o-mini.")) { modelField }
            actionArea
        }
    }

    @ViewBuilder
    private func field<Content: View>(_ title: String, hint: String?, error: String? = nil,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(labelFont).foregroundStyle(labelColor)
            content()
            if let error {
                Text(error).font(helpFont).foregroundStyle(errorColor)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let hint {
                Text(hint).font(helpFont).foregroundStyle(helpColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var baseURLHint: String {
        if let normalizedNote { return normalizedNote }
        return L("Usually ends in /v1. A missing https:// or a pasted /chat/completions suffix is fixed automatically.")
    }

    @ViewBuilder private var baseURLField: some View {
        Group {
            if isStatic && style == .onboarding {
                OBFieldLook(text: rawURL.isEmpty ? "https://api.example.com/v1" : rawURL,
                            placeholder: rawURL.isEmpty, mono: true)
            } else {
                TextField("https://api.example.com/v1", text: $state.customBaseURL)
                    .textFieldStyle(.roundedBorder)
                    .font(fieldFont)
                    .onSubmit { state.applyBrainSettings() }
                    .onChange(of: state.customBaseURL) { _, _ in
                        keyCheck = .idle
                        state.customBaseURLChanged()
                    }
            }
        }
        .frame(maxWidth: .infinity)
        .obControl("API base URL",
                   hint: "The OpenAI-compatible API endpoint, for example https://api.example.com/v1. Missing https:// and a pasted /chat/completions suffix are fixed automatically.")
    }

    @ViewBuilder private var keyField: some View {
        if saved && !keyDraft.replacing {
            HStack(spacing: 8) {
                if style == .onboarding {
                    OBStatusTag(on: true, onText: "Saved in Keychain")
                        .obLabel(L("Custom provider API key: saved in Keychain"))
                } else {
                    Label(L("Saved in Keychain"), systemImage: "checkmark.circle.fill")
                        .font(T.callout).foregroundStyle(okColor)
                }
                Spacer(minLength: 4)
                if style == .onboarding {
                    Button(L("Replace")) { keyDraft.beginReplacement(); keyCheck = .idle }
                        .buttonStyle(OBTextButton(accent: true))
                        .obControl("Replace API key", hint: "Paste a new key for this provider.")
                } else {
                    Button(L("Replace")) { keyDraft.beginReplacement(); keyCheck = .idle }
                        .buttonStyle(.link)
                        .obControl("Replace API key", hint: "Paste a new key for this provider.")
                }
            }
        } else {
            Group {
                if isStatic && style == .onboarding {
                    OBFieldLook(text: L("Paste your API key"), placeholder: true)
                } else {
                    SecureField(L("Paste your API key"), text: $keyDraft.value)
                        .textFieldStyle(.roundedBorder)
                        .font(.body)
                        .onSubmit(testAndSave)
                }
            }
            .frame(maxWidth: .infinity)
            .obControl("Custom provider API key", hint: "Pasted here and stored only in your login Keychain.")
        }
    }

    @ViewBuilder private var modelField: some View {
        Group {
            if isStatic && style == .onboarding {
                OBFieldLook(text: state.model, mono: true)
            } else {
                TextField("deepseek-chat / gpt-4o-mini", text: $state.model)
                    .textFieldStyle(.roundedBorder)
                    .font(fieldFont)
                    .onSubmit { state.applyBrainSettings() }
            }
        }
        .frame(maxWidth: .infinity)
        .obControl("Model name", hint: "The model ID from your provider, for example deepseek-chat or gpt-4o-mini. Press Return to apply.")
    }

    @ViewBuilder private var actionArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !saved || keyDraft.replacing {
                HStack(spacing: 10) {
                    if style == .onboarding {
                        Button(keyCheck == .checking ? L("Testing…") : L("Test and save"), action: testAndSave)
                            .buttonStyle(OBSecondaryButton())
                            .disabled(!canTest || keyCheck == .checking)
                            .obControl("Test and save key", hint: "Asks the provider whether the API address and key work, then saves the key to the login Keychain.")
                    } else {
                        Button(keyCheck == .checking ? L("Testing…") : L("Test and save"), action: testAndSave)
                            .buttonStyle(.borderedProminent)
                            .tint(P.canopy)
                            .disabled(!canTest || keyCheck == .checking)
                            .obControl("Test and save key", hint: "Asks the provider whether the API address and key work, then saves the key to the login Keychain.")
                    }
                    if let why = disabledReason {
                        Text(why).font(helpFont).foregroundStyle(helpColor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if case .done(let verdict) = keyCheck {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Label(L(verdict.message), systemImage: verdict.saves ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(helpFont)
                        .foregroundStyle(verdict.saves ? okColor : errorColor)
                        .fixedSize(horizontal: false, vertical: true)
                        .obLabel(verdict.message)
                    if !verdict.saves && keyDraft.canSave {
                        if style == .onboarding {
                            Button(L("Save without testing"), action: saveWithoutTesting)
                                .buttonStyle(OBTextButton(accent: true))
                                .obControl("Save without testing", hint: "Saves this key to the login Keychain without checking it with the provider.")
                        } else {
                            Button(L("Save without testing"), action: saveWithoutTesting)
                                .buttonStyle(.link)
                                .obControl("Save without testing", hint: "Saves this key to the login Keychain without checking it with the provider.")
                        }
                    }
                }
            }
            if keyDraft.saveFailed {
                Label(L("Could not save to Keychain. Try again."), systemImage: "exclamationmark.triangle.fill")
                    .font(helpFont).foregroundStyle(errorColor)
                    .fixedSize(horizontal: false, vertical: true)
                    .obLabel("Could not save to Keychain. Try again.")
            }
        }
    }

    private var disabledReason: String? {
        guard keyCheck != .checking else { return nil }
        if urlMissing { return L("Enter the API base URL first.") }
        if urlProblem != nil { return nil }  // already shown under the address field
        if !keyDraft.canSave { return L("Paste the API key to test the connection.") }
        return L("Tests the address and key once, then saves the key to your login Keychain.")
    }

    private func testAndSave() {
        guard canTest, keyCheck != .checking else { return }
        let key = keyDraft.value
        keyCheck = .checking
        Task { @MainActor in
            let cleartext = ProcessInfo.processInfo.environment["FREEFALL_ALLOW_CLEARTEXT_BASE_URL"] == "1"
            let verdict = await KeyCheck.check(provider: "Custom", key: key,
                                               baseURL: state.brainBaseURL(vendor: "openai-compatible"),
                                               allowCleartext: cleartext, send: Self.send)
            guard state.provider == "Custom", keyDraft.value == key else { return }
            keyCheck = .done(verdict)
            if verdict.saves { persist(key) }
        }
    }

    private func saveWithoutTesting() {
        guard keyDraft.canSave, !urlMissing, urlProblem == nil else { return }
        if persist(keyDraft.value) { keyCheck = .done(.notVerified) }
    }

    @discardableResult
    private func persist(_ key: String) -> Bool {
        guard keyDraft.save(using: { KeychainStore.save($0, account: account) }) else { return false }
        state.keySaved(account: account)
        return true
    }

    private static func send(_ request: URLRequest) async -> Int? {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (_, response) = try? await session.data(for: request) else { return nil }
        return (response as? HTTPURLResponse)?.statusCode
    }
}
