import SwiftUI
import ContactsUI

/// "Lend it…": who has it, and when to ask for it back. Only the name is kept.
struct LendSheet: View {
    @Environment(LocaliserStore.self) private var store
    @Environment(ReminderService.self) private var reminders
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let item: Belonging
    @State private var person = ""
    @State private var askBack = true
    @State private var day = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
    @State private var picking = false
    @State private var saving = false
    @State private var error: String?

    /// Today while a reminder can still come today, otherwise tomorrow.
    private var earliest: Date {
        ReminderPlan.askBackHour(on: CalendarDay(.now)) == nil ? Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now : .now
    }
    private var askAt: Date? {
        let chosen = CalendarDay(day)
        return ReminderPlan.askBackHour(on: chosen).flatMap { chosen.date(hour: $0) }
    }

    var body: some View {
        SheetForm {
            Section {
                TextField("Who has it?", text: $person).textContentType(.name).accessibilityIdentifier("lend.person")
                Button { picking = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle").font(.system(size: 20)).frame(width: 26).accessibilityHidden(true)
                        Text("Choose from Contacts").font(.wbBody.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(Theme.purpleInk)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Choose from Contacts")
            } footer: { Text("Hereabouts keeps only the name. It doesn't read your contacts.").foregroundStyle(Theme.secondary) }
            Section {
                Toggle("Remind me to ask for it back", isOn: $askBack)
                if askBack {
                    DatePicker("Ask on", selection: $day, in: earliest..., displayedComponents: .date)
                    if reminders.isOff, let url = URL(string: UIApplication.openSettingsURLString) {
                        Button("Open notification settings", systemImage: "bell.slash") { UIApplication.shared.open(url) }
                    }
                }
            } footer: {
                if askBack, reminders.isOff {
                    Text("Notifications are off for Hereabouts, so this reminder can't reach you.").foregroundStyle(Theme.warning).accessibilityIdentifier("lend.remindersOff")
                } else if askBack, let askAt {
                    Text("You'll get a reminder at \(askAt.formatted(date: .omitted, time: .shortened)).").foregroundStyle(Theme.secondary)
                }
            }
        }
        // Read again on coming back from the notification settings.
        .task(id: scenePhase) { await reminders.checkPermission() }
        .groundBackground()
        .background(ContactNamePicker(isPresented: $picking) { person = $0 })
        .safeAreaInset(edge: .bottom) {
            Button("Lend it") { save() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(saving || person.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("lend.save")
                .padding(.horizontal, 20).padding(.vertical, 12).background(Theme.ground)
        }
        .navigationTitle("Lend \(item.name)").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        .alert("Couldn't lend it", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }

    private func save() {
        do {
            // If today's last hour went by while this was open, it's tomorrow's reminder rather than none.
            let chosen = CalendarDay(day)
            let hour = ReminderPlan.askBackHour(on: chosen)
            try store.lend(item, to: person, askBackOn: askBack ? (hour == nil ? CalendarDay(earliest) : chosen) : nil, hour: hour ?? 9)
        } catch { self.error = error.plainMessage(); return }
        guard askBack, reminders.neverAsked else { dismiss(); return }
        // A reminder was just asked for, so this is when to ask about notifications. The thing is lent either way.
        saving = true
        Task { await reminders.enable(); dismiss() }
    }
}

/// Apple's contact picker runs outside the app, so it needs no Contacts permission.
struct ContactNamePicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var chosen: (String) -> Void

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil else { return }
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactGivenNameKey, CNContactFamilyNameKey]
        Task { @MainActor in host.present(picker, animated: true) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor final class Coordinator: NSObject, @preconcurrency CNContactPickerDelegate {
        var parent: ContactNamePicker
        init(parent: ContactNamePicker) { self.parent = parent }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let name = CNContactFormatter.string(from: contact, style: .fullName) ?? contact.givenName
            if !name.isEmpty { parent.chosen(name) }
            parent.isPresented = false
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            parent.isPresented = false
        }
    }
}
