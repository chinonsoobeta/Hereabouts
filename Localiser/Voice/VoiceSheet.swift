import SwiftUI

/// Places said aloud that the notebook doesn't have yet, offered on the new-thing screen as "New place: <words>".
struct SpokenPlace: Equatable {
    /// The levels to make, outermost first: ["Back wall", "Blue tin"].
    var levels: [String]
    /// The existing place they go inside, when the rest of what was said matched one.
    var parentID: UUID?
    var target: VoiceTarget { .new(parent: parentID, levels: levels) }
}

/// Hold the microphone and say where something is. What was heard can be corrected by typing. Continue shows what
/// will be saved: a new thing and its place (made only on Save), or, when the thing is already written down, a move.
/// Edit details opens the usual new-thing screen, filled in.
struct VoiceSheet: View {
    @Environment(LocaliserStore.self) private var store
    @Environment(ProAccess.self) private var pro
    @Environment(\.dismiss) private var dismiss
    @State private var capture = VoiceCapture()
    @State private var text = ""
    /// True while a finger is on the microphone.
    @State private var holding = false
    @State private var noSplit = false
    @State private var understanding = false
    /// What was understood, once Continue is tapped. Editing the words clears it.
    @State private var heard: VoiceParser.Result?
    @State private var target: VoiceTarget = .none
    /// Things already written down with the name that was said.
    @State private var matches: [Belonging] = []
    /// The one of several matches to move.
    @State private var chosenMatch: UUID?
    /// The sentence that says what was saved.
    @State private var done: String?
    @State private var error: String?
    @State private var upgrade = false
    /// What to finish once Unlimited is bought from the paywall this sheet opened.
    private enum Pending { case save, move(Belonging, itsBack: Bool) }
    @State private var pending: Pending?
    @State private var unlockedHere = false
    /// The introduction only fills in its own fields: no Save or Move here, and no thing is looked up.
    var fillsIn = false
    /// Called with the name, the matched place and any new places when the person chooses Edit details (or Use this).
    let onResult: (NewThing) -> Void

    var body: some View {
        SheetForm {
            if let done {
                Section {
                    Label { Text(done).font(.wbItem).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                    }
                    .accessibilityIdentifier("voice.done.text")
                }
            } else {
                Section {
                    TextField("The spare key's in the blue tin on the hall shelf", text: $text, axis: .vertical)
                        .lineLimit(2...5).accessibilityIdentifier("voice.text")
                    if let message = capture.message { Text(message).font(.wbCaption).foregroundStyle(Theme.warning) }
                    if noSplit { Text("Say what it is and where, such as \u{201C}the drill's in the garage\u{201D}.").font(.wbCaption).foregroundStyle(Theme.secondary) }
                } header: { Text("What did you put away?").font(.wbLabel).foregroundStyle(Theme.ink).textCase(nil) }
                  footer: { if heard == nil { Text("Hold the button while you talk, and let go when you're done. Nothing is recorded.").foregroundStyle(Theme.secondary) } }
                if let heard { card(heard) } else { Section { microphone.frame(maxWidth: .infinity) }.listRowBackground(Color.clear) }
            }
        }
        .groundBackground()
        .safeAreaInset(edge: .bottom) { actions.padding(.horizontal, 20).padding(.vertical, 12).background(Theme.ground) }
        .navigationTitle("Say where").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if done == nil { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { Task { await capture.stop(); dismiss() } } } }
        }
        .onChange(of: capture.transcript) { _, heard in if !heard.isEmpty { text = heard } }
        // Correcting the words starts again from Continue; nothing has been saved.
        .onChange(of: text) { _, _ in if heard != nil, !understanding { clearPlan() } }
        .onDisappear { Task { await capture.stop() } }
        .sheet(isPresented: $upgrade, onDismiss: finishAfterUnlock) {
            NavigationStack { ProView(reason: .things) { unlockedHere = true } }
        }
        .alert("Couldn't save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }

    // MARK: The card

    private var thing: Belonging? {
        if matches.count == 1 { return matches[0] }
        return chosenMatch.flatMap { id in matches.first { $0.id == id } }
    }

    private var placePath: String? { VoiceFiling.path(of: target, in: store) }

    /// The places that will be made on Save: "Back wall, Blue tin".
    private var newLevels: [String] { if case .new(_, let levels) = target { levels } else { [] } }

    @ViewBuilder private func card(_ heard: VoiceParser.Result) -> some View {
        // Several places fit: the person picks one. Nothing is guessed.
        if !heard.placeChoices.isEmpty {
            Section {
                ForEach(heard.placeChoices, id: \.self) { id in
                    let picked = target == VoiceFiling.target(for: heard, choosing: id)
                    Button { target = VoiceFiling.target(for: heard, choosing: id) } label: {
                        HStack {
                            PlaceBreadcrumb(path: store.places.first { $0.id == id }?.path, font: .wbBody)
                            Spacer(minLength: 8)
                            if picked { Image(systemName: "checkmark").foregroundStyle(Theme.purpleInk).accessibilityHidden(true) }
                        }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).frame(minHeight: 44)
                    .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("voice.choice")
                }
            } header: {
                Text(heard.newPath.isEmpty ? "Which one?" : "Which one is it in?").font(.wbLabel).foregroundStyle(Theme.ink).textCase(nil)
            } footer: {
                if !heard.newPath.isEmpty { Text("\(heard.newPath.joined(separator: " › ")) is new. It's made inside the place you choose.").foregroundStyle(Theme.secondary) }
            }
        }
        if matches.count > 1 && chosenMatch == nil {
            Section {
                ForEach(matches, id: \.objectID) { item in
                    Button { chosenMatch = item.id } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name).font(.wbItem).foregroundStyle(Theme.ink)
                            PlaceBreadcrumb(path: shownPath(item))
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).frame(minHeight: 44).accessibilityIdentifier("voice.match")
                }
            } header: { Text("You've written down \(heard.name) more than once. Which one did you put away?").font(.wbLabel).foregroundStyle(Theme.ink).textCase(nil) }
        } else if let thing {
            moveCard(thing)
        } else {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(heard.name).font(.wbTitle).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    if heard.placeChoices.isEmpty || placePath != nil { PlaceBreadcrumb(path: placePath, font: .wbBody) }
                    newPlacesNote
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            } header: { Text("Write down").font(.wbLabel).foregroundStyle(Theme.ink).textCase(nil) }
        }
    }

    @ViewBuilder private var newPlacesNote: some View {
        if newLevels.count == 1 { Text("New place: \(newLevels[0])").font(.wbCaption).foregroundStyle(Theme.purpleInk) }
        else if newLevels.count > 1 { Text("New places: \(newLevels.joined(separator: ", "))").font(.wbCaption).foregroundStyle(Theme.purpleInk) }
    }

    /// "Move Spare charger here?" with where it is now, where it would go, and anything about it worth knowing first.
    private func moveCard(_ item: Belonging) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Text("Move \(item.name) here?").font(.wbTitle).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Now").font(.wbLabel).textCase(.uppercase).tracking(1.2).foregroundStyle(Theme.pencil)
                    PlaceBreadcrumb(path: shownPath(item), font: .wbBody)
                }.accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 4) {
                    Text("New").font(.wbLabel).textCase(.uppercase).tracking(1.2).foregroundStyle(Theme.pencil)
                    PlaceBreadcrumb(path: placePath, font: .wbBody)
                    newPlacesNote
                }.accessibilityElement(children: .combine)
                ForEach(notes(for: item), id: \.self) { note in
                    Text(note).font(.wbCaption).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
        } header: { Text("Already in your notebook").font(.wbLabel).foregroundStyle(Theme.ink).textCase(nil) }
    }

    /// Its place, with the home first when it's in another one.
    private func shownPath(_ item: Belonging) -> String? {
        guard let path = item.place?.path else { return nil }
        if store.hasSeveralHomes, let home = item.home, home != store.currentHome { return "\(home.name) › \(path)" }
        return path
    }

    private func notes(for item: Belonging) -> [String] {
        var notes: [String] = []
        if item.isLent { notes.append(item.lentLine ?? String(localized: "Lent out")) }
        if item.isMissing { notes.append(String(localized: "Marked missing. Moving it marks it found.")) }
        if item.archived { notes.append(String(localized: "Archived. Moving it brings it back into your notebook.")) }
        if let trip = item.packedTrips.first { notes.append(String(localized: "Packed for \(trip.name).")) }
        if case .existing(let id) = target, item.place?.id == id { notes.append(String(localized: "It's already there. Moving it marks it as seen today.")) }
        return notes
    }

    // MARK: Actions

    @ViewBuilder private var actions: some View {
        VStack(spacing: 8) {
            if done != nil {
                Button("Done") { dismiss() }.buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("voice.done")
                Button("Say another") { text = ""; clearPlan(); done = nil }.buttonStyle(SoftButtonStyle())
            } else if let heard, fillsIn {
                Button("Use this") { editDetails(heard) }.buttonStyle(PrimaryButtonStyle())
                    .disabled(!heard.placeChoices.isEmpty && target == .none).accessibilityIdentifier("voice.use")
            } else if let heard {
                // With several places that fit, every way of saving waits until one is chosen.
                let unchosen = !heard.placeChoices.isEmpty && target == .none
                if matches.count > 1 && chosenMatch == nil {
                    Button("Save as a new thing") { saveNew() }.buttonStyle(SoftButtonStyle()).disabled(unchosen).accessibilityIdentifier("voice.saveNew")
                } else if let thing {
                    let ready = target != .none
                    if thing.isLent {
                        Button("It's back. Put it here") { move(thing, itsBack: true) }.buttonStyle(PrimaryButtonStyle()).disabled(!ready).accessibilityIdentifier("voice.move")
                        Button("Still lent. Change where it lives") { move(thing, itsBack: false) }.buttonStyle(SoftButtonStyle()).disabled(!ready)
                    } else {
                        Button("Move it") { move(thing, itsBack: false) }.buttonStyle(PrimaryButtonStyle()).disabled(!ready).accessibilityIdentifier("voice.move")
                    }
                    Button("Save as a new thing") { saveNew() }.buttonStyle(SoftButtonStyle()).disabled(unchosen).accessibilityIdentifier("voice.saveNew")
                } else {
                    Button("Save") { saveNew() }.buttonStyle(PrimaryButtonStyle())
                        .disabled(unchosen).accessibilityIdentifier("voice.save")
                    Button("Edit details") { editDetails(heard) }.buttonStyle(SoftButtonStyle()).accessibilityIdentifier("voice.edit")
                }
            } else {
                Button("Continue") { understand() }
                    .buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("voice.continue")
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || capture.phase != .idle || understanding)
            }
        }
    }

    private func clearPlan() { heard = nil; target = .none; matches = []; chosenMatch = nil }

    /// The rules first, then the on-device model where there is one. Nothing is saved.
    private func understand() {
        let sentence = text
        understanding = true
        Task {
            defer { understanding = false }
            let understood = await VoiceUnderstanding.understand(sentence, places: VoiceFiling.candidates(in: store))
            // Corrected while it was being read: that was about the old words, so it's back to Continue.
            guard text == sentence else { return }
            guard let result = understood else { noSplit = true; return }
            noSplit = false
            target = VoiceFiling.target(for: result)
            matches = fillsIn ? [] : VoiceFiling.existing(named: result.name, in: store)
            chosenMatch = nil
            heard = result
        }
    }

    private func finishAfterUnlock() {
        defer { pending = nil; unlockedHere = false }
        guard unlockedHere, let pending else { return }
        switch pending {
        case .save: saveNew()
        case .move(let item, let itsBack): move(item, itsBack: itsBack)
        }
    }

    private func saveNew() {
        guard let heard else { return }
        guard pro.allows(.item, count: store.activeItemCount) else { pending = .save; upgrade = true; return }
        do {
            let item = try VoiceFiling.writeDown(heard.name, at: target, in: store)
            done = item.place.map { String(localized: "Written down: \(item.name), in \($0.path).") } ?? String(localized: "Written down: \(item.name). Add a place when you know it.")
        } catch { self.error = error.plainMessage() }
    }

    private func move(_ item: Belonging, itsBack: Bool) {
        if VoiceFiling.moveAddsAThing(item), !pro.allows(.item, count: store.activeItemCount) {
            pending = .move(item, itsBack: itsBack); upgrade = true; return
        }
        do {
            try VoiceFiling.move(item, to: target, itsBack: itsBack, in: store)
            done = String(localized: "Moved: \(item.name), to \(item.place?.path ?? "").")
        } catch { self.error = error.plainMessage() }
    }

    private func editDetails(_ heard: VoiceParser.Result) {
        let existing: UUID? = if case .existing(let id) = target { id } else { nil }
        let spoken: SpokenPlace? = if case .new(let parent, let levels) = target { SpokenPlace(levels: levels, parentID: parent) } else { nil }
        onResult(NewThing(name: heard.name, placeID: existing, spokenPlace: spoken))
        dismiss()
    }

    // MARK: Microphone

    private var listening: Bool { capture.phase == .listening || capture.phase == .preparing }

    private var microphone: some View {
        Image(systemName: listening ? "waveform" : "mic.fill")
            .font(.system(size: 34, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 88, height: 88)
            .background(listening ? Theme.warning : Theme.purpleFill, in: Circle())
            .symbolEffect(.variableColor.iterative, isActive: capture.phase == .listening)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !holding else { return }
                    holding = true
                    // Letting go before listening has started (the first time asks for the microphone) stops it as soon as it starts.
                    Task { await capture.start(); if !holding { await capture.stop() } }
                }
                .onEnded { _ in
                    // Listening lasts only while the button is held.
                    holding = false
                    if capture.phase == .listening { Task { await capture.stop() } }
                })
            .accessibilityElement()
            .accessibilityLabel(listening ? "Stop listening" : "Start listening")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { Task { if listening { await capture.stop() } else { await capture.start() } } }
            .accessibilityIdentifier("voice.microphone")
    }
}

/// Under the place picker on the new-thing screen: one tap chooses the places the person said. They're made when the
/// thing is saved, reusing any that exist.
struct NewPlaceSuggestion: View {
    @Environment(LocaliserStore.self) private var store
    let spoken: SpokenPlace
    let choose: () -> Void

    var body: some View {
        let parent = spoken.parentID.flatMap { id in store.places.first { $0.id == id } }
        let words = spoken.levels.joined(separator: " › ")
        Button(action: choose) {
            if spoken.levels.count > 1 {
                Label(parent.map { "New places: \(words) in \($0.name)" } ?? "New places: \(words)", systemImage: "plus.circle")
            } else {
                Label(parent.map { "New place: \(words) in \($0.name)" } ?? "New place: \(words)", systemImage: "plus.circle")
            }
        }
        .accessibilityIdentifier("voice.newPlace")
    }
}
