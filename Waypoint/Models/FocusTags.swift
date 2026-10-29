import Foundation

/// Additive data fields keep existing stores readable without introducing relationships.
enum FocusTags {
    static func normalized(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.compactMap { value in
            let name = String(value.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "#"))).prefix(24))
            guard !name.isEmpty, seen.insert(name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))).inserted else { return nil }
            return name
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
    static func matches(_ lhs: String, _ rhs: String) -> Bool { lhs.compare(rhs, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    static func decode(_ data: Data) -> [String] { normalized((try? JSONDecoder().decode([String].self, from: data)) ?? []) }
    static func encode(_ names: [String]) -> Data { (try? JSONEncoder().encode(normalized(names))) ?? Data() }
}

enum GoalIcons {
    static let all = ["flag.fill", "book.closed.fill", "laptopcomputer", "briefcase.fill", "graduationcap.fill", "pencil", "heart.fill", "figure.run", "music.note", "paintbrush.fill", "leaf.fill", "star.fill"]
    static let labels = ["flag.fill": "깃발", "book.closed.fill": "책", "laptopcomputer": "개발", "briefcase.fill": "업무", "graduationcap.fill": "학습", "pencil": "글쓰기", "heart.fill": "마음", "figure.run": "운동", "music.note": "음악", "paintbrush.fill": "그림", "leaf.fill": "생활", "star.fill": "별"]
    static func valid(_ name: String) -> String { all.contains(name) ? name : "flag.fill" }
}
