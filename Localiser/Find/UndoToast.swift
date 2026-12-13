import SwiftUI

/// Appears for a few seconds after a permanent deletion or a move of several things, with an Undo button.
struct UndoToast: View {
    @Environment(LocaliserStore.self) private var store
    @State private var error: String?

    static func text(_ kind: Undoable.Kind) -> String {
        switch kind {
        case .deleted(let name): String(localized: "Deleted \u{201C}\(name)\u{201D}")
        case .moved(1, let place?): String(localized: "Moved 1 thing to \(place).")
        case .moved(let count, let place?): String(localized: "Moved \(count) things to \(place).")
        case .moved(1, nil): String(localized: "Moved 1 thing. It has no place now.")
        case .moved(let count, nil): String(localized: "Moved \(count) things. They have no place now.")
        }
    }

    static func announcement(_ kind: Undoable.Kind) -> String {
        if case .deleted(let name) = kind { return String(localized: "Deleted \(name). Undo is available.") }
        return String(localized: "\(text(kind)) Undo is available.")
    }

    /// After an Undo that didn't work: what it would have taken back is still so.
    static func stillSo(_ kind: Undoable.Kind) -> String {
        if case .deleted(let name) = kind { return String(localized: "\u{201C}\(name)\u{201D} is still deleted.") }
        return String(localized: "The move still stands.")
    }

    /// A move of several things takes longer to check than one name does. Twice as long when someone has to find the button
    /// by ear or with a switch.
    static func seconds(_ kind: Undoable.Kind, assisted: Bool) -> Int {
        let seconds = switch kind { case .deleted: 5; case .moved: 15 }
        return assisted ? seconds * 2 : seconds
    }

    var body: some View {
        // The note goes the moment Undo is tapped. The alert belongs to what stays, or a failure would go with it.
        ZStack { note }
            .alert("Couldn't undo", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {} message: { Text(error ?? "") }
    }

    @ViewBuilder private var note: some View {
        if let change = store.undoable {
            HStack(spacing: 12) {
                Text(Self.text(change.kind)).font(.wbBody).foregroundStyle(Theme.ink).lineLimit(3)
                Spacer(minLength: 8)
                Button("Undo") {
                    do { try store.undoLastChange() } catch { self.error = Self.stillSo(change.kind) }
                }
                .font(.wbItem).foregroundStyle(Theme.purpleInk).frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("undo")
            }
            .card()
            .frame(maxWidth: FindView.readingWidth)
            .padding(.horizontal, 16)
            .padding(.bottom, 64)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: change.id) {
                AccessibilityNotification.Announcement(Self.announcement(change.kind)).post()
                let assisted = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
                try? await Task.sleep(for: .seconds(Self.seconds(change.kind, assisted: assisted)))
                if store.undoable?.id == change.id { withAnimation { store.forgetUndo() } }
            }
        }
    }
}
