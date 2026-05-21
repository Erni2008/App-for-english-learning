import Foundation
import SwiftUI
import AVFoundation

@MainActor
final class LexiCoreStore: ObservableObject {
    @Published var data = LexiData.starter
    @Published var selectedTab = "practice"
    @Published var studyMode: StudyMode = .typeEnglish
    @Published var sessionMode: SessionMode = .daily
    @Published var selectedDeck = "__all__"
    @Published var tagFilter = ""
    @Published var searchText = ""
    @Published var libraryScope = "active"
    @Published var currentCard: LexiCard?
    @Published var queue: [LexiCard] = []
    @Published var answerText = ""
    @Published var isAnswerVisible = false
    @Published var checkMessage = ""
    @Published var choices: [String] = []
    @Published var editingCard: LexiCard?
    @Published var toast = ""

    private let fileName = "lexicore-data.json"
    private let bundledSeedName = "lexicore_pro_2026-05-19"
    private let speaker = AVSpeechSynthesizer()

    var dataURL: URL {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return directory.appending(path: fileName)
    }

    var decks: [String] {
        Array(Set(activeCards.map { $0.deck.isEmpty ? "General" : $0.deck })).sorted()
    }

    var activeCards: [LexiCard] { data.cards.filter { !$0.isArchived } }
    var activeCount: Int { activeCards.count }
    var archivedCount: Int { data.cards.filter(\.isArchived).count }
    var dueCount: Int { activeCards.filter(isDue).count }
    var newCount: Int { activeCards.filter(isNew).count }
    var leechCount: Int { activeCards.filter { $0.leech.isLeech }.count }
    var planTotal: Int { data.settings.dailyNew + data.settings.dailyReview }
    var planProgress: Double {
        guard planTotal > 0 else { return 1 }
        return min(1, Double(data.daily.totalDone) / Double(planTotal))
    }
    var accuracyText: String {
        guard data.stats.totalAttempts > 0 else { return "-" }
        let percent = Int((Double(data.stats.totalCorrect) / Double(data.stats.totalAttempts) * 100).rounded())
        return "\(percent)%"
    }
    var accuracyProgress: Double {
        guard data.stats.totalAttempts > 0 else { return 0 }
        return min(1, Double(data.stats.totalCorrect) / Double(data.stats.totalAttempts))
    }
    var studyHeadline: String {
        if data.daily.totalDone >= planTotal && planTotal > 0 {
            return "План на сегодня закрыт"
        }
        if dueCount > 0 {
            return "Начни с повторения"
        }
        if newCount > 0 {
            return "Добавь новые слова в память"
        }
        return "База готова к практике"
    }
    var studySubheadline: String {
        "New \(data.daily.newDone)/\(data.settings.dailyNew) · Review \(data.daily.reviewDone)/\(data.settings.dailyReview)"
    }
    var reviewProgress: Double {
        guard data.settings.dailyReview > 0 else { return 1 }
        return min(1, Double(data.daily.reviewDone) / Double(data.settings.dailyReview))
    }
    var newProgress: Double {
        guard data.settings.dailyNew > 0 else { return 1 }
        return min(1, Double(data.daily.newDone) / Double(data.settings.dailyNew))
    }
    var nextDueText: String {
        let next = activeCards
            .filter { !isNew($0) }
            .map(\.srs.dueAt)
            .min()
        guard let next else { return "нет повторений" }
        if next <= Date() { return "сейчас" }
        return next.formatted(date: .omitted, time: .shortened)
    }

    var filteredLibrary: [LexiCard] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let scopedCards = data.cards.filter { card in
            switch libraryScope {
            case "archived": return card.isArchived
            case "all": return true
            default: return !card.isArchived
            }
        }
        guard !needle.isEmpty else { return scopedCards.sorted(by: librarySort) }
        return scopedCards.filter { card in
            ([card.english, card.russian, card.deck, card.example, card.exampleRussian, card.note, card.collocations, card.irregular] + card.tags + card.alternatives)
                .joined(separator: " ")
                .lowercased()
                .contains(needle)
        }
        .sorted(by: librarySort)
    }

    func load() {
        resetDailyIfNeeded()
        guard let raw = try? Data(contentsOf: dataURL),
              let decoded = decodeLexiData(from: raw) else {
            if let seeded = bundledSeedData() {
                data = seeded
            }
            persist()
            buildQueue()
            return
        }
        data = decoded
        mergeBundledSeedIfNeeded()
        resetDailyIfNeeded()
        persist()
        buildQueue()
    }

    func persist() {
        resetDailyIfNeeded()
        if let encoded = try? JSONEncoder.lexi.encode(data) {
            try? encoded.write(to: dataURL, options: [.atomic])
        }
    }

    func importData(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        guard let raw = try? Data(contentsOf: url),
              let decoded = decodeLexiData(from: raw) else {
            showToast("Не удалось импортировать JSON")
            return
        }
        let added = mergeImportedData(decoded, replaceSettings: true)
        resetDailyIfNeeded()
        persist()
        buildQueue()
        currentCard = nil
        showToast(added > 0 ? "Импортировано: \(added)" : "Все слова уже есть")
    }

    func exportData() -> URL {
        persist()
        return dataURL
    }

    func resetAll() {
        for index in data.cards.indices {
            data.cards[index].srs = SRSState()
            data.cards[index].leech = LeechState()
        }
        data.stats = LexiStats()
        data.daily = DailyProgress(dayKey: Date.lexiDayKey)
        currentCard = nil
        queue = []
        persist()
        buildQueue()
        showToast("Прогресс сброшен, словарь сохранён")
    }

    func buildQueue() {
        resetDailyIfNeeded()
        var cards = activeCards.filter(matchesDeckAndTags)
        switch sessionMode {
        case .daily:
            let day = data.daily
            let newLimit = max(0, data.settings.dailyNew - day.newDone)
            let reviewLimit = max(0, data.settings.dailyReview - day.reviewDone)
            let due = cards.filter { isDue($0) && !isNew($0) }.sorted { $0.srs.dueAt < $1.srs.dueAt }.prefix(reviewLimit)
            let fresh = cards.filter(isNew).sorted { $0.createdAt > $1.createdAt }.prefix(newLimit)
            cards = Array(due) + Array(fresh)
        case .due:
            cards = cards.filter(isDue).sorted { $0.srs.dueAt < $1.srs.dueAt }
        case .mixed:
            cards = cards.sorted { priority($0) > priority($1) }
        case .new:
            cards = cards.filter(isNew).sorted { $0.createdAt > $1.createdAt }
        case .all:
            cards = cards.sorted { $0.english < $1.english }
        }
        queue = cards.shuffled()
    }

    func nextCard() {
        if queue.isEmpty { buildQueue() }
        currentCard = queue.isEmpty ? nil : queue.removeFirst()
        answerText = ""
        checkMessage = ""
        isAnswerVisible = false
        rebuildChoices()
        if data.settings.ttsEnabled, let currentCard {
            speak(currentCard.english)
        }
    }

    func showAnswer() {
        isAnswerVisible = true
    }

    func checkTypedAnswer() {
        guard let card = currentCard else { return }
        let targets = expectedAnswers(for: card)
        let normalizedAnswer = normalize(answerText)
        let distances = targets.map { levenshtein(normalizedAnswer, normalize($0)) }
        let best = distances.min() ?? 99
        let threshold = typoThreshold(for: targets.map { $0.count }.max() ?? 0)
        let correct = targets.contains { normalize($0) == normalizedAnswer } || best <= threshold
        recordAttempt(cardID: card.id, correct: correct)
        isAnswerVisible = true
        checkMessage = correct ? "Верно" : "Ошибка: \(targets.joined(separator: " | "))"
        showToast(correct ? "Верно" : "Ошибка")
    }

    func choose(_ value: String) {
        guard let card = currentCard else { return }
        let correct = expectedAnswers(for: card).contains { normalize($0) == normalize(value) }
        recordAttempt(cardID: card.id, correct: correct)
        isAnswerVisible = true
        checkMessage = correct ? "Верно" : "Ошибка"
        showToast(checkMessage)
    }

    func grade(_ grade: Grade) {
        guard let card = currentCard, let index = data.cards.firstIndex(where: { $0.id == card.id }) else { return }
        updateStreak()
        let wasNew = isNew(data.cards[index])
        schedule(index: index, grade: grade)
        if grade == .hard, let updated = data.cards.first(where: { $0.id == card.id }) {
            queue.append(updated)
        }
        if wasNew { data.daily.newDone += 1 } else { data.daily.reviewDone += 1 }
        persist()
        buildQueue()
        nextCard()
    }

    func save(card: LexiCard) {
        var normalized = card
        if normalized.deck.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            normalized.deck = "General"
        }
        if !normalized.english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            normalized.archivedAt = nil
        }
        if let index = data.cards.firstIndex(where: { $0.id == normalized.id }) {
            data.cards[index] = normalized
        } else {
            data.cards.insert(normalized, at: 0)
        }
        editingCard = nil
        persist()
        buildQueue()
        showToast("Сохранено")
    }

    func delete(card: LexiCard) {
        guard let index = data.cards.firstIndex(where: { $0.id == card.id }) else { return }
        data.cards[index].archivedAt = Date()
        if currentCard?.id == card.id {
            currentCard = nil
        }
        editingCard = nil
        persist()
        buildQueue()
        showToast("Перемещено в архив")
    }

    func restore(card: LexiCard) {
        guard let index = data.cards.firstIndex(where: { $0.id == card.id }) else { return }
        data.cards[index].archivedAt = nil
        persist()
        buildQueue()
        showToast("Возвращено в повторение")
    }

    func resetSRS(card: LexiCard) {
        guard let index = data.cards.firstIndex(where: { $0.id == card.id }) else { return }
        data.cards[index].srs = SRSState()
        data.cards[index].leech = LeechState()
        persist()
        buildQueue()
        showToast("SRS сброшен")
    }

    func speak(_ text: String) {
        guard !text.isEmpty else { return }
        speaker.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.48
        speaker.speak(utterance)
    }

    private func matchesDeckAndTags(_ card: LexiCard) -> Bool {
        let deckMatches = selectedDeck == "__all__" || card.deck == selectedDeck
        let tags = tagFilter
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        guard deckMatches else { return false }
        guard !tags.isEmpty else { return true }
        let cardTags = Set(card.tags.map { $0.lowercased() })
        return tags.allSatisfy { cardTags.contains($0) }
    }

    private func isDue(_ card: LexiCard) -> Bool {
        card.srs.dueAt <= Date()
    }

    private func isNew(_ card: LexiCard) -> Bool {
        card.srs.repetitions == 0
    }

    private func priority(_ card: LexiCard) -> Double {
        (isDue(card) ? 1000 : 0) + (card.leech.isLeech ? 250 : 0) - card.srs.dueAt.timeIntervalSinceNow / 86_400
    }

    private func librarySort(_ lhs: LexiCard, _ rhs: LexiCard) -> Bool {
        if lhs.isArchived != rhs.isArchived {
            return !lhs.isArchived
        }
        return lhs.english.localizedCaseInsensitiveCompare(rhs.english) == .orderedAscending
    }

    private func expectedAnswers(for card: LexiCard) -> [String] {
        switch studyMode {
        case .typeEnglish, .multipleEnglish:
            return ([card.english] + card.alternatives).filter { !$0.isEmpty }
        case .typeRussian, .multipleRussian:
            return [card.russian].filter { !$0.isEmpty }
        case .flashcard:
            return []
        }
    }

    private func rebuildChoices() {
        guard let card = currentCard else {
            choices = []
            return
        }
        let correct = studyMode == .multipleRussian ? card.russian : card.english
        let pool = data.cards
            .filter { $0.id != card.id }
            .map { studyMode == .multipleRussian ? $0.russian : $0.english }
            .filter { !$0.isEmpty && $0 != correct }
            .shuffled()
        choices = ([correct] + pool.prefix(max(1, data.settings.multipleChoiceCount - 1))).shuffled()
    }

    private func recordAttempt(cardID: UUID, correct: Bool) {
        guard let index = data.cards.firstIndex(where: { $0.id == cardID }) else { return }
        data.cards[index].leech.seen += 1
        data.stats.totalAttempts += 1
        if correct {
            data.stats.totalCorrect += 1
        } else {
            data.cards[index].leech.wrong += 1
        }
        let wrong = data.cards[index].leech.wrong
        let seen = max(1, data.cards[index].leech.seen)
        data.cards[index].leech.isLeech = wrong >= 3 && Double(wrong) / Double(seen) >= 0.35
        persist()
    }

    private func schedule(index: Int, grade: Grade) {
        var card = data.cards[index]
        let oldEase = card.srs.ease
        switch grade {
        case .hard:
            card.srs.ease = max(1.3, oldEase - 0.22)
            card.srs.intervalDays = max(0.02, card.srs.intervalDays * 0.45)
        case .ok:
            card.srs.ease = max(1.3, oldEase)
            card.srs.intervalDays = card.srs.repetitions == 0 ? 1 : max(1, card.srs.intervalDays * card.srs.ease)
        case .easy:
            card.srs.ease = oldEase + 0.15
            card.srs.intervalDays = card.srs.repetitions == 0 ? 3 : max(2, card.srs.intervalDays * card.srs.ease * 1.35)
        }
        if card.leech.isLeech {
            card.srs.intervalDays = min(card.srs.intervalDays, 2)
        }
        card.srs.repetitions += 1
        card.srs.lastAt = Date()
        card.srs.dueAt = Date().addingTimeInterval(card.srs.intervalDays * 86_400)
        data.cards[index] = card
    }

    private func updateStreak() {
        let today = Date.lexiDayKey
        guard data.stats.lastStudyDay != today else { return }
        data.stats.streak += 1
        data.stats.lastStudyDay = today
    }

    private func resetDailyIfNeeded() {
        let today = Date.lexiDayKey
        if data.daily.dayKey != today {
            data.daily = DailyProgress(dayKey: today)
        }
    }

    private func typoThreshold(for length: Int) -> Int {
        switch data.settings.typoMode {
        case "strict": return length >= 8 ? 1 : 0
        case "lenient": return length >= 5 ? 2 : 1
        default: return length >= 7 ? 2 : (length >= 4 ? 1 : 0)
        }
    }

    private func normalize(_ value: String) -> String {
        value.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "ё", with: "е")
            .filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" }
    }

    private func decodeLexiData(from raw: Data) -> LexiData? {
        if let decoded = try? JSONDecoder.lexi.decode(LexiData.self, from: raw) {
            return decoded
        }
        if let legacy = try? JSONDecoder().decode(LegacyLexiData.self, from: raw) {
            return legacy.lexiData
        }
        return nil
    }

    private func bundledSeedData() -> LexiData? {
        guard let url = Bundle.main.url(forResource: bundledSeedName, withExtension: "json"),
              let raw = try? Data(contentsOf: url) else {
            return nil
        }
        return decodeLexiData(from: raw)
    }

    private func mergeBundledSeedIfNeeded() {
        guard let seeded = bundledSeedData() else { return }
        _ = mergeImportedData(seeded, replaceSettings: false)
    }

    @discardableResult
    private func mergeImportedData(_ imported: LexiData, replaceSettings: Bool) -> Int {
        var existingKeys = Set(data.cards.map(importKey))
        var added = 0

        for card in imported.cards where !card.english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let key = importKey(card)
            guard !existingKeys.contains(key) else { continue }
            data.cards.append(card)
            existingKeys.insert(key)
            added += 1
        }

        if replaceSettings {
            data.settings = imported.settings
            data.stats = imported.stats
        }
        return added
    }

    private func importKey(_ card: LexiCard) -> String {
        "\(normalize(card.english))|\(normalize(card.russian))"
    }

    private func levenshtein(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        guard !a.isEmpty else { return b.count }
        guard !b.isEmpty else { return a.count }
        var previous = Array(0...b.count)
        for (i, charA) in a.enumerated() {
            var current = [i + 1]
            for (j, charB) in b.enumerated() {
                current.append(charA == charB ? previous[j] : min(previous[j], previous[j + 1], current[j]) + 1)
            }
            previous = current
        }
        return previous[b.count]
    }

    private func showToast(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toast == message { toast = "" }
        }
    }
}

extension JSONEncoder {
    static var lexi: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var lexi: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
