import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: LexiCoreStore
    @State private var showImporter = false
    @State private var showExporter = false
    @State private var exportURL: URL?
    @State private var showResetAlert = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                AppBackground()

                ScrollView {
                    VStack(spacing: 16) {
                        header
                        tabSelector

                        switch store.selectedTab {
                        case "library":
                            libraryView
                        case "settings":
                            settingsView
                        default:
                            practiceView
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(maxWidth: 1120)
                    .frame(maxWidth: .infinity)
                }

                if !store.toast.isEmpty {
                    Text(store.toast)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.lexiSurfaceRaised, in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.10), lineWidth: 1))
                        .padding(.bottom, 12)
                }
            }
            .navigationTitle("LexiCore")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        store.editingCard = LexiCard(english: "", russian: "", example: "", exampleRussian: "", tags: [], deck: "General", note: "", collocations: "", irregular: "", alternatives: [])
                    } label: {
                        Label("Добавить", systemImage: "plus")
                    }

                    Menu {
                        Button("Импорт JSON") { showImporter = true }
                        Button("Экспорт JSON") {
                            exportURL = store.exportData()
                            showExporter = true
                        }
                    } label: {
                        Label("Файлы", systemImage: "tray.and.arrow.down")
                    }
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                if case .success(let url) = result {
                    store.importData(from: url)
                }
            }
            .fileExporter(
                isPresented: $showExporter,
                document: JSONExportDocument(url: exportURL),
                contentType: .json,
                defaultFilename: "lexicore-data"
            ) { _ in }
            .sheet(item: $store.editingCard) { card in
                CardEditor(card: card)
                    .environmentObject(store)
            }
            .alert("Сбросить прогресс?", isPresented: $showResetAlert) {
                Button("Отмена", role: .cancel) {}
                Button("Сбросить", role: .destructive) { store.resetAll() }
            } message: {
                Text("Слова останутся в библиотеке. Сбросятся только SRS, leech, streak и дневной прогресс.")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                LogoMark(size: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text("LexiCore")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                    Text(store.studyHeadline)
                        .font(.subheadline.weight(.bold))
                    Text(store.studySubheadline)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(Int(store.planProgress * 100))%")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                    Text("today")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }

            ProgressView(value: store.planProgress)
                .tint(.green)
                .scaleEffect(x: 1, y: 1.4, anchor: .center)

            LearningRouteCard()
                .environmentObject(store)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                StatTile(title: "План", value: "\(store.data.daily.totalDone)/\(store.planTotal)", icon: "target", tint: .blue)
                StatTile(title: "Review", value: "\(store.dueCount)", icon: "clock.arrow.circlepath", tint: .orange)
                StatTile(title: "New", value: "\(store.newCount)", icon: "sparkles", tint: .purple)
                StatTile(title: "Active", value: "\(store.activeCount)", icon: "rectangle.stack.fill", tint: .indigo)
                StatTile(title: "Leech", value: "\(store.leechCount)", icon: "exclamationmark.triangle.fill", tint: .red)
                StatTile(title: "Streak", value: "\(store.data.stats.streak)", icon: "flame.fill", tint: .green)
                StatTile(title: "Accuracy", value: store.accuracyText, icon: "checkmark.seal.fill", tint: .cyan)
            }
        }
        .premiumCard()
    }

    private var tabSelector: some View {
        HStack(spacing: 8) {
            SegmentButton(title: "Учить", icon: "play.fill", value: "practice", selection: $store.selectedTab)
            SegmentButton(title: "Слова", icon: "books.vertical.fill", value: "library", selection: $store.selectedTab)
            SegmentButton(title: "Настройки", icon: "slider.horizontal.3", value: "settings", selection: $store.selectedTab)
        }
        .padding(5)
        .background(.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
    }

    private var practiceView: some View {
        VStack(spacing: 16) {
            quickStudyCard
            filters
            promptCard
            answerArea
            gradeBar
        }
    }

    private var quickStudyCard: some View {
        HStack(spacing: 12) {
            LogoMark(size: 44)

            VStack(alignment: .leading, spacing: 4) {
                Text("Сегодня")
                    .font(.headline.weight(.black))
                Text("Следующее повторение: \(store.nextDueText)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                store.sessionMode = .daily
                store.buildQueue()
                store.nextCard()
            } label: {
                Label("Учить", systemImage: "bolt.fill")
                    .font(.headline.weight(.black))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.plain)
            .background(LinearGradient(colors: [.green, .blue], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 12))
            .foregroundStyle(.white)
        }
        .premiumCard()
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Фокус сессии", subtitle: "Выбери деку, режим и фильтр", icon: "scope")

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                Picker("Deck", selection: $store.selectedDeck) {
                    Text("Все").tag("__all__")
                    ForEach(store.decks, id: \.self) { deck in
                        Text(deck).tag(deck)
                    }
                }
                .onChange(of: store.selectedDeck) { _, _ in store.buildQueue() }

                Picker("Сессия", selection: $store.sessionMode) {
                    ForEach(SessionMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .onChange(of: store.sessionMode) { _, _ in store.buildQueue() }

                Picker("Режим", selection: $store.studyMode) {
                    ForEach(StudyMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .onChange(of: store.studyMode) { _, _ in
                    store.answerText = ""
                    store.isAnswerVisible = false
                    store.checkMessage = ""
                }
            }

            TextField("Фильтр по тегам: food, work, travel", text: $store.tagFilter)
                .textFieldStyle(.roundedBorder)
                .onChange(of: store.tagFilter) { _, _ in store.buildQueue() }

            Button {
                store.nextCard()
            } label: {
                Label("Начать / Следующая", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .premiumCard()
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionHeader(title: "Карточка", subtitle: "Ответь и оцени сложность", icon: "rectangle.stack.fill")
                Spacer()
                Text("Очередь: \(store.queue.count)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }

            if let card = store.currentCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text(promptText(for: card))
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .minimumScaleFactor(0.62)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack {
                        Badge(text: card.deck, color: .blue)
                        if card.leech.isLeech { Badge(text: "LEECH", color: .red) }
                        ForEach(card.tags.prefix(3), id: \.self) { tag in
                            Badge(text: tag, color: .purple)
                        }
                        Spacer()
                        Button {
                            store.speak(card.english)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.headline)
                                .frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain)
                        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(18)
                .background(
                    LinearGradient(colors: [.blue.opacity(0.24), .purple.opacity(0.18), .white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 18)
                )
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.10), lineWidth: 1))

                if store.isAnswerVisible {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(card.english)
                                .font(.title3.weight(.black))
                            Spacer()
                            Text(card.russian)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.green)
                        }
                        if !card.example.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Example")
                                    .font(.caption.weight(.black))
                                    .foregroundStyle(.secondary)
                                Text(card.example)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if !card.note.isEmpty {
                            Text(card.note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.green.opacity(0.18), lineWidth: 1))
                }
            } else {
                EmptyPracticeView {
                    store.nextCard()
                } addAction: {
                    store.editingCard = LexiCard(english: "", russian: "", example: "", exampleRussian: "", tags: [], deck: "General", note: "", collocations: "", irregular: "", alternatives: [])
                }
            }
        }
        .premiumCard()
    }

    @ViewBuilder
    private var answerArea: some View {
        if store.currentCard != nil {
            VStack(alignment: .leading, spacing: 12) {
                if store.studyMode == .multipleEnglish || store.studyMode == .multipleRussian {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                        ForEach(store.choices, id: \.self) { choice in
                            Button(choice) {
                                store.choose(choice)
                            }
                            .buttonStyle(ChoiceButtonStyle())
                            .frame(maxWidth: .infinity)
                        }
                    }
                } else if store.studyMode == .flashcard {
                    Button {
                        store.showAnswer()
                    } label: {
                        Label("Показать ответ", systemImage: "eye.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                } else {
                    TextField("Ответ", text: $store.answerText)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.done)
                        .onSubmit { store.checkTypedAnswer() }

                    HStack {
                        Button("Проверить") { store.checkTypedAnswer() }
                            .buttonStyle(.borderedProminent)
                        Button("Ответ") { store.showAnswer() }
                            .buttonStyle(.bordered)
                    }
                }

                if !store.checkMessage.isEmpty {
                    Text(store.checkMessage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(store.checkMessage.hasPrefix("Верно") ? .green : .red)
                }
            }
            .premiumCard()
        }
    }

    private var gradeBar: some View {
        HStack(spacing: 12) {
            GradeButton(title: "Hard", subtitle: "скоро", icon: "bolt.slash.fill", tint: .red) { store.grade(.hard) }
            GradeButton(title: "Ok", subtitle: "норм", icon: "checkmark.circle.fill", tint: .orange) { store.grade(.ok) }
            GradeButton(title: "Easy", subtitle: "знаю", icon: "sparkles", tint: .green) { store.grade(.easy) }
        }
        .disabled(store.currentCard == nil)
    }

    private var libraryView: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(
                    title: "Библиотека",
                    subtitle: "\(store.data.cards.count) слов сохранено · активные \(store.activeCount) · архив \(store.archivedCount)",
                    icon: "books.vertical.fill"
                )
                HStack(spacing: 8) {
                    ScopeButton(title: "Активные", value: "active", selection: $store.libraryScope)
                    ScopeButton(title: "Архив", value: "archived", selection: $store.libraryScope)
                    ScopeButton(title: "Все", value: "all", selection: $store.libraryScope)
                }
                HStack(spacing: 10) {
                    Button {
                        showImporter = true
                    } label: {
                        Label("Импортировать", systemImage: "square.and.arrow.down")
                            .font(.subheadline.weight(.black))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Button {
                        store.editingCard = LexiCard(english: "", russian: "", example: "", exampleRussian: "", tags: [], deck: "General", note: "", collocations: "", irregular: "", alternatives: [])
                    } label: {
                        Label("Новое слово", systemImage: "plus")
                            .font(.subheadline.weight(.black))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                TextField("Поиск слова, перевода, тега, деки", text: $store.searchText)
                    .textFieldStyle(.roundedBorder)
                Text("Поиск работает по английскому, русскому, тегам, примерам, заметкам и альтернативным ответам. Архивные слова тоже остаются здесь.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .premiumCard()

            LazyVStack(spacing: 10) {
                ForEach(store.filteredLibrary) { card in
                    LibraryRow(card: card)
                }
            }
        }
    }

    private var settingsView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Настройки обучения", subtitle: "Подстрой темп и проверку под себя", icon: "slider.horizontal.3")

            Stepper("New per day: \(store.data.settings.dailyNew)", value: $store.data.settings.dailyNew, in: 0...200)
            Stepper("Reviews per day: \(store.data.settings.dailyReview)", value: $store.data.settings.dailyReview, in: 0...400)
            Stepper("MCQ варианты: \(store.data.settings.multipleChoiceCount)", value: $store.data.settings.multipleChoiceCount, in: 3...8)
            Toggle("Auto TTS English", isOn: $store.data.settings.ttsEnabled)

            Picker("Проверка опечаток", selection: $store.data.settings.typoMode) {
                Text("Strict").tag("strict")
                Text("Balanced").tag("balanced")
                Text("Lenient").tag("lenient")
            }
            .pickerStyle(.segmented)

            Button(role: .destructive) {
                showResetAlert = true
            } label: {
                Label("Сбросить прогресс, не удаляя слова", systemImage: "arrow.counterclockwise")
            }
        }
        .onChange(of: store.data.settings) { _, _ in
            store.persist()
            store.buildQueue()
        }
        .premiumCard()
    }

    private func promptText(for card: LexiCard) -> String {
        switch store.studyMode {
        case .typeEnglish, .multipleEnglish:
            return card.russian.isEmpty ? card.english : card.russian
        case .typeRussian, .multipleRussian, .flashcard:
            return card.english
        }
    }
}

private struct LibraryRow: View {
    @EnvironmentObject private var store: LexiCoreStore
    let card: LexiCard

    var body: some View {
            HStack(alignment: .center, spacing: 12) {
                LogoMark(size: 38)

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(card.english)
                            .font(.headline.weight(.black))
                        if card.leech.isLeech {
                            Badge(text: "LEECH", color: .red)
                        }
                        if card.isArchived {
                            Badge(text: "ARCHIVE", color: .orange)
                        }
                    }
                    Text(card.russian.isEmpty ? "без перевода" : card.russian)
                        .foregroundStyle(.secondary)
                    HStack {
                        Badge(text: card.deck, color: .blue)
                        if card.isArchived {
                            Text("сохранено в архиве")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("due \(card.srs.dueAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !card.example.isEmpty {
                        Text(card.example)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

            Spacer()

            Menu {
                Button("Практиковать") {
                    store.selectedTab = "practice"
                    if card.isArchived {
                        store.restore(card: card)
                    }
                    store.currentCard = card
                }
                if card.isArchived {
                    Button("Вернуть в повторение") {
                        store.restore(card: card)
                    }
                }
                Button("Редактировать") {
                    store.editingCard = card
                }
                Button("Сбросить SRS") {
                    store.resetSRS(card: card)
                }
                Button(card.isArchived ? "Оставить в архиве" : "В архив", role: card.isArchived ? nil : .destructive) {
                    guard !card.isArchived else { return }
                    store.delete(card: card)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .listCardStyle()
    }
}

private struct CardEditor: View {
    @EnvironmentObject private var store: LexiCoreStore
    @Environment(\.dismiss) private var dismiss
    @State var card: LexiCard

    var body: some View {
        NavigationStack {
            Form {
                Section("Главное") {
                    TextField("English", text: $card.english)
                    TextField("Русский", text: $card.russian)
                    TextField("Deck", text: $card.deck)
                    TextField("Tags через запятую", text: Binding(
                        get: { card.tags.joined(separator: ", ") },
                        set: { card.tags = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
                    ))
                }

                Section("Дополнительно") {
                    TextField("Example", text: $card.example, axis: .vertical)
                    TextField("Example RU", text: $card.exampleRussian, axis: .vertical)
                    TextField("Alternative answers через ;", text: Binding(
                        get: { card.alternatives.joined(separator: "; ") },
                        set: { card.alternatives = $0.split(separator: ";").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
                    ))
                    TextField("Collocations", text: $card.collocations, axis: .vertical)
                    TextField("Irregular", text: $card.irregular)
                    TextField("Note", text: $card.note, axis: .vertical)
                }
            }
            .navigationTitle(card.english.isEmpty ? "Новая карточка" : "Карточка")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        store.save(card: card)
                        dismiss()
                    }
                    .disabled(card.english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 620)
        #endif
    }
}

private struct StatTile: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.headline.weight(.black))
            }
            Spacer()
        }
        .padding(10)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct LearningRouteCard: View {
    @EnvironmentObject private var store: LexiCoreStore

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Learning Route")
                    .font(.caption.weight(.black))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Next: \(store.nextDueText)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                RouteStep(
                    title: "New",
                    value: "\(store.data.daily.newDone)/\(store.data.settings.dailyNew)",
                    progress: store.newProgress,
                    tint: .purple
                )
                RouteStep(
                    title: "Review",
                    value: "\(store.data.daily.reviewDone)/\(store.data.settings.dailyReview)",
                    progress: store.reviewProgress,
                    tint: .orange
                )
                RouteStep(
                    title: "Accuracy",
                    value: store.accuracyText,
                    progress: store.accuracyProgress,
                    tint: .cyan
                )
            }
        }
        .padding(12)
        .background(.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct RouteStep: View {
    let title: String
    let value: String
    let progress: Double
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title)
                    .font(.caption.weight(.black))
                Spacer()
                Text(value)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: min(1, max(0, progress)))
                .tint(tint)
        }
        .padding(10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct SegmentButton: View {
    let title: String
    let icon: String
    let value: String
    @Binding var selection: String

    var body: some View {
        Button {
            selection = value
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.black))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .foregroundStyle(selection == value ? .white : .secondary)
        .background(selection == value ? Color.blue.opacity(0.45) : Color.clear, in: RoundedRectangle(cornerRadius: 11))
    }
}

private struct ScopeButton: View {
    let title: String
    let value: String
    @Binding var selection: String

    var body: some View {
        Button {
            selection = value
        } label: {
            Text(title)
                .font(.caption.weight(.black))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
        }
        .buttonStyle(.plain)
        .foregroundStyle(selection == value ? .white : .secondary)
        .background(selection == value ? Color.indigo.opacity(0.45) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(selection == value ? 0.16 : 0.06), lineWidth: 1))
    }
}

private struct SectionHeader: View {
    let title: String
    let subtitle: String
    let icon: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption.weight(.black))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline.weight(.black))
                Text(subtitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct EmptyPracticeView: View {
    let startAction: () -> Void
    let addAction: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.system(size: 42, weight: .black))
                .foregroundStyle(.blue)
            Text("Очередь пуста")
                .font(.title3.weight(.black))
            Text("Можно начать другую сессию, снять фильтры или добавить новые слова.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button("Собрать очередь", action: startAction)
                    .buttonStyle(.borderedProminent)
                Button("Добавить слово", action: addAction)
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }
}

private struct GradeButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.headline.weight(.black))
                Text(title)
                    .font(.headline.weight(.black))
                Text(subtitle)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint)
        .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(tint.opacity(0.25), lineWidth: 1))
    }
}

private struct ChoiceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(.white.opacity(configuration.isPressed ? 0.18 : 0.09), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.12), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

private struct Badge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.black))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.16), in: Capsule())
            .foregroundStyle(color)
    }
}

private struct LogoMark: View {
    let size: CGFloat

    init(size: CGFloat = 46) {
        self.size = size
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: "text.book.closed.fill")
                .foregroundStyle(.white)
                .font(.title3.weight(.black))
        }
        .frame(width: size, height: size)
    }
}

private struct AppBackground: View {
    var body: some View {
        LinearGradient(colors: [
            Color.lexiBackgroundTop,
            Color.lexiBackgroundBottom
        ], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
    }
}

private extension Color {
    static let lexiBackgroundTop = Color(red: 0.04, green: 0.06, blue: 0.12)
    static let lexiBackgroundBottom = Color(red: 0.07, green: 0.09, blue: 0.17)
    static let lexiSurface = Color(red: 0.10, green: 0.13, blue: 0.22)
    static let lexiSurfaceRaised = Color(red: 0.13, green: 0.16, blue: 0.27)
}

private extension View {
    func premiumCard() -> some View {
        self
            .padding(16)
            .background(Color.lexiSurface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(.white.opacity(0.09), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.10), radius: 8, y: 4)
    }

    func listCardStyle() -> some View {
        self
            .padding(13)
            .background(Color.lexiSurfaceRaised, in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )
    }

    func cardStyle() -> some View {
        self
            .padding(14)
            .background(Color.lexiSurfaceRaised, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )
    }
}

struct JSONExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(url: URL?) {
        data = (try? Data(contentsOf: url ?? URL(fileURLWithPath: ""))) ?? Data("{}".utf8)
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data("{}".utf8)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
