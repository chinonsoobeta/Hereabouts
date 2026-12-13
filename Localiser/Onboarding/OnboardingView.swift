import SwiftUI

/// The name of the current home, kept for onboarding and as a fallback. A notebook can hold several homes; see Data/Homes.swift.
enum Home {
    static let nameKey = "homeName"
    static let defaultName = String(localized: "Home")
    /// Long enough for "Grandma's cottage by the sea", short enough for the Find subtitle.
    static let maxLength = 40
    static var name: String {
        let stored = UserDefaults.standard.string(forKey: nameKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return stored.isEmpty ? defaultName : stored
    }
}

/// The introduction on first launch, replayable from Settings. No questions before the first thing is written down:
/// the home is called Home until it is renamed in Settings (Dec 2026). Then the thing just written is found, Siri is
/// offered by its name where Siri can answer, and reminders last.
struct OnboardingView: View {
    static let seenKey = "onboardingSeen"
    var onFinish: () -> Void
    @Environment(LocaliserStore.self) private var store
    @Environment(ReminderService.self) private var reminders
    @Environment(ProAccess.self) private var pro
    @Environment(\.dynamicTypeSize) private var textSize
    @AppStorage(Rituals.recapKey) private var recapOn = false
    @AppStorage(Rituals.stocktakeKey) private var stocktakeOn = false
    enum Step: Equatable { case thing, find, siri, reminders }
    @State private var step = Step.thing
    /// Which way the pages slide: forward pushes the current page out to the left.
    @State private var forward = true
    @State private var thing = String(localized: "Spare keys")
    @State private var room = ""
    @State private var query = ""
    @State private var speaking = false
    @State private var error: String?
    /// The thing written down on the first page. Going back and writing again edits it rather than adding another.
    @State private var written: Belonging?
    @FocusState private var focused: Bool

    /// The pages this run of the introduction has: finding and Siri only follow a thing that was written down.
    /// On the first page they follow what's typed: a thing with no place gets no Siri page.
    private var steps: [Step] {
        guard step == .thing || writtenThing != nil else { return [.thing, .reminders] }
        let siri = step == .thing ? !room.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : siriName != nil
        return [.thing, .find] + (siri ? [.siri] : []) + [.reminders]
    }
    private var pageIndex: Int { steps.firstIndex(of: step) ?? 0 }
    private var writtenThing: Belonging? { written.flatMap { $0.managedObjectContext != nil && !$0.isDeleted ? $0 : nil } }

    /// The name to say to Siri, only where Siri can answer with a place: written down, with a place, not private or archived.
    private var siriName: String? {
        guard let item = writtenThing, item.place != nil, !item.isPrivate, !item.archived else { return nil }
        return FindThingIntent.spokenName(item.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if step == .thing {
                    Text("Hereabouts").font(.wbCaption).foregroundStyle(Theme.pencil).fixedSize().layoutPriority(1)
                } else {
                    Button { go(to: steps[max(pageIndex - 1, 0)]) } label: { Label("Back", systemImage: "chevron.left") }
                        .font(.wbBody).foregroundStyle(Theme.ink).frame(minHeight: 44)
                }
                Spacer()
                Text("Page \(pageIndex + 1) of \(steps.count)").font(.wbCaption).foregroundStyle(Theme.pencil).multilineTextAlignment(.trailing)
            }
            .padding(.horizontal, 24).padding(.top, 8)
            ZStack {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            switch step {
                            case .thing: thingPage
                            case .find: findPage
                            case .siri: siriPage
                            case .reminders: nudgePage
                            }
                        }
                        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 12)
                        // A readable column on the iPad.
                        .frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    VStack(spacing: 10) { actions }.padding(.horizontal, 24).padding(.bottom, 16)
                        .frame(maxWidth: 560).frame(maxWidth: .infinity)
                }
                .background(Theme.paper)
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading), removal: .move(edge: forward ? .leading : .trailing)))
            }
            .clipped()
        }
        .background(Theme.paper)
        .alert("Couldn't write that down", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        // Voice is offered, never asked for: the microphone question only comes if the button is held.
        .sheet(isPresented: $speaking) {
            NavigationStack {
                VoiceSheet(fillsIn: true) { heard in
                    thing = heard.name
                    let parent = heard.spokenPlace?.parentID.flatMap { id in store.places.first { $0.id == id } }
                    if let id = heard.placeID, let place = store.places.first(where: { $0.id == id }) { room = place.path }
                    else if let spoken = heard.spokenPlace { room = ((parent.map { [$0.path] } ?? []) + spoken.levels).joined(separator: " › ") }
                }
            }
        }
    }

    // MARK: Pages

    @ViewBuilder private var thingPage: some View {
        Text("Hereabouts remembers where you keep things. Your notebook is saved on this iPhone, so you don't need an account.")
            .font(.wbBody).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
        headline(String(localized: "What do you often look for?"))
        Text("Choose a thing or type your own. Add it to your notebook.").font(.wbBody).foregroundStyle(Theme.ink)
        suggestions([String(localized: "Spare keys"), String(localized: "Passport"), String(localized: "Charger"), String(localized: "Sunglasses"), String(localized: "The drill"), String(localized: "Tape measure")], selected: thing) { thing = $0 }
        underlinedField(String(localized: "Spare keys"), text: $thing).accessibilityLabel(String(localized: "Thing you often look for"))
        underlinedField(String(localized: "Kitchen"), text: $room).accessibilityLabel(String(localized: "Where do you keep it?")).padding(.top, 10)
        Text("Where do you keep it?").font(.wbLabel).textCase(.uppercase).tracking(1.76).foregroundStyle(Theme.pencil).accessibilityHidden(true)
        if VoiceCapture.isAvailable() {
            Button { focused = false; speaking = true } label: { Label("Say it instead", systemImage: "mic") }
                .font(.wbBody).foregroundStyle(Theme.purpleInk).frame(minHeight: 44)
                .accessibilityIdentifier("onboarding.say")
        }
        // In very large text these would fill the screen under the buttons, so they scroll with the page.
        if textSize.isAccessibilitySize { notes }
    }

    /// The free plan, said once and quietly: no plan to choose before anything is written down (owner, 10 Nov).
    @ViewBuilder private var notes: some View {
        if !pro.unlocked {
            Text("Your first \(CreationKind.item.freeLimit) things are free. You can unlock more anytime in Settings.")
                .font(.wbCaption).foregroundStyle(Theme.pencil).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity)
                .background(Theme.lilacPaper, in: RoundedRectangle(cornerRadius: 10))
        }
        Text("Your notebook is called \(store.currentHome?.name ?? Home.defaultName). You can rename it, or add another home, in Settings.").font(.wbCaption).foregroundStyle(Theme.pencil)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
    }

    /// The first search, on the thing just written down, so finding is the second thing anyone does.
    @ViewBuilder private var findPage: some View {
        headline(String(localized: "Now try finding it."))
        Text("Type the first few letters, the way you would when you're looking for it.").font(.wbBody).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.pencil).accessibilityHidden(true)
            TextField(writtenThing.map { String($0.name.prefix(3)) } ?? String(localized: "Search"), text: $query)
                .font(.wbItem).foregroundStyle(Theme.ink).focused($focused).submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityLabel(String(localized: "Search your notebook")).accessibilityIdentifier("onboarding.search")
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: 1.5) }
        if let hit {
            VStack(alignment: .leading, spacing: 6) {
                Text(hit.name).font(.wbItem).foregroundStyle(Theme.ink)
                PlaceBreadcrumb(path: hit.place?.path, font: .wbBody)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.lilacPaper, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("onboarding.found")
            if hit == writtenThing {
                Text("That's all it takes. Find works the same way with hundreds of things.").font(.wbCaption).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
            }
        } else if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            Text("Nothing matches yet. Try the start of its name.").font(.wbCaption).foregroundStyle(Theme.pencil)
        }
    }

    /// The thing just written down when it fits what's typed; in a notebook that already has others, the best match.
    private var hit: Belonging? {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return nil }
        let results = ItemSearch.results(query: typed, entries: store.searchIndex, archived: false)
        return results.first { $0 == writtenThing } ?? results.first
    }

    /// Siri, by the thing's own name, only when Siri would answer with a place.
    @ViewBuilder private var siriPage: some View {
        headline(String(localized: "Or just ask Siri."))
        Text("Siri knows the things in your notebook. Try saying:").font(.wbBody).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        if let siriName {
            StickyNote {
                Text(FindThingIntent.soundsPlural(siriName) ? "“Where are my \(siriName) in Hereabouts?”" : "“Where's my \(siriName) in Hereabouts?”").font(.wbQuote).foregroundStyle(Theme.ink)
            }
            .accessibilityIdentifier("onboarding.siriPhrase")
        }
        Text("Siri tells you where it is. Things you keep private stay private.").font(.wbCaption).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var nudgePage: some View {
        headline(String(localized: "Reminders when you need them."))
        Text("Get a reminder when it's time to ask for something back or finish packing for a trip.").font(.wbBody).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        // Both start off. Seen again from Settings, they show what's already chosen.
        VStack(spacing: 0) {
            option(String(localized: "Sunday recap"), String(localized: "See what you added, lent out or haven't checked lately."), $recapOn).accessibilityIdentifier("onboarding.recap")
            option(String(localized: "Monthly check"), String(localized: "Check up to \(Rituals.stocktakeSize) things you haven't looked at lately."), $stocktakeOn).accessibilityIdentifier("onboarding.monthlyCheck")
        }
        .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: 1.5) }
        .onChange(of: [recapOn, stocktakeOn]) { _, _ in reminders.refreshRituals(store) }
        StickyNote {
            VStack(alignment: .leading, spacing: 6) {
                Text("“Ask Sam for Drill back.”").font(.wbQuote).foregroundStyle(Theme.ink)
                Text("You can hide names in reminders in Settings.").font(.wbCaption).foregroundStyle(Theme.ink)
            }
        }
    }

    @ViewBuilder private var actions: some View {
        switch step {
        case .thing:
            Button { writeItDown() } label: { wrapping(String(localized: "Write it down")) }
                .buttonStyle(PrimaryButtonStyle()).disabled(thing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("I'll do this later") { focused = false; go(to: .reminders) }
                .font(.wbBody).foregroundStyle(Theme.pencil).frame(minHeight: 44)
            if !textSize.isAccessibilitySize { notes }
        case .find, .siri:
            Button { focused = false; go(to: steps[min(pageIndex + 1, steps.count - 1)]) } label: { wrapping(String(localized: "Next")) }
                .buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("onboarding.next")
        case .reminders:
            Button { Task { await reminders.enable(); onFinish() } } label: { wrapping(String(localized: "Turn on reminders")) }
                .buttonStyle(PrimaryButtonStyle())
            Button("Not now") { onFinish() }.font(.wbBody).foregroundStyle(Theme.pencil).frame(minHeight: 44)
            Text("You can change these in Settings anytime.").font(.wbCaption).foregroundStyle(Theme.pencil).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
        }
    }

    // MARK: Pieces

    /// Slides to another page. The direction is set first, on its own, so the page leaving uses it too.
    private func go(to target: Step) {
        forward = (steps.firstIndex(of: target) ?? 0) > pageIndex
        Task { @MainActor in withAnimation(.easeInOut(duration: 0.35)) { step = target } }
    }

    private func wrapping(_ title: String) -> some View {
        Text(title).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    private func headline(_ text: String) -> some View {
        Text(text).font(.wbDisplay).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader).fixedSize(horizontal: false, vertical: true)
    }

    private func underlinedField(_ prompt: String, text: Binding<String>) -> some View {
        TextField(prompt, text: text)
            .font(.wbItem).foregroundStyle(Theme.ink).focused($focused).submitLabel(.done)
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: 1.5) }
    }

    private func suggestions(_ options: [String], selected: String, choose: @escaping (String) -> Void) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(options, id: \.self) { option in
                let on = option.localizedCaseInsensitiveCompare(selected) == .orderedSame
                Button(option) { choose(option) }
                    .font(.wbBody).foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(on ? Theme.highlighter : Color.clear, in: RoundedRectangle(cornerRadius: 3))
                    .overlay { RoundedRectangle(cornerRadius: 3).stroke(on ? Theme.ink : Theme.rule, lineWidth: on ? 1.5 : 1) }
                    .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func option(_ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { OptionLabel(title: title, detail: detail) }
            .tint(Theme.purpleInk).padding(.vertical, 12)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.rule).frame(height: 1) }
    }

    /// Why the introduction can't write the thing down, or nil when it can.
    static func refusal(rewriting: Bool, allowed: Bool) -> String? {
        rewriting || allowed ? nil : ItemEditor.freePlanFull
    }

    private func writeItDown() {
        focused = false
        let rewriting = written.map { $0.managedObjectContext != nil && !$0.isDeleted } ?? false
        // Replaying the introduction never adds past the free allowance, and says why.
        if let refusal = Self.refusal(rewriting: rewriting, allowed: pro.allows(.item, count: store.activeItemCount)) {
            go(to: .reminders); error = refusal; return
        }
        do {
            // "Kitchen" or "Garage › Back wall": every level is made, and any that exist are reused, as in the place chooser.
            let roomName = room.trimmingCharacters(in: .whitespacesAndNewlines)
            written = try store.together {
                let place: Place? = roomName.isEmpty ? nil : try store.place(forPath: roomName)
                guard rewriting, let written else { return try store.addItem(name: thing, place: place) }
                try store.editItem(written, name: thing, place: place, notes: written.notes, aliases: written.aliases, photo: written.photo)
                return written
            }
            query = ""
            go(to: .find)
        } catch { self.error = error.plainMessage() }
    }
}
