import FreefallClient
import FreefallCore
import SwiftUI

enum CustomProviderFormStyle { case onboarding, settings }

private enum ModelFetchPhase: Equatable {
    case idle
    case loading
    case loaded
    case failed(String)
}

/// One coherent editor for an OpenAI-compatible third-party provider:
/// address, key and model in the order people have them, with examples,
/// URL repair, a connection check and one clear primary action.
struct CustomProviderForm: View {
    @ObservedObject var state: AppState
    let style: CustomProviderFormStyle

    @Environment(\.onboardingStatic) private var isStatic
    @ViewState private var keyDraft = KeychainDraft()
    @ViewState private var keyCheck: KeyCheckPhase = .idle
    @ViewState private var models: [String] = []
    @ViewState private var modelQuery = ""
    @ViewState private var modelPhase: ModelFetchPhase = .idle
    @ViewState private var modelFetchToken = UUID()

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
    private var filteredModels: [String] { ModelCatalog.filter(models, matching: modelQuery) }
    private var fetchKey: String? {
        let typed = keyDraft.value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty { return typed }
        if saved { return KeychainStore.read(account: account) }
        return nil
    }
    private var canFetchModels: Bool {
        !urlMissing && urlProblem == nil && fetchKey != nil && modelPhase != .loading
    }
    private var modelHint: String? {
        switch modelPhase {
        case .idle:
            if urlMissing { return L("Enter the API base URL, then fetch models.") }
            if urlProblem != nil { return nil }
            if fetchKey == nil { return L("Paste the API key to fetch models from the provider.") }
            return L("The model ID from your provider, for example deepseek-chat or gpt-4o-mini. You can fetch the list or type it.")
        case .loading:
            return L("Fetching models from %@…", normalizedURL)
        case .loaded:
            return nil
        case .failed:
            return nil
        }
    }
    private var modelError: String? {
        if case .failed(let message) = modelPhase { return message }
        return nil
    }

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
            field(L("Model"), hint: modelHint, error: modelError) { modelField }
            modelResults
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
                        resetModels()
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
                    Button(L("Replace")) { keyDraft.beginReplacement(); keyCheck = .idle; resetModels() }
                        .buttonStyle(OBTextButton(accent: true))
                        .obControl("Replace API key", hint: "Paste a new key for this provider.")
                } else {
                    Button(L("Replace")) { keyDraft.beginReplacement(); keyCheck = .idle; resetModels() }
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
                        .onChange(of: keyDraft.value) { _, _ in resetModels() }
                }
            }
            .frame(maxWidth: .infinity)
            .obControl("Custom provider API key", hint: "Pasted here and stored only in your login Keychain.")
        }
    }

    @ViewBuilder private var modelField: some View {
        HStack(spacing: 8) {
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

            if style == .onboarding {
                Button(modelPhase == .loading ? L("Fetching models…") : L("Fetch models"), action: fetchModels)
                    .buttonStyle(OBSecondaryButton())
                    .disabled(!canFetchModels)
                    .obControl("Fetch models", hint: "Calls the provider's /models endpoint, then lets you search and pick a model.")
            } else {
                Button(modelPhase == .loading ? L("Fetching models…") : L("Fetch models"), action: fetchModels)
                    .buttonStyle(.bordered)
                    .disabled(!canFetchModels)
                    .obControl("Fetch models", hint: "Calls the provider's /models endpoint, then lets you search and pick a model.")
            }
        }
    }

    @ViewBuilder private var modelResults: some View {
        if modelPhase == .loaded {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(helpColor)
                    Group {
                        if isStatic && style == .onboarding {
                            OBFieldLook(text: modelQuery.isEmpty ? L("Search models") : modelQuery,
                                        placeholder: modelQuery.isEmpty)
                        } else {
                            TextField(L("Search models"), text: $modelQuery)
                                .textFieldStyle(.plain)
                                .font(.body)
                        }
                    }
                    if !modelQuery.isEmpty {
                        Button { modelQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(helpColor)
                        }
                        .buttonStyle(.plain)
                        .obControl("Clear model search", hint: "Shows every fetched model again.")
                    }
                }
                .padding(.horizontal, 8).frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(style == .onboarding ? OB.surface : P.surface))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(style == .onboarding ? OB.line : P.hairline, lineWidth: 1))
                .obControl("Search models", hint: "Type part of a model ID to filter the fetched list.")

                if filteredModels.isEmpty {
                    Text(L("No models match “%@”.", modelQuery.trimmingCharacters(in: .whitespacesAndNewlines)))
                        .font(helpFont).foregroundStyle(helpColor)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(L("%ld models", filteredModels.count)).font(helpFont).foregroundStyle(helpColor)
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(filteredModels, id: \.self) { id in
                                modelRow(id)
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                    .background(RoundedRectangle(cornerRadius: 8).fill(style == .onboarding ? OB.surface : P.surface))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(style == .onboarding ? OB.line : P.hairline, lineWidth: 1))
                }
            }
        }
    }

    private func modelRow(_ id: String) -> some View {
        let selected = state.model == id
        return Button {
            state.model = id
            state.applyBrainSettings()
        } label: {
            HStack(spacing: 8) {
                Text(id).font(fieldFont).foregroundStyle(style == .onboarding ? OB.ink : P.ink)
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(okColor)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 5)
                .fill(selected ? (style == .onboarding ? OB.cardOn : P.canopy.opacity(0.12)) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .obControl(L("Choose model %@", id), hint: "Selects this model ID and applies it.")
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

    private func resetModels() {
        modelFetchToken = UUID()
        modelPhase = .idle
        models = []
        modelQuery = ""
    }

    private func fetchModels() {
        guard canFetchModels, let key = fetchKey else { return }
        let base = normalizedURL
        let token = UUID()
        modelFetchToken = token
        modelPhase = .loading
        modelQuery = ""
        Task { @MainActor in
            let cleartext = ProcessInfo.processInfo.environment["FREEFALL_ALLOW_CLEARTEXT_BASE_URL"] == "1"
            guard let request = KeyCheck.request(provider: "Custom", key: key, baseURL: base,
                                                 allowCleartext: cleartext) else {
                if modelFetchToken == token { modelPhase = .failed(L("Could not reach the provider. Check the address and network.")) }
                return
            }
            let session = URLSession(configuration: .ephemeral)
            defer { session.finishTasksAndInvalidate() }
            do {
                let (data, response) = try await session.data(for: request)
                guard modelFetchToken == token else { return }
                guard let http = response as? HTTPURLResponse else {
                    modelPhase = .failed(L("Could not reach the provider. Check the address and network."))
                    return
                }
                switch http.statusCode {
                case 200..<300:
                    break
                case 401, 403:
                    modelPhase = .failed(L("The provider refused the API key while fetching models."))
                    return
                default:
                    modelPhase = .failed(L("The provider returned HTTP %ld while fetching models.", http.statusCode))
                    return
                }
                do {
                    models = try ModelCatalog.parse(data)
                    modelPhase = .loaded
                } catch {
                    modelPhase = .failed(L("The provider returned an unexpected model list."))
                }
            } catch {
                if modelFetchToken == token {
                    modelPhase = .failed(L("Could not reach the provider. Check the address and network."))
                }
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
