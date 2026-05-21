import Foundation

enum StudyMode: String, CaseIterable, Identifiable, Codable {
    case typeEnglish
    case typeRussian
    case multipleEnglish
    case multipleRussian
    case flashcard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .typeEnglish: return "Ввод EN"
        case .typeRussian: return "Ввод RU"
        case .multipleEnglish: return "Выбор EN"
        case .multipleRussian: return "Выбор RU"
        case .flashcard: return "Flash"
        }
    }
}

enum SessionMode: String, CaseIterable, Identifiable, Codable {
    case daily
    case due
    case mixed
    case new
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "Daily"
        case .due: return "Review"
        case .mixed: return "Mixed"
        case .new: return "New"
        case .all: return "All"
        }
    }
}

enum Grade: Int, Codable {
    case hard = 0
    case ok = 1
    case easy = 2
}

struct LexiCard: Identifiable, Codable, Equatable {
    var id = UUID()
    var english: String
    var russian: String
    var example: String
    var exampleRussian: String
    var tags: [String]
    var deck: String
    var note: String
    var collocations: String
    var irregular: String
    var alternatives: [String]
    var createdAt = Date()
    var archivedAt: Date?
    var srs = SRSState()
    var leech = LeechState()

    var isArchived: Bool {
        archivedAt != nil
    }

    static func sample(_ english: String, _ russian: String, deck: String, tags: [String] = [], example: String = "") -> LexiCard {
        LexiCard(
            english: english,
            russian: russian,
            example: example,
            exampleRussian: "",
            tags: tags,
            deck: deck,
            note: "",
            collocations: "",
            irregular: "",
            alternatives: []
        )
    }
}

struct SRSState: Codable, Equatable {
    var repetitions = 0
    var intervalDays = 0.0
    var ease = 2.5
    var dueAt = Date()
    var lastAt: Date?
}

struct LeechState: Codable, Equatable {
    var wrong = 0
    var seen = 0
    var isLeech = false
}

struct DailyProgress: Codable, Equatable {
    var dayKey: String
    var newDone = 0
    var reviewDone = 0

    var totalDone: Int { newDone + reviewDone }
}

struct LexiSettings: Codable, Equatable {
    var dailyNew = 10
    var dailyReview = 20
    var typoMode = "balanced"
    var ttsEnabled = true
    var multipleChoiceCount = 4
}

struct LexiStats: Codable, Equatable {
    var streak = 0
    var lastStudyDay: String?
    var totalAttempts = 0
    var totalCorrect = 0
}

struct LexiData: Codable, Equatable {
    var version = 1
    var cards: [LexiCard]
    var settings = LexiSettings()
    var stats = LexiStats()
    var daily = DailyProgress(dayKey: Date.lexiDayKey)

    static let starter = LexiData(cards: [
        .sample("resilient", "устойчивый", deck: "Core", tags: ["personality"], example: "She stayed resilient under pressure."),
        .sample("to postpone", "отложить", deck: "Core", tags: ["verbs"], example: "We had to postpone the meeting."),
        .sample("deadline", "срок сдачи", deck: "Work", tags: ["work"], example: "The deadline is tomorrow."),
        .sample("accurate", "точный", deck: "Core", tags: ["quality"], example: "The report is accurate."),
        .sample("to improve", "улучшать", deck: "Core", tags: ["verbs"], example: "Practice helps you improve.")
    ])
}

extension Date {
    static var lexiDayKey: String {
        let formatter = DateFormatter()
        formatter.calendar = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    static func lexiDayKey(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

struct LegacyLexiData: Decodable {
    var settings: LegacySettings?
    var stats: LegacyStats?
    var cards: [LegacyCard]

    var lexiData: LexiData {
        var converted = cards.compactMap(\.lexiCard)
        if converted.isEmpty {
            converted = LexiData.starter.cards
        }

        return LexiData(
            version: 1,
            cards: converted,
            settings: settings?.lexiSettings ?? LexiSettings(),
            stats: stats?.lexiStats ?? LexiStats(),
            daily: DailyProgress(dayKey: Date.lexiDayKey)
        )
    }
}

struct LegacySettings: Decodable {
    var tts: String?
    var mcqN: Int?
    var typo: String?
    var dailyNew: Int?
    var dailyReview: Int?

    var lexiSettings: LexiSettings {
        LexiSettings(
            dailyNew: dailyNew ?? 10,
            dailyReview: dailyReview ?? 20,
            typoMode: typo ?? "balanced",
            ttsEnabled: tts != "off",
            multipleChoiceCount: mcqN ?? 4
        )
    }
}

struct LegacyStats: Decodable {
    var streak: Int?
    var lastStudyDay: Double?
    var totalAttempts: Int?
    var totalCorrectChecks: Int?

    var lexiStats: LexiStats {
        LexiStats(
            streak: streak ?? 0,
            lastStudyDay: lastStudyDay.map { Date.lexiDayKey(from: Self.date(fromMilliseconds: $0)) },
            totalAttempts: totalAttempts ?? 0,
            totalCorrect: totalCorrectChecks ?? 0
        )
    }

    private static func date(fromMilliseconds milliseconds: Double) -> Date {
        Date(timeIntervalSince1970: milliseconds / 1000)
    }
}

struct LegacyCard: Decodable {
    var en: String?
    var ru: String?
    var ex: String?
    var exRu: String?
    var note: String?
    var tags: [String]?
    var deck: String?
    var collocations: String?
    var irregular: String?
    var alts: [String]?
    var createdAt: Double?
    var srs: LegacySRS?
    var leech: LegacyLeech?

    var lexiCard: LexiCard? {
        let english = (en ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !english.isEmpty else { return nil }

        var card = LexiCard(
            english: english,
            russian: ru ?? "",
            example: ex ?? "",
            exampleRussian: exRu ?? "",
            tags: tags ?? [],
            deck: (deck?.isEmpty == false ? deck : "General") ?? "General",
            note: note ?? "",
            collocations: collocations ?? "",
            irregular: irregular ?? "",
            alternatives: alts ?? []
        )
        card.createdAt = Self.date(fromMilliseconds: createdAt) ?? Date()
        card.srs = srs?.lexiSRS ?? SRSState()
        card.leech = leech?.lexiLeech ?? LeechState()
        return card
    }

    private static func date(fromMilliseconds milliseconds: Double?) -> Date? {
        guard let milliseconds, milliseconds > 0 else { return nil }
        return Date(timeIntervalSince1970: milliseconds / 1000)
    }
}

struct LegacySRS: Decodable {
    var reps: Int?
    var intervalDays: Double?
    var ease: Double?
    var dueAt: Double?
    var lastAt: Double?

    var lexiSRS: SRSState {
        SRSState(
            repetitions: reps ?? 0,
            intervalDays: intervalDays ?? 0,
            ease: ease ?? 2.5,
            dueAt: Self.date(fromMilliseconds: dueAt) ?? Date(),
            lastAt: Self.date(fromMilliseconds: lastAt)
        )
    }

    private static func date(fromMilliseconds milliseconds: Double?) -> Date? {
        guard let milliseconds, milliseconds > 0 else { return nil }
        return Date(timeIntervalSince1970: milliseconds / 1000)
    }
}

struct LegacyLeech: Decodable {
    var wrong: Int?
    var seen: Int?
    var isLeech: Bool?

    var lexiLeech: LeechState {
        LeechState(
            wrong: wrong ?? 0,
            seen: seen ?? 0,
            isLeech: isLeech ?? false
        )
    }
}
