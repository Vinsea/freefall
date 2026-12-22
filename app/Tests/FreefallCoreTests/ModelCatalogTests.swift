import Foundation
import Testing
@testable import FreefallCore

@Test func modelCatalogParsesStandardOpenAIListAndSortsUniqueIDs() throws {
    let json = """
    {"object":"list","data":[
      {"id":"z-model","object":"model"},
      {"id":"a-model","object":"model"},
      {"id":"z-model","object":"model"}
    ]}
    """
    let models = try ModelCatalog.parse(Data(json.utf8))
    #expect(models == ["a-model", "z-model"])
}

@Test func modelCatalogAcceptsCommonProviderVariants() throws {
    #expect(try ModelCatalog.parse(Data(#"{"models":[{"name":"qwen-plus"},{"id":"deepseek-chat"}]}"#.utf8))
            == ["deepseek-chat", "qwen-plus"])
    #expect(try ModelCatalog.parse(Data(#"["gpt-4o-mini","claude-sonnet"]"#.utf8))
            == ["claude-sonnet", "gpt-4o-mini"])
}

@Test func modelCatalogRejectsMissingOrEmptyLists() {
    #expect(throws: ModelCatalog.ParseError.invalidResponse) {
        try ModelCatalog.parse(Data(#"{"object":"list"}"#.utf8))
    }
    #expect(throws: ModelCatalog.ParseError.empty) {
        try ModelCatalog.parse(Data(#"{"data":[]}"#.utf8))
    }
}

@Test func modelCatalogSearchIsCaseInsensitiveAndAcceptsMultipleTerms() {
    let models = ["gpt-4o-mini", "gpt-4.1", "DeepSeek-Chat", "qwen3.8-omni-flash"]
    #expect(ModelCatalog.filter(models, matching: "") == models)
    #expect(ModelCatalog.filter(models, matching: "GPT 4O") == ["gpt-4o-mini"])
    #expect(ModelCatalog.filter(models, matching: "deepseek") == ["DeepSeek-Chat"])
    #expect(ModelCatalog.filter(models, matching: "omni qwen") == ["qwen3.8-omni-flash"])
    #expect(ModelCatalog.filter(models, matching: "missing").isEmpty)
}
