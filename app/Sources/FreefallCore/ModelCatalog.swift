import Foundation

/// Parses and searches the model list an OpenAI-compatible provider returns
/// from `GET <base URL>/models`.
public enum ModelCatalog {
    public enum ParseError: Error, Equatable {
        case invalidResponse
        case empty
    }

    /// Accepts the standard OpenAI shape (`{"data":[{"id":"..."}]}`) and the
    /// common variants (`{"models":[...]}`, string entries, or a bare array).
    public static func parse(_ data: Data) throws -> [String] {
        let root = try JSONSerialization.jsonObject(with: data)
        let rows: [Any]
        if let object = root as? [String: Any] {
            if let list = object["data"] as? [Any] {
                rows = list
            } else if let list = object["models"] as? [Any] {
                rows = list
            } else {
                throw ParseError.invalidResponse
            }
        } else if let list = root as? [Any] {
            rows = list
        } else {
            throw ParseError.invalidResponse
        }

        let ids = rows.compactMap { row -> String? in
            if let id = row as? String { return id }
            guard let object = row as? [String: Any] else { return nil }
            return (object["id"] as? String) ?? (object["name"] as? String) ?? (object["model"] as? String)
        }
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

        let unique = Array(Set(ids)).sorted { $0.caseInsensitiveCompare($1) == .orderedAscending }
        guard !unique.isEmpty else { throw ParseError.empty }
        return unique
    }

    /// Case-insensitive substring search. Every whitespace-separated term must
    /// appear, so "gpt 4o" finds "gpt-4o-mini".
    public static func filter(_ models: [String], matching query: String) -> [String] {
        let terms = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return models }
        return models.filter { model in
            let lower = model.lowercased()
            return terms.allSatisfy { lower.contains($0) }
        }
    }
}
