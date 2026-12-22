import Foundation

/// Looks up a Simplified Chinese string in the app bundle. The English source
/// string is the stable key, so tests and non-localized builds keep the
/// original wording when the language bundle is not present.
public func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: "Localizable")
}

/// Same lookup with a fallback for punctuation or helper words that should
/// keep their English form when no translation bundle is loaded.
public func L(_ key: String, default fallback: String) -> String {
    let value = Bundle.main.localizedString(forKey: key, value: "__freefall_missing__", table: "Localizable")
    return value == "__freefall_missing__" ? fallback : value
}

/// Localized format string with arguments, using the English source text as
/// the key and fallback.
public func L(_ format: String, _ args: CVarArg...) -> String {
    String(format: L(format), arguments: args)
}
