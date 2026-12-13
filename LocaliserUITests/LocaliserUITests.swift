import XCTest
import StoreKitTest

@MainActor final class LocaliserUITests: XCTestCase {
    /// These drive the compact layout's tab bar. An iPad shows the wide layout, which LocaliserWideUITests covers.
    override func setUpWithError() throws {
        if UIDevice.current.userInterfaceIdiom == .pad { throw XCTSkip("The iPhone tests drive the compact tab bar; the wide layout has its own tests.") }
    }

    func testSettingsExportsAndProAreReachable() throws {
        continueAfterFailure = false
        let storeKit = try openLocalStoreKit()
        defer { withExtendedLifetime(storeKit) {} }
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Find"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.tabBars.buttons.allElementsBoundByIndex.map(\.label), ["Find", "Places", "Trips", "Lent out", "Settings"], "Lent out sits left of Settings, which stays rightmost (owner, 12 Nov)")
        for tab in ["Find", "Places", "Trips", "Lent out", "Settings"] {
            app.tabBars.buttons[tab].tap()
            let image = XCTAttachment(screenshot: app.screenshot()); image.name = "Tab \(tab)"; image.lifetime = .keepAlways; add(image)
            try audit(app, [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
        }
        app.tabBars.buttons["Settings"].tap()
        let pro = app.buttons["Hereabouts Unlimited"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Reminders"].exists, "Settings explains reminders and offers to turn them on")
        pro.tap()
        // One purchase, no plans to choose (Dec 2026), then the plan you're on and Free and Unlimited side by side.
        XCTAssertTrue(app.staticTexts["Make room for everything."].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Pay once. No subscription."].exists)
        XCTAssertTrue(app.staticTexts["Free and Unlimited"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Things' AND value BEGINSWITH 'Free: '")).firstMatch.exists, "The table's rows read both columns\n\(app.debugDescription)")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Lending' AND value == 'Free: Included. Unlimited: Included.'")).firstMatch.exists, "Lending has its own row, free on both plans (beta feedback, 12 Nov)\n\(app.debugDescription)")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Automatic backups' AND value == 'Free: Included. Unlimited: Included.'")).firstMatch.exists, "Backups are free (Dec 2026)\n\(app.debugDescription)")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'trial' OR label CONTAINS[c] 'subscribe' OR label CONTAINS 'Pro'")).firstMatch.exists, "No trial, subscription or Pro wording for a new customer\n\(app.debugDescription)")
        // The price is the App Store's own, from the local StoreKit configuration. iOS 26.5's local StoreKit service
        // doesn't serve products, so the price check runs on iOS 27.
        let buy = app.buttons["unlimited.buy"]
        if buy.waitForExistence(timeout: 10) {
            XCTAssertEqual(buy.label, "Unlock for $9.99")
        } else if #available(iOS 27, *) {
            XCTFail("The purchase should load on iOS 27 and later")
        } else {
            XCTAssertTrue(app.staticTexts["Unlimited isn't available to buy right now. Check your connection and try again."].exists)
        }
        for link in ["Privacy Policy", "Terms of Use"] {
            let element = app.links[link].exists ? app.links[link] : app.buttons[link]
            reveal(element, in: app); XCTAssertTrue(element.exists, "\(link) link is missing")
        }
        let restorePurchase = app.buttons["Restore purchase"]
        reveal(restorePurchase, in: app)
        XCTAssertTrue(restorePurchase.isHittable)
        let paywall = XCTAttachment(screenshot: app.screenshot()); paywall.name = "Hereabouts Unlimited"; paywall.lifetime = .keepAlways; add(paywall)
        try audit(app, [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
        app.navigationBars["Unlimited"].buttons["Settings"].tap()
        openBackups(in: app)
        let csv = app.buttons["Export a spreadsheet"]
        for _ in 0..<8 { if csv.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(csv.isHittable)
        let restoreFile = app.buttons["Back up everything"]
        for _ in 0..<8 { if restoreFile.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(restoreFile.isHittable)
        let backup = XCTAttachment(screenshot: app.screenshot()); backup.name = "Backup settings"; backup.lifetime = .keepAlways; add(backup)
        try audit(app, [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
        let erase = app.buttons["Erase this notebook"]
        reveal(erase, in: app); erase.tap()
        let continueErase = app.buttons["Continue to erase"]
        XCTAssertTrue(continueErase.waitForExistence(timeout: 5)); continueErase.tap()
        let confirmation = app.alerts["Erase this notebook?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertFalse(confirmation.buttons["Erase"].isEnabled)
        confirmation.buttons["Cancel"].tap()
    }

    /// The introduction asks nothing before the first thing (the home is "Home" until renamed), then finds that thing,
    /// then offers Siri by its name, then reminders (Dec 2026).
    func testOnboardingWritesFindsAndOffersSiri() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--show-onboarding"]
        app.launch()
        XCTAssertTrue(app.staticTexts["What do you often look for?"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["What do you call home?"].exists, "No home to name first")
        XCTAssertTrue(app.buttons["onboarding.say"].exists, "Voice is offered in English")
        XCTAssertTrue(app.staticTexts["Page 1 of 3"].exists, "Without a place there's no Siri page to count\n\(app.debugDescription)")
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        app.buttons["Passport"].tap()
        let room = app.textFields["Where do you keep it?"]
        room.tap(); room.typeText("Hall closet › Top shelf\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Page 1 of 4"].exists, "With a place, Siri gets a page\n\(app.debugDescription)")
        // No plan to choose here, only a line about the free plan (owner, 10 Nov).
        XCTAssertTrue(app.staticTexts["Your first 25 things are free. You can unlock more anytime in Settings."].exists, app.debugDescription)
        app.buttons["Write it down"].tap()
        XCTAssertTrue(app.staticTexts["Now try finding it."].waitForExistence(timeout: 5), app.debugDescription)
        let search = app.textFields["onboarding.search"]
        search.tap(); search.typeText("pas\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard's suggestion bar would fail the audit")
        let found = app.descendants(matching: .any)["onboarding.found"]
        XCTAssertTrue(found.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(found.label.contains("Passport") && found.label.contains("Hall closet › Top shelf"), found.label)
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        app.buttons["onboarding.next"].tap()
        XCTAssertTrue(app.staticTexts["Or just ask Siri."].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["“Where's my passport in Hereabouts?”"].exists, app.debugDescription)
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        app.buttons["onboarding.next"].tap()
        XCTAssertTrue(app.staticTexts["Reminders when you need them."].waitForExistence(timeout: 5))
        // Off until asked for, and asked for here or later in Settings.
        let recap = app.switches["onboarding.recap"].firstMatch, check = app.switches["onboarding.monthlyCheck"].firstMatch
        XCTAssertEqual(recap.value as? String, "0", app.debugDescription); XCTAssertEqual(check.value as? String, "0")
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        let last = XCTAttachment(screenshot: app.screenshot()); last.name = "Onboarding reminders"; last.lifetime = .keepAlways; add(last)
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.staticTexts["Passport"].waitForExistence(timeout: 5), app.debugDescription)
    }

    /// Skipping the first thing goes straight to reminders: there is nothing to find, and no Siri phrase to offer.
    func testOnboardingCanBeSkipped() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--show-onboarding"]
        app.launch()
        let later = app.buttons["I'll do this later"]
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        later.tap()
        XCTAssertTrue(app.staticTexts["Reminders when you need them."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Page 2 of 2"].exists, app.debugDescription)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Siri'")).firstMatch.exists, "Nothing is written down for Siri to find")
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.tabBars.buttons["Find"].waitForExistence(timeout: 5))
    }

    func testRecapStocktakeAndStillThere() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()

        // A thing nobody has looked at for months asks on its own page.
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("Winter")
        app.staticTexts["Winter tires"].firstMatch.tap()
        let still = app.buttons["item.stillThere"]
        XCTAssertTrue(still.waitForExistence(timeout: 5), app.debugDescription)
        still.tap()
        XCTAssertTrue(still.waitForNonExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        search.tap(); search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))

        // Find offers the recap, which leads into the stocktake.
        let readIt = app.buttons["Read it"]
        XCTAssertTrue(readIt.waitForExistence(timeout: 5), app.debugDescription)
        readIt.tap()
        XCTAssertTrue(app.navigationBars["Recap"].waitForExistence(timeout: 5))
        let recap = XCTAttachment(screenshot: app.screenshot()); recap.name = "Recap"; recap.lifetime = .keepAlways; add(recap)
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        let start = app.buttons["Start monthly check"]
        reveal(start, in: app); start.tap()

        XCTAssertTrue(app.staticTexts["Still there?"].waitForExistence(timeout: 5), app.debugDescription)
        let card = XCTAttachment(screenshot: app.screenshot()); card.name = "Monthly check"; card.lifetime = .keepAlways; add(card)
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        app.buttons["Still there"].tap()
        app.buttons["Don't have it anymore"].tap()
        let undo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Undo: keep")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(app.staticTexts["All checked. Your notebook's up to date."].waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["find.all"].waitForExistence(timeout: 5), "Back on Find")
        XCTAssertFalse(readIt.exists, "The recap is offered once a week")
        XCTAssertFalse(app.buttons["Start"].exists, "The stocktake is done for the month")
    }

    func testLendingAThingAndGettingItBack() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("Winter")
        app.staticTexts["Winter tires"].firstMatch.tap()
        app.buttons["More"].firstMatch.tap()
        app.buttons["Lend it…"].tap()
        let person = app.textFields["lend.person"]
        XCTAssertTrue(person.waitForExistence(timeout: 5), app.debugDescription)
        person.tap(); person.typeText("Sam")
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        app.buttons["lend.save"].tap()
        // Asking for a reminder is when the app first asks about notifications. Once answered, it never asks again.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        let back = app.buttons["item.back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["With Sam"].exists)
        // The thing page shows when to ask for it back, and can push that a week.
        let askBack = app.staticTexts["item.askBack"]
        XCTAssertTrue(askBack.exists, app.debugDescription)
        XCTAssertTrue(askBack.label.hasPrefix("Ask for it back: "), askBack.label)
        let before = askBack.label
        app.buttons["item.askAgain"].tap()
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", before), object: askBack)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 5), .completed)
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Back from Sam"].exists, app.debugDescription)
    }

    /// Saying where a thing already written down is offers to move it, shows both places, and saves straight from the
    /// card. The demo's drill is lent to Sam, so the card offers "It's back" first (Dec 2026).
    func testSayingWhereAThingAlreadyWrittenDownMovesIt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library", "--voice-transcript", "the cordless drill is back on the back wall of the garage"]
        app.launch()
        app.tabBars.buttons["Find"].tap()
        let say = app.buttons["find.say"]
        XCTAssertTrue(say.waitForExistence(timeout: 5))
        say.tap()
        app.buttons["voice.microphone"].tap()
        let next = app.buttons["voice.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.staticTexts["Move Cordless drill here?"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'With Sam since'")).firstMatch.exists, "The card says it's lent")
        XCTAssertTrue(app.buttons["voice.saveNew"].exists, "A second drill can still be written down")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Voice move card"; shot.lifetime = .keepAlways; add(shot)
        try audit(app, [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
        let move = app.buttons["voice.move"]
        XCTAssertEqual(move.label, "It's back. Put it here")
        move.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Moved: Cordless drill'")).firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["voice.done"].tap()
        app.tabBars.buttons["Lent out"].tap()
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch.waitForExistence(timeout: 2), "The drill is back, so it isn't lent out")
    }

    func testSayingWhereFillsTheNewThing() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library", "--voice-transcript", "the spare charger is in the blue tin on the garage back wall"]
        app.launch()
        app.tabBars.buttons["Find"].tap()
        let say = app.buttons["find.say"]
        XCTAssertTrue(say.waitForExistence(timeout: 5))
        say.tap()
        app.buttons["voice.microphone"].tap()
        let next = app.buttons["voice.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertTrue(app.textViews["voice.text"].waitForExistence(timeout: 5) || app.textFields["voice.text"].exists)
        next.tap()
        // The card says what will be saved, with the place it will make, before anything is saved (Dec 2026).
        let edit = app.buttons["voice.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), app.debugDescription)
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Spare charger' AND label CONTAINS 'Garage › Back wall › Blue tin' AND label CONTAINS 'New place: Blue tin'")).firstMatch
        XCTAssertTrue(card.exists, app.debugDescription)
        XCTAssertTrue(app.buttons["voice.save"].isEnabled)
        edit.tap()
        let name = app.textFields["item.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(name.value as? String, "Spare charger")
        let newPlace = app.buttons["voice.newPlace"]
        XCTAssertTrue(newPlace.waitForExistence(timeout: 5))
        XCTAssertEqual(newPlace.label, "New place: Blue tin in Back wall")
        // The place row reads like the Name field above it: "Place" in grey until one is chosen, then the place itself (beta feedback, 12 Nov).
        let place = app.buttons["place.picker"]
        XCTAssertEqual(place.label, "Place")
        XCTAssertEqual(place.value as? String, "No place yet")
        if app.keyboards.firstMatch.exists { app.keyboards.buttons.matching(NSPredicate(format: "label IN {'return', 'Return', 'done', 'Done'}")).firstMatch.tap() }
        // Only the place row is checked here: the grey "Place", then the place in full.
        func auditPlaceRow() throws {
            try app.performAccessibilityAudit(for: [.contrast, .textClipped]) { issue in
                guard let element = issue.element else { return true }
                return element.identifier != "place.picker" && element.label != "Place"
            }
        }
        try auditPlaceRow()
        newPlace.tap()
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ENDSWITH 'Back wall › Blue tin'"), object: place)
        XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 5), .completed, place.debugDescription)
        XCTAssertEqual(place.label, "Place")
        try auditPlaceRow()
        // The tin is only made on saving: leaving without saving makes nothing.
        app.navigationBars.buttons["Cancel"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        app.buttons["Add a thing"].tap()
        XCTAssertTrue(place.waitForExistence(timeout: 5)); place.tap()
        let find = app.searchFields["Find or add a place"]
        XCTAssertTrue(find.waitForExistence(timeout: 5), app.debugDescription)
        find.tap(); find.typeText("Blue tin")
        XCTAssertTrue(app.buttons["place.create"].waitForExistence(timeout: 5), "There's no blue tin yet\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["Garage › Back wall › Blue tin"].exists)
    }

    /// Lent out is its own tab, left of Settings (beta feedback, the owner's call, 12 Nov): what's lent, and lending something from there.
    func testLentOutTabListsWhatIsLentAndLendsSomething() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()
        let tabs = app.tabBars.buttons
        XCTAssertTrue(tabs["Lent out"].waitForExistence(timeout: 10))
        tabs["Lent out"].tap()
        XCTAssertTrue(app.navigationBars["Lent out"].waitForExistence(timeout: 5))
        let drill = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch
        XCTAssertTrue(drill.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(drill.label.contains("With Sam"), drill.label)
        XCTAssertTrue(drill.label.contains("Ask for it back"), "Each thing says when to ask for it back: \(drill.label)")
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        // Places no longer lists what's lent.
        tabs["Places"].tap()
        XCTAssertTrue(app.staticTexts["Garage"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch.exists, "The Lent out section moved to its own tab")
        // Lend something from the tab: pick the thing, then the Lend it sheet.
        tabs["Lent out"].tap()
        app.navigationBars["Lent out"].buttons["Lend something"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), app.debugDescription)
        let offered = app.buttons.matching(identifier: "lend.thing")
        XCTAssertTrue(offered.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(offered.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).count, 0, "What's already lent isn't offered")
        search.tap(); search.typeText("Winter")
        let tires = offered.matching(NSPredicate(format: "label BEGINSWITH 'Winter tires'")).firstMatch
        XCTAssertTrue(tires.waitForExistence(timeout: 5), app.debugDescription)
        tires.tap()
        let person = app.textFields["lend.person"]
        XCTAssertTrue(person.waitForExistence(timeout: 5), "Picking a thing goes straight to Lend it\n\(app.debugDescription)")
        person.tap(); person.typeText("Ana")
        app.buttons["lend.save"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        XCTAssertTrue(person.waitForNonExistence(timeout: 5))
        let lentTires = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Winter tires'")).firstMatch
        XCTAssertTrue(lentTires.waitForExistence(timeout: 5), "It's on the list now\n\(app.debugDescription)")
        // Open it and mark it back: it leaves the list.
        lentTires.tap()
        let back = app.buttons["item.back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), app.debugDescription)
        back.tap()
        XCTAssertTrue(app.staticTexts["Back from Ana"].waitForExistence(timeout: 5), app.debugDescription)
        app.navigationBars.buttons["Lent out"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Lent out"].waitForExistence(timeout: 5))
        XCTAssertTrue(lentTires.waitForNonExistence(timeout: 5), "Back, so no longer lent out")
        XCTAssertTrue(drill.exists)
    }

    /// "Text Sam" on a lent thing (the owner's yes, 12 Nov). The simulator has no Messages, so the note is shared instead;
    /// on a phone, Messages opens with it written and the lender picks who it goes to.
    func testTextingTheBorrowerOffersTheNote() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Lent out"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Lent out"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch.tap()
        let text = app.buttons["item.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(text.label, "Text Sam")
        XCTAssertTrue(app.buttons["item.askAgain"].exists, "Asking again next week is still beside it")
        // Only the two buttons are checked here; the rest of the page slides under the bars' glass.
        try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .textClipped]) { issue in
            guard let element = issue.element else { return true }
            return !["item.text", "item.askAgain"].contains(element.identifier)
        }
        text.tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 8), "The share sheet opens\n\(app.debugDescription)")
        let note = sheet.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Hi Sam, could I have my Cordless drill back when you get a chance?")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "...with the note written\n\(app.debugDescription)")
        // Closing it leaves the thing as it was: still lent to Sam.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["item.back"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'With Sam'")).firstMatch.exists)
    }

    func testSeveralThingsFromOnePhoto() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--stand-in-shelf-reader"]
        app.launch()
        app.tabBars.buttons["Find"].tap()
        app.buttons["Add a thing"].tap()
        XCTAssertFalse(app.buttons["item.several"].exists, "Only offered once there's a photo")
        app.buttons["Add photo"].tap()
        app.buttons["Choose from library"].tap()
        XCTAssertTrue(app.staticTexts["Loading..."].firstMatch.waitForNonExistence(timeout: 20))
        let picker = app.navigationBars["Photos"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let onboardingClose = app.buttons["Close"].firstMatch
        if onboardingClose.exists { onboardingClose.tap() }
        let fixture = app.images["PXGGridLayout-Info"].firstMatch
        XCTAssertTrue(fixture.waitForExistence(timeout: 10))
        fixture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 10))
        let several = app.buttons["item.several"]
        XCTAssertTrue(several.waitForExistence(timeout: 5), app.debugDescription)
        // Choosing the photo puts the cursor in the name field a moment later. Tapping "several" while that is
        // still settling closes the whole sheet, so wait for the cursor as a person would.
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: app.textFields["item.name"])
        // If the system doesn't hand the cursor back after the photo picker closes (seen on iOS 27), a person taps the field.
        if XCTWaiter.wait(for: [focused], timeout: 4) != .completed { app.textFields["item.name"].tap() }
        let focusedNow = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: app.textFields["item.name"])
        XCTAssertEqual(XCTWaiter.wait(for: [focusedNow], timeout: 5), .completed, app.debugDescription)
        several.tap()
        let save = app.buttons["shelf.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.textFields["Tape measure"].waitForExistence(timeout: 5) || app.textFields.matching(NSPredicate(format: "value == 'Tape measure'")).firstMatch.exists, app.debugDescription)
        XCTAssertEqual(save.label, "Write down 3 things")
        app.switches["Include Tape measure"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(save.label, "Write down 2 things")
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        // What was corrected is still there after looking for a place.
        func field(_ part: String) -> XCUIElement { app.textFields.matching(NSPredicate(format: "value CONTAINS %@", part)).firstMatch }
        field("Drill").tap(); field("Drill").typeText(" 18V ") // The cursor lands at one end or the other.
        let place = app.buttons.matching(identifier: "place.picker").element(boundBy: 1) // The first is the new thing's, underneath.
        reveal(place, in: app); place.tap()
        let back = app.navigationBars.buttons["Several things"].exists ? app.navigationBars.buttons["Several things"] : app.navigationBars.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), app.debugDescription)
        back.tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(field("18V").waitForExistence(timeout: 3), app.debugDescription)
        XCTAssertEqual(save.label, "Write down 2 things", "Tape measure is still unchecked")
        let done = app.buttons["shelf.doneTyping"]
        if done.waitForExistence(timeout: 2) { done.tap(); XCTAssertTrue(done.waitForNonExistence(timeout: 5)) }
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        // The new-thing sheet closes after the one on top of it, a moment later on iOS 26.5 (one run in three there
        // on 2026-11-11 caught it still closing), so wait for it as a person would.
        XCTAssertTrue(app.buttons["item.save"].waitForNonExistence(timeout: 5), "The new-thing sheet closes too")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '18V'")).firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Spirit level"].exists)
        XCTAssertFalse(app.staticTexts["Tape measure"].exists)
        #endif
    }

    /// Everything by name: pick two, move them together, and one Undo puts both back. Then the same from the place's page,
    /// with a thing that's lent out staying lent.
    func testMovingSeveralThingsAtOnce() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()
        func thing(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        func keep(_ name: String) { let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot) }
        let all = app.buttons["find.all"]
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        reveal(all, in: app); all.tap()
        XCTAssertTrue(app.navigationBars["All things"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(app.staticTexts["all.count"].label.lowercased(), "8 things")
        keep("All things")
        // Measured from the design colours on 2026-12-11, light then dark: names 16.2 and 14.3:1, places and the count 5.6:1 or
        // better, the filter 5.7 and 5.2:1. iOS 27 reports contrast here with no element, over rows behind the tab bar's glass.
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait], unresolvedContrast: true)

        app.buttons["all.select"].tap()
        XCTAssertTrue(app.buttons["Pick things to move"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.buttons["Pick things to move"].isEnabled)
        thing("Rain jacket").tap(); thing("Running shoes").tap()
        XCTAssertTrue(thing("Rain jacket").isSelected)
        keep("Picking things")
        app.buttons["Move 2 things"].tap()
        let drawer = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Left drawer'")).firstMatch
        XCTAssertTrue(drawer.waitForExistence(timeout: 5), app.debugDescription)
        drawer.tap()
        let said = app.staticTexts["Moved 2 things to Left drawer."]
        XCTAssertTrue(said.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(thing("Rain jacket").label.contains("Office › Left drawer"), thing("Rain jacket").label)
        XCTAssertTrue(app.buttons["all.select"].exists, "Picking ends once they've moved")
        app.buttons["Undo"].tap()
        XCTAssertTrue(said.waitForNonExistence(timeout: 5))
        XCTAssertTrue(thing("Rain jacket").label.contains("Hall closet"), thing("Rain jacket").label)
        XCTAssertTrue(thing("Running shoes").label.contains("Hall closet"), thing("Running shoes").label)

        // Something missing is asked about first, and saying yes still takes it to the place that was typed, made along with the move.
        thing("Base layers").tap()
        app.buttons["Not there"].tap()
        XCTAssertTrue(app.staticTexts["Last in"].waitForExistence(timeout: 5), app.debugDescription)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["all.select"].tap()
        thing("Base layers").tap(); thing("Rain jacket").tap()
        app.buttons["Move 2 things"].tap()
        XCTAssertTrue(drawer.waitForExistence(timeout: 5), app.debugDescription)
        let search = app.searchFields["Find or add a place"]
        search.tap(); search.typeText("Office > Top shelf")
        app.buttons["place.create"].tap()
        let yes = app.buttons["Yes, move all 2"]
        XCTAssertTrue(yes.waitForExistence(timeout: 5), app.debugDescription)
        keep("Something missing")
        yes.tap()
        XCTAssertTrue(app.staticTexts["Moved 2 things to Top shelf."].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(thing("Base layers").label.contains("Office › Top shelf"), thing("Base layers").label)
        XCTAssertFalse(thing("Base layers").label.contains("Missing"), thing("Base layers").label)

        app.buttons["all.filter"].tap()
        app.buttons["Lent out (1)"].tap()
        XCTAssertTrue(thing("Rain jacket").waitForNonExistence(timeout: 5))
        XCTAssertTrue(thing("Cordless drill").exists)

        app.tabBars.buttons["Places"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Office'")).firstMatch.tap()
        let here = app.buttons["place.moveHere"]
        XCTAssertTrue(here.waitForExistence(timeout: 5), app.debugDescription)
        here.tap()
        XCTAssertTrue(app.navigationBars["Move things here"].waitForExistence(timeout: 5))
        XCTAssertFalse(thing("Ski goggles").exists && thing("Ski goggles").isEnabled, "A packed thing stays with its trip")
        thing("Cordless drill").tap()
        XCTAssertTrue(app.staticTexts["Cordless drill stays with Sam. Only where you keep it changes."].waitForExistence(timeout: 5), app.debugDescription)
        // The stock search field reports "Text clipped" at larger sizes, so that check is left out here. Same colours as All things.
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .trait], unresolvedContrast: true)
        keep("Move things here")
        app.buttons["Move 1 thing"].tap()
        XCTAssertTrue(app.staticTexts["Moved 1 thing to Office."].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(thing("Cordless drill").label.contains("With Sam"), thing("Cordless drill").label)
    }

    /// Hints are cards in the list with a button that does the thing and Dismiss (owner, 14 November).
    func testHintsAreCardsInTheList() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library", "--show-tips"]
        app.launch()
        app.tabBars.buttons["Find"].tap()
        XCTAssertFalse(app.staticTexts["Putting things away?"].waitForExistence(timeout: 2), "Several things move together from All things or the place's page now")

        let search = app.searchFields.firstMatch
        search.tap(); search.typeText("Winter")
        app.staticTexts["Winter tires"].firstMatch.tap()
        let moved = app.staticTexts["Moved it?"]
        XCTAssertTrue(moved.waitForExistence(timeout: 5), app.debugDescription)
        let movedShot = XCTAttachment(screenshot: app.screenshot()); movedShot.name = "Moved it card"; movedShot.lifetime = .keepAlways; add(movedShot)
        // Ink on the note box measures 13.1:1 light and 14.3:1 dark; iOS 27 reports a contrast issue here with no element.
        try app.performAccessibilityAudit(for: [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait]) { issue in
            print("AUDIT-ISSUE \(issue.auditType.rawValue) | \(issue.compactDescription) | \(issue.element?.label ?? "-") | \(issue.element?.identifier ?? "-")")
            guard let element = issue.element else { return issue.auditType == .contrast }
            return !element.identifier.hasPrefix("hint.") && element.label != "Moved it?"
        }
        app.buttons["hint.move.dismiss"].tap()
        XCTAssertTrue(moved.waitForNonExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.staticTexts["Winter tires"].firstMatch.tap()
        XCTAssertTrue(app.buttons["item.move"].waitForExistence(timeout: 5))
        XCTAssertFalse(moved.exists, "Dismissed, it stays gone")
    }

    /// A sentence typed as the name can become the thing and its place, and nothing changes until it's picked.
    func testATypedSentenceBecomesAThingAndItsPlace() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()
        app.buttons["Add a thing"].tap()
        let field = app.textFields["item.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("the tape is in the hall closet")
        let reading = app.buttons["item.reading"]
        XCTAssertTrue(reading.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(reading.label, "Call it “Tape” and keep it in Hall closet")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Typed sentence"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertEqual(field.value as? String, "the tape is in the hall closet")
        reading.tap()
        XCTAssertEqual(field.value as? String, "Tape")
        XCTAssertTrue(reading.waitForNonExistence(timeout: 5))
        app.buttons["item.save"].tap()
        let tape = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tape'")).firstMatch
        XCTAssertTrue(tape.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(tape.label.contains("Hall closet"), tape.label)
    }

    /// Backing up is one tap in Settings, which then says what the backup holds.
    func testBackingUpNowSaysWhatItHolds() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let now = app.buttons["settings.backUpNow"]
        reveal(now, in: app); now.tap()
        XCTAssertTrue(app.staticTexts["Last backup now"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '8 things'")).firstMatch.exists, app.debugDescription)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Backups in Settings"; shot.lifetime = .keepAlways; add(shot)
        try audit(app, [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
        openBackups(in: app)
        let page = XCTAttachment(screenshot: app.screenshot()); page.name = "Backups and export"; page.lifetime = .keepAlways; add(page)
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait], unresolvedContrast: true)
    }

    func testAddingAndSwitchingHomes() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        app.tabBars.buttons["Places"].tap()
        XCTAssertFalse(app.buttons["home.switcher"].exists, "One home needs no switcher")
        app.buttons["Kitchen"].firstMatch.tap()
        app.tabBars.buttons["Find"].tap()
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.homes"].tap()
        let add = app.buttons["home.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        add.tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("Mum's house")
        app.alerts.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Mum's house"].waitForExistence(timeout: 5))
        app.navigationBars["Homes"].buttons["Settings"].tap()
        app.tabBars.buttons["Places"].tap()
        let switcher = app.buttons["home.switcher"]
        XCTAssertTrue(switcher.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(switcher.value as? String, "Mum's house")
        XCTAssertTrue(app.staticTexts["Where do you keep things?"].exists, "The new home starts empty")
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Homes switcher"; shot.lifetime = .keepAlways; self.add(shot)
        app.tabBars.buttons["Trips"].tap()
        let tripsSwitcher = app.buttons["home.switcher"]
        XCTAssertTrue(tripsSwitcher.waitForExistence(timeout: 5), "Trips shows the chosen home")
        XCTAssertEqual(tripsSwitcher.value as? String, "Mum's house")
        app.tabBars.buttons["Places"].tap()
        switcher.tap()
        app.buttons.matching(NSPredicate(format: "label == 'Home' AND identifier != 'home.switcher'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Where do you keep things?"].waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(switcher.value as? String, "Home")
    }

    func testMovingAThingToAnotherHome() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        app.tabBars.buttons["Find"].tap()
        app.buttons["Add a thing"].tap()
        let field = app.textFields["item.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("Kettle")
        app.buttons["item.save"].tap()
        XCTAssertTrue(app.staticTexts["Kettle"].waitForExistence(timeout: 5))
        app.staticTexts["Kettle"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Settings"].tap()
        app.buttons["settings.homes"].tap()
        app.buttons["home.add"].tap()
        let homeName = app.alerts.textFields.firstMatch
        XCTAssertTrue(homeName.waitForExistence(timeout: 5))
        homeName.typeText("Mum's house")
        app.alerts.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Mum's house"].waitForExistence(timeout: 5))
        app.navigationBars["Homes"].buttons["Settings"].tap()
        app.tabBars.buttons["Find"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("Kettle")
        app.staticTexts["Kettle"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "item.home").firstMatch.label.hasSuffix("Home"))
        app.buttons["More"].tap()
        let move = app.buttons["Move to another home"]
        XCTAssertTrue(move.waitForExistence(timeout: 5)); move.tap()
        app.buttons["Mum's house"].firstMatch.tap()
        let top = app.buttons["Top level"]
        XCTAssertTrue(top.waitForExistence(timeout: 5))
        // The place chooser's stock search field reports "Text clipped" at larger sizes, so that check is left out here.
        try audit(app, [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
        top.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "item.home").firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "item.home").firstMatch.label.contains("Mum's house"))
    }

    func testEmptyCopiesOfAPlaceCanBeTidiedUp() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        app.tabBars.buttons["Places"].tap()
        app.buttons["Attic"].firstMatch.tap()
        app.navigationBars["Places"].buttons["Add a place"].tap()
        let name = app.textFields["place.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("Attic")
        app.buttons["Save"].tap()
        let tidy = app.buttons["places.tidy"]
        XCTAssertTrue(tidy.waitForExistence(timeout: 5), app.debugDescription)
        try audit(app, [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait])
        tidy.tap()
        app.buttons["Remove 1 copy"].tap()
        XCTAssertTrue(tidy.waitForNonExistence(timeout: 5))
    }

    /// The place editors are presented by the window (so a fold keeps them): they still open, cancel and save on the tabs.
    /// A trip and a Find result are pushed by value or by the window's selection, so they still open too.
    func testPlaceEditorsTripsAndFindResultsOpenFromTheirTabs() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        app.searchFields.firstMatch.tap(); app.searchFields.firstMatch.typeText("drill")
        let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5)); result.tap()
        XCTAssertTrue(app.navigationBars["Cordless drill"].waitForExistence(timeout: 5), "A Find result opens the thing")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Trips"].tap()
        let trip = app.staticTexts["Ski trip"].firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 5)); trip.tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5), "A trip opens from the list")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Places"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Garage'")).firstMatch.tap()
        app.buttons["Edit"].firstMatch.tap()
        let name = app.textFields["place.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Garage")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5), "Cancel closes the editor")
        app.buttons["Add a place"].firstMatch.tap()
        let inner = app.textFields["place.name"]
        XCTAssertTrue(inner.waitForExistence(timeout: 5)); inner.tap(); inner.typeText("Tool chest")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tool chest'")).firstMatch.waitForExistence(timeout: 5), "The new place is inside the Garage")
    }

    func testAppLinksOpenWritingDownAndPuttingAway() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        func follow(_ link: String) {
            app.open(URL(string: link)!)
            let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
            if open.waitForExistence(timeout: 3) { open.tap() }
        }
        follow("hereabouts://new")
        XCTAssertTrue(app.buttons["item.save"].waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["Cancel"].firstMatch.tap()
        follow("hereabouts://putaway")
        XCTAssertTrue(app.buttons["item.save"].waitForExistence(timeout: 5), "Put away opens the capture screen, photo first")
    }

    func testNotThereFoundItAndWriteDownFromAnEmptySearch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"]
        app.launch()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("Winter")
        app.staticTexts["Winter tires"].firstMatch.tap()
        let notThere = app.buttons["item.notThere"]
        XCTAssertTrue(notThere.waitForExistence(timeout: 5), app.debugDescription)
        notThere.tap()
        let found = app.buttons["item.found"]
        XCTAssertTrue(found.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Missing"].exists)
        found.tap()
        XCTAssertTrue(app.navigationBars["Where was it?"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Try here first"].exists || app.otherElements["Try here first"].exists, app.debugDescription)
        // iOS 27 flags its own glass Cancel button and search bar here, as on the existing place chooser.
        try audit(app, [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
        app.buttons["Garage › Back wall"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Noted. Next time, look in Garage › Back wall."].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(found.exists)
        app.navigationBars.buttons.firstMatch.tap()

        // A search that finds nothing offers to write the thing down, name and all.
        search.tap(); search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "Bike pump")
        let writeDown = app.buttons["find.writeDown"]
        XCTAssertTrue(writeDown.waitForExistence(timeout: 5), app.debugDescription)
        writeDown.tap()
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "Bike pump")
        app.buttons["item.save"].tap()
        XCTAssertTrue(app.staticTexts["Bike pump"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
    }

    /// A paced tour of the demo library for the App Store preview video. Runs only when asked:
    /// `TEST_RUNNER_PREVIEW_TOUR=<folder> xcodebuild … -only-testing:LocaliserUITests/LocaliserUITests/testPreviewTour test`
    /// The test writes `tour.ready` once the app is set up and waits for `tour.go`, so a script can start
    /// `xcrun simctl io <device> recordVideo` first; it writes `tour.done` at the end.
    func testPreviewTour() throws {
        guard let path = ProcessInfo.processInfo.environment["PREVIEW_TOUR"], !path.isEmpty else { throw XCTSkip("Set TEST_RUNNER_PREVIEW_TOUR to a folder to run the preview tour") }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
        func slowType(_ field: XCUIElement, _ text: String) { for character in text { field.typeText(String(character)); pause(0.08) } }
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library",
                               "--voice-transcript", "the spare charger is in the blue tin on the garage back wall"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let turnOn = app.buttons["Turn on reminders"]
        if turnOn.waitForExistence(timeout: 5) {
            turnOn.tap()
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
        }
        app.tabBars.buttons["Find"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        pause(1)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("tour.ready").path, contents: nil)
        let go = folder.appendingPathComponent("tour.go").path
        let deadline = Date().addingTimeInterval(120)
        while !FileManager.default.fileExists(atPath: go), Date() < deadline { pause(0.2) }
        pause(1.5)

        // Find: search, then open what it found.
        search.tap(); pause(0.4)
        slowType(search, "running")
        pause(1.2)
        app.staticTexts["Running shoes"].firstMatch.tap()
        pause(2.2)
        app.navigationBars.buttons.firstMatch.tap(); pause(0.6)
        for label in ["Close", "Cancel"] where app.buttons[label].exists { app.buttons[label].firstMatch.tap() }
        pause(0.6)

        // Say where it is.
        let say = app.buttons["find.say"]
        XCTAssertTrue(say.waitForExistence(timeout: 5))
        say.tap(); pause(0.8)
        app.buttons["voice.microphone"].tap()
        let next = app.buttons["voice.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        pause(2.2)
        next.tap()
        XCTAssertTrue(app.buttons["voice.edit"].waitForExistence(timeout: 5)); app.buttons["voice.edit"].tap()
        XCTAssertTrue(app.textFields["item.name"].waitForExistence(timeout: 5))
        if app.keyboards.firstMatch.exists { app.keyboards.buttons.matching(NSPredicate(format: "label IN {'return', 'Return', 'done', 'Done'}")).firstMatch.tap() }
        pause(2.4)
        app.buttons["Cancel"].firstMatch.tap(); pause(0.4)
        let discard = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Discard'")).firstMatch
        if discard.waitForExistence(timeout: 1) { discard.tap() }
        pause(0.6)

        // Lending.
        app.tabBars.buttons["Lent out"].tap(); pause(1.2)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["item.askBack"].waitForExistence(timeout: 5))
        pause(2.8)

        // Packing.
        app.tabBars.buttons["Trips"].tap(); pause(1)
        app.staticTexts["1 of 8 packed"].tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5))
        pause(2.6)

        // Places.
        app.tabBars.buttons["Places"].tap(); pause(1)
        app.staticTexts["Garage"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Garage"].waitForExistence(timeout: 5))
        pause(3)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("tour.done").path, contents: nil)
    }

    /// The footage for the Reddit ad (Docs/Marketing/REDDIT_VIDEO.md): one spare charger is said, kept, then found.
    /// Like the preview tour it waits for `tour.go`, so the recording can start first. Runs only when asked:
    /// `TEST_RUNNER_AD_TOUR=<folder> xcodebuild … -only-testing:LocaliserUITests/LocaliserUITests/testAdTour test`
    func testAdTour() throws {
        guard let path = ProcessInfo.processInfo.environment["AD_TOUR"], !path.isEmpty else { throw XCTSkip("Set TEST_RUNNER_AD_TOUR to a folder to run the ad tour") }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library",
                               "--voice-transcript", "the spare charger is in the blue tin on the garage back wall"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let turnOn = app.buttons["Turn on reminders"]
        if turnOn.waitForExistence(timeout: 5) {
            turnOn.tap()
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
        }
        app.tabBars.buttons["Find"].tap()
        let say = app.buttons["find.say"]
        XCTAssertTrue(say.waitForExistence(timeout: 5))
        pause(1)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("tour.ready").path, contents: nil)
        let go = folder.appendingPathComponent("tour.go").path
        let deadline = Date().addingTimeInterval(120)
        while !FileManager.default.fileExists(atPath: go), Date() < deadline { pause(0.2) }
        pause(1.5)

        // Say where it is, take the new place it heard, and keep it.
        say.tap(); pause(0.8)
        app.buttons["voice.microphone"].tap()
        let next = app.buttons["voice.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        pause(1.6)
        next.tap()
        XCTAssertTrue(app.buttons["voice.edit"].waitForExistence(timeout: 5)); app.buttons["voice.edit"].tap()
        XCTAssertTrue(app.textFields["item.name"].waitForExistence(timeout: 5))
        if app.keyboards.firstMatch.exists { app.keyboards.buttons.matching(NSPredicate(format: "label IN {'return', 'Return', 'done', 'Done'}")).firstMatch.tap() }
        pause(1.4)
        let newPlace = app.buttons["voice.newPlace"]
        XCTAssertTrue(newPlace.waitForExistence(timeout: 5))
        newPlace.tap()
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ENDSWITH 'Back wall › Blue tin'"), object: app.buttons["place.picker"])
        XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 5), .completed)
        pause(2.2)
        let save = app.buttons["item.save"]
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "Saving the spare charger closes the sheet")
        pause(1.5)

        // Find it again, then open it to show the whole path.
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); pause(0.5)
        search.typeText("charger")
        let found = app.staticTexts["Spare charger"].firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        pause(2.0)
        found.tap()
        pause(3.0)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("tour.done").path, contents: nil)
    }

    /// Store and design-review screenshots from the demo library. Runs only when asked:
    /// `TEST_RUNNER_STORE_SHOTS=<folder> xcodebuild … -only-testing:LocaliserUITests/LocaliserUITests/testStoreScreenshots test`
    func testStoreScreenshots() throws {
        guard let path = ProcessInfo.processInfo.environment["STORE_SHOTS"], !path.isEmpty else { throw XCTSkip("Set TEST_RUNNER_STORE_SHOTS to a folder to take store screenshots") }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = XCUIApplication()
        func shot(_ name: String) throws { try app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png")) }
        let storeKit = try openLocalStoreKit()
        defer { withExtendedLifetime(storeKit) {} }
        func arguments(_ extra: [String]) -> [String] { ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library"] + extra }
        // 2: say where it is, with the charger not written down yet.
        app.launchArguments = arguments(["--store-demo-before", "--voice-transcript", "The spare charger is in the blue tin on the back wall of the garage."])
        app.launch()
        // Reminders on, as a real user would have them, so Settings carries no warning badge. The permission outlasts the relaunches below.
        app.tabBars.buttons["Settings"].tap()
        let turnOn = app.buttons["Turn on reminders"]
        if turnOn.waitForExistence(timeout: 5) {
            turnOn.tap()
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
            XCTAssertTrue(turnOn.waitForNonExistence(timeout: 5))
        }
        func sayIt(_ first: String) throws {
            app.tabBars.buttons["Find"].tap()
            let say = app.buttons["find.say"]
            XCTAssertTrue(say.waitForExistence(timeout: 5))
            say.tap()
            app.buttons["voice.microphone"].tap()
            let next = app.buttons["voice.continue"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            XCTAssertTrue(app.textViews["voice.text"].waitForExistence(timeout: 5) || app.textFields["voice.text"].exists)
            if !first.isEmpty { try shot(first) }
            next.tap()
            let card = app.buttons.matching(NSPredicate(format: "identifier IN {'voice.save', 'voice.move'}")).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 5), app.debugDescription)
            sleep(1)
        }
        try sayIt("review-voice-heard")
        XCTAssertTrue(app.buttons["voice.save"].exists, app.debugDescription)
        XCTAssertFalse(app.buttons["voice.move"].exists, "The charger is new in this one")
        try shot("2-voice")
        app.terminate()
        // 3: say it has moved, and the card shows both places.
        app.launchArguments = arguments(["--store-demo", "--voice-transcript", "I moved the spare charger to the office left drawer."])
        app.launch()
        try sayIt("")
        XCTAssertTrue(app.staticTexts["Move Spare charger here?"].exists, app.debugDescription)
        XCTAssertEqual(app.buttons["voice.move"].label, "Move it")
        try shot("3-move")
        app.terminate()
        // 4: lending. The demo's drill was lent to Sam two evenings ago, so its history line fits the 9:41 status bar.
        app.launchArguments = arguments(["--store-demo"])
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Lent out"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Lent out"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["item.back"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["item.askBack"].waitForExistence(timeout: 5))
        try shot("4-lending")
        app.terminate()
        // 1, 5, 6: find, trip detail, backups and privacy. Then the Unlimited screen, for the product's review screenshot.
        app.launch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        app.tabBars.buttons["Find"].tap()
        search.tap(); search.typeText("charger\n")
        XCTAssertTrue(app.staticTexts["3 MATCHES"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Spare charger'")).firstMatch
        for other in ["Phone charger", "Travel charger"] {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", other)).firstMatch
            XCTAssertTrue(row.exists, other); XCTAssertLessThan(first.frame.minY, row.frame.minY, "The spare charger comes first")
        }
        try shot("1-find")
        app.tabBars.buttons["Trips"].tap()
        app.staticTexts["7 of 8 packed"].tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5))
        try shot("5-packing")
        // Leave the search field so the navigation bar's buttons come back.
        for label in ["Close", "Cancel"] where app.navigationBars.buttons[label].exists || app.buttons[label].exists {
            app.buttons[label].firstMatch.tap()
        }
        // Kept to try against the last one: a room with a box inside.
        let places = app.tabBars.buttons["Places"]
        XCTAssertTrue(places.waitForExistence(timeout: 5), app.debugDescription)
        places.tap()
        app.staticTexts["Garage"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Garage"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Back wall"].firstMatch.waitForExistence(timeout: 5))
        try shot("alt-places")
        let settings = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5), app.debugDescription)
        settings.tap()
        // 6: a real backup of the demo library, then the Privacy section below it. No prices, since the English shots stand in for every country.
        reveal(app.buttons["settings.backUpNow"], in: app); app.buttons["settings.backUpNow"].tap()
        XCTAssertTrue(app.staticTexts["Last backup now"].waitForExistence(timeout: 10), app.debugDescription)
        app.staticTexts["Backups and export"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.navigationBars["Settings"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: 2)), withVelocity: .slow, thenHoldForDuration: 0.5); sleep(1)
        XCTAssertTrue(app.switches["Automatic backups"].isHittable, app.debugDescription)
        try shot("6-private")
        app.swipeDown(); app.swipeDown()
        let pro = app.buttons["Hereabouts Unlimited"]
        reveal(pro, in: app); pro.tap()
        XCTAssertTrue(app.navigationBars["Unlimited"].waitForExistence(timeout: 5))
        // The product's review screenshot shows the purchase and its price, which sit on the first screen.
        XCTAssertTrue(app.buttons["unlimited.buy"].waitForExistence(timeout: 10), "The purchase didn't load")
        XCTAssertTrue(app.buttons["unlimited.buy"].isHittable, "The purchase button is on the review screenshot\n\(app.debugDescription)")
        try shot("review-pro")
        // Design review: the grouped lists and forms, which change the most between light and dark.
        app.navigationBars["Unlimited"].buttons["Settings"].tap()
        try shot("review-settings")
        let backups = app.buttons["settings.backups"]
        reveal(backups, in: app); backups.tap()
        XCTAssertTrue(app.navigationBars["Backups and export"].waitForExistence(timeout: 5))
        try shot("review-backups")
        app.navigationBars["Backups and export"].buttons["Settings"].tap()
        app.tabBars.buttons["Find"].tap()
        app.tabBars.buttons["Places"].tap()
        try shot("review-places")
        app.staticTexts["Garage"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Garage"].waitForExistence(timeout: 5))
        try shot("review-place")
        app.tabBars.buttons["Find"].tap()
        search.tap(); search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20)); search.typeText("running\n")
        app.staticTexts["Running shoes"].firstMatch.tap()
        XCTAssertTrue(app.buttons["item.move"].waitForExistence(timeout: 5))
        app.buttons["item.move"].tap()
        XCTAssertTrue(app.navigationBars["Choose a place"].waitForExistence(timeout: 5))
        try shot("review-chooser")
        app.navigationBars["Choose a place"].buttons["Cancel"].tap()
        app.navigationBars["Running shoes"].buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit thing"].waitForExistence(timeout: 5))
        try shot("review-editor")
        app.navigationBars["Edit thing"].buttons["Cancel"].tap()
        app.tabBars.buttons["Trips"].tap()
        // The trip page opened for its store shot is still on this tab.
        if !app.staticTexts["4 things"].waitForExistence(timeout: 2) { app.navigationBars.buttons.element(boundBy: 0).tap() }
        app.staticTexts["4 things"].tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5))
        try shot("review-kit")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.staticTexts["7 of 8 packed"].tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5))
        try shot("review-trip")
    }

    /// What App Review sees: a clean install of a Release build. Runs only when asked, in Release on an erased simulator:
    /// `TEST_RUNNER_RELEASE_WALKTHROUGH_DIR=<folder> xcodebuild … -configuration Release -only-testing:LocaliserUITests/LocaliserUITests/testFreshInstallReleaseWalkthrough test`
    /// Release needs `ENABLE_TESTABILITY=YES` on the command line. In a simulator the plans never load on a fresh install, in Debug or Release, so the Pro checks fail there. They're meant for a device (see `Docs/Verification/M45`).
    func testFreshInstallReleaseWalkthrough() throws {
        guard let path = ProcessInfo.processInfo.environment["RELEASE_WALKTHROUGH_DIR"], !path.isEmpty else { throw XCTSkip("Set TEST_RUNNER_RELEASE_WALKTHROUGH_DIR to a folder to walk through a fresh Release install") }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let storeKit = try openLocalStoreKit()
        defer { withExtendedLifetime(storeKit) {} }
        let app = XCUIApplication()
        func shot(_ name: String) throws { try app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png")) }
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        // 1. Skip the introduction.
        let later = app.buttons["I'll do this later"]
        XCTAssertTrue(later.waitForExistence(timeout: 10), app.debugDescription)
        try shot("1-introduction")
        later.tap()
        let notNow = app.buttons["Not now"]
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), app.debugDescription)
        notNow.tap()
        // The Find tab straight after install: watch the tips and the Siri tip's text.
        let findStart = Date()
        XCTAssertTrue(app.tabBars.buttons["Find"].waitForExistence(timeout: 10), app.debugDescription)
        try shot("2a-find-just-after-install")
        let siriText = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Ask Hereabouts where something is'")).firstMatch
        let siriShown = siriText.waitForExistence(timeout: 60)
        let siriDelay = Date().timeIntervalSince(findStart)
        print("M45 Siri tip text \(siriShown ? "appeared" : "did not appear") after \(String(format: "%.1f", siriDelay)) s")
        try shot("2b-find-siri-tip")
        // 2. Settings, then Unlimited.
        app.tabBars.buttons["Settings"].tap()
        try shot("2-settings")
        let pro = app.buttons["Hereabouts Unlimited"]
        reveal(pro, in: app); pro.tap()
        XCTAssertTrue(app.navigationBars["Unlimited"].waitForExistence(timeout: 5), app.debugDescription)
        // One purchase, priced by the App Store, and no subscription to choose.
        XCTAssertTrue(app.buttons["unlimited.buy"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.buttons["unlimited.restore"].exists)
        try shot("3-unlimited")
        app.navigationBars["Unlimited"].buttons["Settings"].tap()
        // 3. Add things one at a time until the free notebook is full.
        app.tabBars.buttons["Find"].tap()
        let free = 25
        for number in 1...free {
            let add = app.buttons["Add a thing"]
            XCTAssertTrue(add.waitForExistence(timeout: 5), "Thing \(number): no add button\n\(app.debugDescription)")
            add.tap()
            let name = app.textFields["item.name"]
            // The first tap can land while the previous sheet is still leaving; tap once more if nothing opened.
            if !name.waitForExistence(timeout: 3) { add.tap() }
            XCTAssertTrue(name.waitForExistence(timeout: 5), "Thing \(number)\n\(app.debugDescription)")
            name.tap(); name.typeText("Walkthrough thing \(number)")
            app.buttons["item.save"].tap()
            XCTAssertTrue(name.waitForNonExistence(timeout: 5), "Thing \(number) did not save\n\(app.debugDescription)")
        }
        try shot("4-free-notebook-full")
        // 4. One more opens the paywall instead of saving, and says why.
        app.buttons["Add a thing"].tap()
        let name = app.textFields["item.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), app.debugDescription)
        name.tap(); name.typeText("Walkthrough thing \(free + 1)")
        app.buttons["item.save"].tap()
        XCTAssertTrue(app.navigationBars["Unlimited"].waitForExistence(timeout: 5), "One more thing did not open the paywall\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["You've written down \(free) things, as many as the free notebook holds."].exists, app.debugDescription)
        XCTAssertTrue(app.buttons["unlimited.buy"].waitForExistence(timeout: 20), app.debugDescription)
        try shot("5-paywall-when-full")
    }

    func testLaunchTabsContrastAndClippingWithoutChangingTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        for tab in ["Find", "Places", "Trips", "Lent out"] {
            app.tabBars.buttons[tab].tap()
            if tab == "Lent out" { XCTAssertTrue(app.staticTexts["Nothing lent out"].waitForExistence(timeout: 5), app.debugDescription) }
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Contrast and clipping audit \(tab)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            try audit(app, [.contrast, .textClipped])
        }
        app.tabBars.buttons["Find"].tap()
        app.tabBars.buttons["Settings"].tap()
        openBackups(in: app)
        reveal(app.buttons["Restore from a backup"], in: app)
        let backup = XCTAttachment(screenshot: app.screenshot())
        backup.name = "Contrast and clipping audit Restore"
        backup.lifetime = .keepAlways
        add(backup)
        try audit(app, [.contrast, .textClipped])
        reveal(app.buttons["Erase this notebook"], in: app)
        let erase = XCTAttachment(screenshot: app.screenshot())
        erase.name = "Rendered erase warning"
        erase.lifetime = .keepAlways; add(erase)
    }

    func testTypographyAccessibilityOnLaunchTabs() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        for tab in ["Find", "Places", "Trips", "Lent out"] {
            app.tabBars.buttons[tab].tap()
            let labels: [String]
            switch tab {
            case "Find": labels = ["Add a thing"]
            case "Trips": labels = ["Make a checklist for a trip, check off things as you pack, and put them away when you're home."]
            default: labels = []
            }
            recordTypography(app, labels: labels, name: tab)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Typography audit \(tab)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            try audit(app, [.contrast, .dynamicType, .textClipped])
        }
        app.tabBars.buttons["Find"].tap()
        app.tabBars.buttons["Settings"].tap()
        let pro = app.buttons["Hereabouts Unlimited"]
        reveal(pro, in: app); pro.tap()
        recordTypography(app, labels: ["Make room for everything."], name: "Unlimited")
        reveal(app.buttons["Restore purchase"], in: app)
        let paywall = XCTAttachment(screenshot: app.screenshot())
        paywall.name = "Typography audit Unlimited"; paywall.lifetime = .keepAlways; add(paywall)
        // The audit can report contrast with no element on this screen. Checked by eye on the screenshot above (Dec 2026):
        // the headline and benefits are ink on paper, the button white on purple, captions pencil (#655C7A) on paper
        // (#F6F1E9) at 5.55:1, and the stamp purple on paper.
        try audit(app, [.contrast, .dynamicType, .textClipped], unresolvedContrast: true)
        app.navigationBars["Unlimited"].buttons["Settings"].tap()
        openBackups(in: app)
        recordTypography(app, labels: ["Restore from a backup"], name: "Backup")
        reveal(app.buttons["Back up everything"], in: app)
        let settings = XCTAttachment(screenshot: app.screenshot())
        settings.name = "Typography audit Backup"; settings.lifetime = .keepAlways; add(settings)
        try audit(app, [.contrast, .dynamicType, .textClipped])
    }

    /// Send feedback is a page in the app with a Send button, not an email to write (owner, 13 Nov). The stand-in for
    /// the site fails the first send, as if offline, and takes the next. The message stays after a failure.
    func testFeedbackIsWrittenAndSentInTheApp() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--feedback-stand-in"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Settings"].tap()
        let row = app.buttons["settings.feedback"]
        reveal(row, in: app); row.tap()
        XCTAssertTrue(app.navigationBars["Send feedback"].waitForExistence(timeout: 5), app.debugDescription)
        let message = app.descendants(matching: .any).matching(identifier: "feedback.message").firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), app.debugDescription)
        let send = app.buttons["feedback.send"]
        XCTAssertFalse(send.isEnabled, "Nothing to send yet")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Nothing from your notebook is sent.'")).firstMatch.exists, "The page says what's sent")
        let page = XCTAttachment(screenshot: app.screenshot()); page.name = "Send feedback"; page.lifetime = .keepAlways; add(page)
        try audit(app, [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])

        message.tap(); message.typeText("Lent out is my favourite tab.")
        XCTAssertFalse(send.isEnabled, "A name is needed too (Apple's rule for feedback forms, owner 13 Nov)")
        let name = app.textFields["feedback.name"]
        name.tap(); name.typeText("Sam")
        let email = app.textFields["feedback.email"]
        email.tap(); email.typeText("sam@")
        XCTAssertTrue(send.isEnabled)
        send.tap()
        XCTAssertTrue(app.staticTexts["Check the email address, or leave it blank."].waitForExistence(timeout: 5), app.debugDescription)
        email.tap(); email.typeText("example.com")
        send.tap()
        XCTAssertTrue(app.staticTexts["Couldn't send. Check your connection and try again."].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(message.value as? String, "Lent out is my favourite tab.", "A failed send keeps the message")
        send.tap()
        XCTAssertTrue(app.staticTexts["Thanks. Your feedback was sent."].waitForExistence(timeout: 10), app.debugDescription)
        let thanks = XCTAttachment(screenshot: app.screenshot()); thanks.name = "Feedback sent"; thanks.lifetime = .keepAlways; add(thanks)
        app.buttons["feedback.done"].tap()
        XCTAssertTrue(app.buttons["settings.feedback"].waitForExistence(timeout: 5), "Done goes back to Settings")
    }

    /// Runs an audit, ignoring Dynamic Type reports for navigation bar buttons. Those use the system's
    /// large content viewer rather than growing with the text size, which the audit flags anyway.
    /// `unresolvedContrast`: accept a contrast issue that comes with no element. Only for a screen whose
    /// contrast reports, when they do resolve, are text already measured from screenshots.
    private func audit(_ app: XCUIApplication, _ types: XCUIAccessibilityAuditType, unresolvedContrast: Bool = false) throws {
        try app.performAccessibilityAudit(for: types) { issue in
            print("AUDIT-ISSUE \(issue.auditType.rawValue) | \(issue.compactDescription) | \(issue.detailedDescription) | \(issue.element?.label ?? "-") | \(issue.element?.frame ?? .zero) | \(issue.element.map { "\($0.elementType.rawValue) \($0.identifier) exists=\($0.exists)" } ?? "no element")")
            guard let element = issue.element else { return unresolvedContrast && issue.auditType == .contrast }
            // On iOS 26.5 those same reports come with their element, a different few each run. Measured on 2026-11-11
            // from the audit's own element screenshots (light mode, flat glyph pixels): Yearly and Monthly are ink
            // #241B3D on paper #F6F1E9, 14.38:1; "Never renews." and the line about sharing a notebook are pencil
            // #655C7A on paper, 5.55:1. Only contrast, only text, only below iOS 27, only where the reports with no
            // element are already accepted.
            // The line of a list that shows through the tab bar's glass. It scrolls clear of it, and is measured there.
            if unresolvedContrast, issue.auditType == .contrast, element.elementType == .staticText,
               app.tabBars.firstMatch.exists, app.tabBars.firstMatch.frame.intersects(element.frame) { return true }
            if #unavailable(iOS 27) {
                if unresolvedContrast, issue.auditType == .contrast, element.elementType == .staticText { return true }
            }
            // Checked by eye on 2026-11-07, light and dark, default and largest size, measured from screenshot
            // pixels against the glass capsule itself: Cancel on Lend 6.8:1 light, 5.4:1 dark; Later on the monthly
            // check 6.5:1 light, 6.1:1 dark (it was 4.2:1 before Theme.barInkOnLilac). The audit samples the
            // capsule's soft edge and reports a failure. Only contrast, only a button inside a navigation bar, only
            // on iOS 27 or later. A new bar button over a tinted sheet needs the same measurement.
            if #available(iOS 27, *), issue.auditType == .contrast, element.elementType == .button,
               app.navigationBars.allElementsBoundByIndex.contains(where: { $0.frame.contains(element.frame) }) { return true }
            // Checked by eye on 2026-11-07 (screenshot, iOS 26.5, light mode): the Lend it button is white text on
            // the primary purple (#5B3DB8), 7.5:1 by the colour pair, and renders solid and sharp. The audit still
            // reports it on iOS 26.5 while a name is typed. Only contrast, only this button.
            if issue.auditType == .contrast, element.identifier == "lend.save" { return true }
            // Checked by screenshot on 2026-10-12: a sheet's first section header is ink on paper, but it starts
            // just under the bar and the audit samples it against the bar's scroll-edge band, as on Pro below.
            if issue.auditType == .contrast, element.elementType == .staticText, let bar = app.navigationBars.allElementsBoundByIndex.first(where: \.isHittable),
               element.frame.minY >= bar.frame.maxY, element.frame.minY < bar.frame.maxY + 24 { return true }
            if issue.auditType == .contrast, app.navigationBars["Unlimited"].isHittable {
                // Inspected rendered Pro labels on 2026-10-09, the same pairs on the Unlimited screen since Dec 2026. Flat
                // glyph/background pixels measure 14.38:1 (Packing kits), 5.55:1 (unavailable message), 5.65:1 (Restore).
                // Captions are the same pencil (#655C7A) on paper (#F6F1E9) pair, 5.55:1.
                // After scrolling to Restore, text that has slid into the bar's scroll-edge band
                // (bar 78–132, text from 133 on iPhone 17) is sampled against the blurred edge. Only text
                // starting within 24 points of the bar is exempt; it is ordinary text once scrolled back.
                if element.frame.minY < app.navigationBars["Unlimited"].frame.maxY + 24 { return true }
                if ["Packing kits", "Unlimited isn't available to buy right now. Check your connection and try again.", "Restore purchase"].contains(element.label) { return true }
                if element.label == "Write down as many things as you need." { return true }
            }
            // Verified by hand on 2026-10-09: this sentence is ink (#2A2140) on a white card, about 15:1,
            // yet the contrast audit samples the card's soft shadow edge and reports a failure.
            // The Packing empty card sentence is the same ink-on-white case, checked by eye the same day.
            if issue.auditType == .contrast && element.label.hasPrefix("Make a checklist for a trip") { return true }
            // Measured on 2026-10-10 in dark mode: the system search field's placeholder is #9F9EA9 on #2E2B36,
            // 5.24:1 on flat glyph pixels. The audit samples the anti-aliased edges and reports only a near miss.
            if issue.auditType == .contrast, element.elementType == .searchField, issue.compactDescription == "Contrast nearly passed" { return true }
            // Verified at Accessibility Extra Large: this Settings footer grows like every other footer.
            if issue.auditType == .dynamicType && element.label.hasPrefix("A backup holds your places") { return true }
            guard issue.auditType == .dynamicType else { return false }
            // Top bar buttons sit above the content, within the status and navigation bar area.
            return element.elementType == .button && element.frame.maxY < 140
        }
    }

    private func recordTypography(_ app: XCUIApplication, labels: [String], name: String) {
        var measurements = [[String: Any]]()
        for label in labels {
            let element = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
            reveal(element, in: app)
            XCTAssertTrue(element.exists && element.isHittable, "Typography text must remain reachable: \(label)")
            let frame = element.frame
            measurements.append(["label": label, "x": frame.minX, "y": frame.minY, "width": frame.width, "height": frame.height])
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Rendered typography \(name) \(measurements.count)"
            screenshot.lifetime = .keepAlways; add(screenshot)
        }
        let data = try! JSONSerialization.data(withJSONObject: measurements, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "Typography measurements \(name)"
        attachment.lifetime = .keepAlways; add(attachment)
    }

    func testNameOnlyCaptureSurvivesRelaunchAndCanBeFound() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        app.tabBars.buttons["Find"].tap()
        app.buttons["Add a thing"].tap()
        let name = "Verification cable \(UUID().uuidString.prefix(8))"
        let field = app.textFields["item.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText(name)
        app.buttons["item.save"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot()); screenshot.name = "Saved item"; screenshot.lifetime = .keepAlways; add(screenshot)
        app.staticTexts[name].tap()
        XCTAssertFalse(app.buttons["Add date"].exists, "Things have no dates of their own")
        app.terminate(); app.launch()
        app.tabBars.buttons["Find"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText(name)
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        app.staticTexts[name].tap()
        app.buttons["More"].tap()
        let remove = app.buttons["Delete permanently"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5)); remove.tap()
        let confirmDelete = app.buttons.matching(NSPredicate(format: "label == %@", "Delete permanently")).firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 5)); confirmDelete.tap()
        XCTAssertTrue(app.navigationBars["Hereabouts"].waitForExistence(timeout: 5))
    }

    func testKitTripPackingAndComingHome() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        app.tabBars.buttons["Trips"].tap()
        reveal(app.buttons["New kit"], in: app)
        app.buttons["New kit"].tap()
        let kitName = "Travel kit \(UUID().uuidString.prefix(6))"
        app.textFields["kit.name"].tap(); app.textFields["kit.name"].typeText(kitName)
        app.buttons["kit.save"].tap()
        reveal(app.staticTexts[kitName], in: app)
        app.staticTexts[kitName].tap()
        reveal(app.buttons["Add something to pack"], in: app)
        app.buttons["Add something to pack"].tap()
        let rowName = "Clothes \(UUID().uuidString.prefix(6))"
        app.textFields["kit.entry.name"].tap(); app.textFields["kit.entry.name"].typeText(rowName)
        app.buttons["kit.entry.save"].tap()
        reveal(app.buttons["Plan a trip with this kit"], in: app)
        app.buttons["Plan a trip with this kit"].tap()
        let tripName = "Trip \(UUID().uuidString.prefix(6))"
        app.textFields["trip.name"].tap(); app.textFields["trip.name"].typeText(tripName)
        app.buttons["trip.save"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        reveal(app.staticTexts[tripName], in: app)
        app.staticTexts[tripName].tap()
        reveal(app.staticTexts[rowName], in: app)
        app.staticTexts[rowName].tap()
        reveal(app.buttons["Pack all"], in: app)
        app.buttons["Pack all"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        for title in ["Check appliances", "Lock doors", "Take keys"] {
            let task = app.buttons["task.\(title)"]
            reveal(task, in: app)
            task.tap()
            XCTAssertTrue(task.isSelected)
        }
        reveal(app.buttons["I'm leaving"], in: app)
        app.buttons["I'm leaving"].tap()
        XCTAssertFalse(app.alerts["Not quite ready"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["Status: away"].waitForExistence(timeout: 5))
        reveal(app.buttons["I'm coming home"], in: app)
        app.buttons["I'm coming home"].tap()
        reveal(app.staticTexts[rowName], in: app)
        app.staticTexts[rowName].tap()
        reveal(app.buttons["Confirm unpacked"], in: app)
        app.buttons["Confirm unpacked"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        reveal(app.buttons["Finish trip"], in: app)
        app.buttons["Finish trip"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Status: finished"].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot()); screenshot.name = "Completed packing cycle"; screenshot.lifetime = .keepAlways; add(screenshot)
    }

    func testBackupExportsAndRestoresIntoFreshLibrary() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        app.buttons["Add a thing"].tap()
        let name = "Recovery item \(UUID().uuidString.prefix(8))"
        let field = app.textFields["item.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText(name)
        app.buttons["item.save"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        app.tabBars.buttons["Settings"].tap()
        openBackups(in: app)
        let export = app.buttons["Back up everything"]
        reveal(export, in: app); export.tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10), app.debugDescription)
        // A unique filename isolates this export without exercising Files folder creation.
        let uniqueName = UUID().uuidString
        let filename = app.textFields["DOCPicker.filenameTextField"]
        XCTAssertTrue(filename.waitForExistence(timeout: 5), app.debugDescription)
        filename.tap(); filename.typeText(uniqueName)
        let backupName = try XCTUnwrap(filename.value as? String)
        XCTAssertTrue(backupName.contains(uniqueName))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 10), app.debugDescription)
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString]
        app.launch()
        XCTAssertFalse(app.staticTexts[name].exists)
        app.tabBars.buttons["Settings"].tap()
        openBackups(in: app)
        let chooseBackup = app.buttons["Restore from a backup"]
        reveal(chooseBackup, in: app); chooseBackup.tap()
        // Every run leaves a backup in On My iPhone, so this one can sort out of view. Search for it, as the PDF test does.
        let savedFile = searchFilesPicker(app, for: uniqueName).matching(NSPredicate(format: "label BEGINSWITH %@", backupName)).firstMatch
        XCTAssertTrue(savedFile.waitForExistence(timeout: 10), app.debugDescription); savedFile.tap()
        let confirmation = app.alerts["Restore backup?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(confirmation.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "1 thing, saved")).firstMatch.exists)
        confirmation.buttons["Restore"].tap()
        app.navigationBars["Backups and export"].buttons["Settings"].tap()
        app.tabBars.buttons["Find"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5), app.debugDescription)
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Backup restored into fresh library"; screenshot.lifetime = .keepAlways; add(screenshot)
        #else
        throw XCTSkip("This recovery UI test writes synthetic data only in a dedicated simulator. Physical file-provider verification requires owner interaction.")
        #endif
    }

    private func openBackups(in app: XCUIApplication) {
        let backups = app.buttons["settings.backups"]
        reveal(backups, in: app); backups.tap()
        XCTAssertTrue(app.navigationBars["Backups and export"].waitForExistence(timeout: 5))
    }

    /// Searches the Files picker and returns its result cells. The results sit over the folder the picker opened in,
    /// which can hold the same file underneath, where it can't be tapped.
    private func searchFilesPicker(_ app: XCUIApplication, for text: String) -> XCUIElementQuery {
        let search = app.searchFields["Search"].firstMatch
        if search.waitForExistence(timeout: 5) { search.tap(); search.typeText(text) }
        let results = app.otherElements["DOCSearchControllerContainerViewIdentifier"]
        let scope: XCUIElement = results.waitForExistence(timeout: 5) ? results : app
        return scope.cells
    }

    /// Opens and resets the local StoreKit session in the test runner. Keep the result alive for the whole test.
    /// This alone doesn't give the app its plans: the app sees them only after a unit test has run since it was installed (M45).
    private func openLocalStoreKit(file: StaticString = #filePath) throws -> SKTestSession {
        let storeKitFile = URL(fileURLWithPath: "\(file)").deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("LocaliserTests/Localiser.storekit")
        let storeKit = try SKTestSession(contentsOf: storeKitFile)
        storeKit.resetToDefaultState(); storeKit.disableDialogs = true; storeKit.clearTransactions()
        return storeKit
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<16 {
            XCTAssertFalse(app.alerts.firstMatch.exists, "An unexpected alert prevents this workflow.", file: file, line: line)
            let bounds = app.frame
            let tabBar = app.tabBars.firstMatch
            let bottom = tabBar.isHittable ? tabBar.frame.minY : bounds.maxY - 20
            if element.exists {
                let middle = element.frame.midY
                if element.isHittable && middle > bounds.minY + 100 && middle < bottom - 10 { return }
                let moveDown = middle <= bounds.minY + 100
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: moveDown ? 0.8 : 0.4))
                start.press(forDuration: 0.05, thenDragTo: end)
                continue
            }
            app.swipeUp()
        }
        for _ in 0..<16 {
            if element.isHittable && element.frame.midY > app.frame.minY + 100 && element.frame.midY < app.frame.maxY - 40 { return }
            app.swipeDown()
        }
        XCTFail("Could not reach \(element)\n\(app.debugDescription)", file: file, line: line)
    }

}

/// M66: the wide layout (the Duo's inner screen and every iPad). Each test skips when the width is compact.
@MainActor final class LocaliserWideUITests: XCTestCase {
    private func launch(_ orientation: UIDeviceOrientation, demo: Bool = true, extra: [String] = []) throws -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = orientation
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString] + (demo ? ["--demo-library"] : []) + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["Home"].firstMatch.waitForExistence(timeout: 10))
        guard app.windows.firstMatch.horizontalSizeClass == .regular else { throw XCTSkip("This window is compact; the wide layout isn't shown.") }
        sleep(2) // Let the turn finish before anything is photographed.
        return app
    }

    private static let allAudits: XCUIAccessibilityAuditType = [.elementDetection, .hitRegion, .sufficientElementDescription, .trait, .textClipped]

    private func audit(_ app: XCUIApplication, _ types: XCUIAccessibilityAuditType = LocaliserWideUITests.allAudits) throws {
        try app.performAccessibilityAudit(for: types) { issue in
            print("AUDIT-ISSUE \(issue.auditType.rawValue) | \(issue.compactDescription) | \(issue.element?.label ?? "-") | \(issue.element?.frame ?? .zero)")
            // "Potentially inaccessible text" with no element is the audit's image scan guessing at the sheet's pale
            // placeholder text behind the dimmed sidebar; it names nothing to fix. Everything that names an element fails.
            if issue.auditType == .elementDetection && issue.element == nil { return true }
            // The one false positive: the audit calls a whole sidebar row (its element spans the sidebar, the left 340pt (440 at the largest text); which row varies
            // from run to run) "Text clipped", though its label is whole on screen
            // (see Docs/Verification/M66). Text clipped anywhere else, or in a sidebar row's own label, still fails.
            if issue.auditType == .textClipped, let element = issue.element, element.frame.minX < 40, element.frame.maxX < 450 { return true }
            // The same for a row's name beside its leader or symbol ("Hall closet" on Find, "Acknowledgments" in Settings, whole in
            // ipad13-portrait-find.png and the Settings shot; "Lent out" beside its count in the sidebar, whole in xl-find and in
            // the audit's own element picture, 12 Nov; "All things" the same way, 11 Dec). Matched by label so that every other
            // clipped text still fails.
            if issue.auditType == .textClipped, ["Hall closet", "Acknowledgments", "Lent out", "All things"].contains(issue.element?.label ?? "") { return true }
            // The Settings footer is set in the notebook caption face, which scales (relativeTo: .footnote), and it does grow
            // at this size; the audit calls it "partially unsupported" all the same. Since the plan row above was renamed
            // (Unlimited, Dec 2026) it names the toggle above the footer instead, though that row draws the same and is whole
            // in the audit's own picture. Only these two Reminders lines are excused.
            if issue.auditType == .dynamicType, (issue.element?.label ?? "").hasPrefix("Anyone who sees your Lock Screen") { return true }
            if issue.auditType == .dynamicType, issue.element?.label == "Monthly check" { return true }
            // And an element-less one, as with elementDetection above: nothing is named, so nothing can be fixed.
            if issue.auditType == .textClipped, issue.element == nil { return true }
            return false
        }
    }

    /// The screenshot is attached to the result. (Docs/Verification/M66 has simctl captures: a UI test's own screenshot
    /// comes back unrotated and cropped when the device is turned.)
    private func shot(_ app: XCUIApplication, _ orientation: UIDeviceOrientation, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = "\(orientation.isLandscape ? "landscape" : "portrait") \(name)"; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func addButtons(_ app: XCUIApplication) -> XCUIElementQuery { app.buttons.matching(NSPredicate(format: "label == 'Add a thing'")) }

    /// A sidebar row. The system gives the cell no label of its own, so it is found by the words inside it.
    private func row(_ name: String, _ app: XCUIApplication) -> XCUIElement {
        app.cells.containing(NSPredicate(format: "label == %@", name)).firstMatch
    }

    private var sidebarToggle: NSPredicate { NSPredicate(format: "label CONTAINS[c] 'sidebar'") }

    /// Shows the sidebar when it is hidden. It stays hidden or shown between launches, so a test can't assume either.
    private func showSidebar(_ app: XCUIApplication) {
        if row("Find", app).exists { return }
        let toggle = app.buttons.matching(sidebarToggle).firstMatch
        if toggle.waitForExistence(timeout: 3) { toggle.tap() }
        _ = row("Find", app).waitForExistence(timeout: 5)
    }

    /// Opens a sidebar entry. With the sidebar hidden, the tabs across the top reach Find, Trips, Lent out and Settings; the rest need the sidebar.
    private func openSection(_ name: String, in app: XCUIApplication) {
        let cell = row(name, app)
        if !cell.exists, ["Find", "Trips", "Lent out", "Settings"].contains(name), app.buttons[name].exists { app.buttons[name].firstMatch.tap(); return }
        if !cell.exists { showSidebar(app) }
        // The fixed sections are at the top, the places below them.
        let up = !["Search", "Find", "Trips", "Lent out", "Settings"].contains(name)
        // The sidebar's Add a thing button floats over its bottom rows (on the Duo's short inner screen, over Garage),
        // so a place that low would open the New thing sheet instead. The button's own frame is wrong there, so use the sidebar's.
        func reachable() -> Bool {
            guard cell.exists && cell.isHittable else { return false }
            let sidebar = app.collectionViews["Sidebar"]
            return !up || !sidebar.exists || cell.frame.maxY < sidebar.frame.maxY - 100
        }
        for _ in 0..<4 where !reachable() && app.collectionViews["Sidebar"].exists {
            // A short drag, so the row doesn't end up under the sidebar's own bar at the top.
            let sidebar = app.collectionViews["Sidebar"]
            sidebar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.7 : 0.5)).press(forDuration: 0.05, thenDragTo: sidebar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.5 : 0.7)))
            sleep(1) // Let the list settle before it is tapped.
        }
        // The Duo's inner screen has no sidebar: the places are tabs down its edge, so a button reaches them.
        let tab = app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        let target = cell.waitForExistence(timeout: 5) ? cell : tab
        XCTAssertTrue(target.exists, "\(name) is in the sidebar or the tab bar")
        target.tap()
    }

    private func walk(_ orientation: UIDeviceOrientation) throws {
        let app = try launch(orientation)
        if orientation.isLandscape { showSidebar(app) }
        shot(app, orientation, "find"); try audit(app)
        XCTAssertEqual(addButtons(app).count, 1, "One Add a thing at a time: the sidebar's, with the sidebar showing")
        openSection("Trips", in: app)
        XCTAssertTrue(app.navigationBars["Trips"].waitForExistence(timeout: 5)); shot(app, orientation, "trips"); try audit(app)
        openSection("Lent out", in: app)
        XCTAssertTrue(app.navigationBars["Lent out"].waitForExistence(timeout: 5)); shot(app, orientation, "lent"); try audit(app)
        openSection("Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5)); shot(app, orientation, "settings"); try audit(app)
        openSection("Garage", in: app)
        let drill = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch
        XCTAssertTrue(drill.waitForExistence(timeout: 5), "A place shows its things")
        shot(app, orientation, "places"); try audit(app)
        drill.tap()
        XCTAssertTrue(app.staticTexts["Cordless drill"].firstMatch.waitForExistence(timeout: 5), "A picked thing opens")
        XCTAssertFalse(app.staticTexts["Pick a thing"].exists, "The empty third column gave way to the thing")
        shot(app, orientation, "thing"); try audit(app)
        let add = app.buttons["Add a thing"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(app.textFields["item.name"].waitForExistence(timeout: 5), "New thing opens")
        shot(app, orientation, "new-thing"); try audit(app)
        app.buttons["Cancel"].tap()
    }

    func testEverySectionAndAThingSideways() throws { try walk(.landscapeLeft) }
    func testEverySectionAndAThingUpright() throws { try walk(.portrait) }

    /// The sidebar's Add a thing and Find's own bar are never on screen together.
    func testFindShowsItsOwnAddBarOnlyWithoutTheSidebar() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        XCTAssertEqual(addButtons(app).count, 1)
        let sidebarAdd = addButtons(app).firstMatch.frame
        XCTAssertLessThan(sidebarAdd.midX, app.frame.width / 2, "With the sidebar showing the one button is in it")
        let toggle = app.buttons.matching(sidebarToggle).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5)); toggle.tap()
        XCTAssertTrue(row("Find", app).waitForNonExistence(timeout: 5), "The sidebar is hidden")
        XCTAssertTrue(addButtons(app).firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(addButtons(app).count, 1, "Find's own bar comes back, and is the only one")
        XCTAssertGreaterThan(addButtons(app).firstMatch.frame.midX, app.frame.width / 4, "...centred on Find")
    }

    /// A home with no places: the sidebar lists the fixed sections only and the columns say what to do.
    func testAHomeWithNoPlaces() throws {
        let app = try launch(.landscapeLeft, demo: false)
        showSidebar(app)
        XCTAssertTrue(row("Find", app).exists)
        XCTAssertTrue(row("All places", app).exists)
        XCTAssertFalse(row("Garage", app).exists)
        XCTAssertTrue(app.staticTexts["Nothing here yet"].firstMatch.waitForExistence(timeout: 5), "Find says what to do")
        try audit(app)
        openSection("All places", in: app)
        XCTAssertTrue(app.staticTexts["Where do you keep things?"].firstMatch.waitForExistence(timeout: 5), "The places column is the empty state")
        shot(app, .landscapeLeft, "no-places"); try audit(app)
        let add = addButtons(app).firstMatch
        XCTAssertTrue(add.isHittable); add.tap()
        XCTAssertTrue(app.textFields["item.name"].waitForExistence(timeout: 5), "A thing can still be written down")
        app.buttons["Cancel"].tap()
    }

    /// Accessibility XL: the sidebar, the places column and Find stay readable, with nothing clipped.
    func testLargeTextStaysReadable() throws {
        let app = try launch(.landscapeLeft, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        showSidebar(app)
        shot(app, .landscapeLeft, "xl-find"); try audit(app, LocaliserWideUITests.allAudits.union(.dynamicType))
        // Settings first: it is at the top of the sidebar, and the Duo's short sidebar scrolls to reach a place.
        openSection("Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5)); shot(app, .landscapeLeft, "xl-settings")
        try audit(app, LocaliserWideUITests.allAudits.union(.dynamicType))
        openSection("Garage", in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch.waitForExistence(timeout: 5))
        shot(app, .landscapeLeft, "xl-place"); try audit(app, LocaliserWideUITests.allAudits.union(.dynamicType))
    }

    /// Rotating tears down and rebuilds the layout. The picked place and thing, the open sheet and what was typed stay.
    func testSelectionAndSheetSurviveARotation() throws {
        let app = try launch(.landscapeLeft)
        openSection("Garage", in: app)
        let drill = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch
        XCTAssertTrue(drill.waitForExistence(timeout: 5)); drill.tap()
        XCTAssertTrue(app.staticTexts["Cordless drill"].firstMatch.waitForExistence(timeout: 5))
        let add = app.buttons["Add a thing"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
        let name = app.textFields["item.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), app.debugDescription); name.tap(); name.typeText("Kettle")
        for orientation in [UIDeviceOrientation.portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            XCTAssertTrue(app.textFields["item.name"].waitForExistence(timeout: 8), "The sheet is still open after turning to \(orientation.rawValue)")
            XCTAssertEqual(app.textFields["item.name"].value as? String, "Kettle")
        }
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Cordless drill"].firstMatch.waitForExistence(timeout: 5), "The picked thing is still open")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.staticTexts["Cordless drill"].firstMatch.waitForExistence(timeout: 8), "...and after turning again")
    }

    // MARK: M67, the iPad's keyboard, pointer and windows

    private func isShowing(_ title: String, in app: XCUIApplication) -> Bool { app.navigationBars[title].waitForExistence(timeout: 5) }

    /// The Duo's simulator loses the first key press after a launch. ⌘1 shows Find, which is already showing, so it's harmless.
    private func wakeShortcuts(_ app: XCUIApplication) {
        app.typeKey("1", modifierFlags: .command)
        sleep(1)
    }

    /// ⌘N is New thing, ⌘F is search, and ⌘1 to ⌘5 are Find, Places, Trips, Lent out and Settings, in either orientation.
    func testKeyboardShortcutsOpenNewThingSearchAndTheSections() throws {
        let app = try launch(.landscapeLeft)
        wakeShortcuts(app)
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(isShowing("Trips", in: app), "⌘3 shows Trips")
        app.typeKey("4", modifierFlags: .command)
        XCTAssertTrue(isShowing("Lent out", in: app), "⌘4 shows Lent out")
        app.typeKey("5", modifierFlags: .command)
        XCTAssertTrue(isShowing("Settings", in: app), "⌘5 shows Settings")
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(isShowing("Places", in: app), "⌘2 shows Places")
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Home"].firstMatch.waitForExistence(timeout: 5), "⌘1 shows Find")
        XCTAssertTrue(app.navigationBars["Trips"].waitForNonExistence(timeout: 5))
        app.typeKey("f", modifierFlags: .command)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let focus = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: search)
        wait(for: [focus], timeout: 5) // ⌘F puts the cursor in search
        app.typeKey(.escape, modifierFlags: [])
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.textFields["item.name"].waitForExistence(timeout: 5), "⌘N opens New thing")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.textFields["item.name"].waitForNonExistence(timeout: 5))
    }

    /// With a sheet open the shortcuts do nothing: no second sheet, no section change behind it, and nothing waiting to pop up afterwards.
    func testShortcutsDoNothingWhileASheetIsOpen() throws {
        let app = try launch(.landscapeLeft)
        wakeShortcuts(app)
        app.typeKey("n", modifierFlags: .command)
        let name = app.textFields["item.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Kettle")
        for (key, flags) in [("n", XCUIElement.KeyModifierFlags.command), ("3", .command), ("4", .command), ("5", .command), ("2", .command), ("f", .command)] {
            app.typeKey(key, modifierFlags: flags)
        }
        XCTAssertEqual(app.textFields.matching(identifier: "item.name").count, 1, "Still the one sheet")
        XCTAssertEqual(name.value as? String, "Kettle", "What was typed is still there")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Trips"].exists, "⌘3 changed nothing behind the sheet")
        XCTAssertFalse(app.navigationBars["Lent out"].exists)
        XCTAssertFalse(app.navigationBars["Settings"].exists)
        XCTAssertFalse(app.textFields["item.name"].waitForExistence(timeout: 2), "No New thing waiting behind the sheet")
        // A sheet that a screen presents for itself counts too.
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(isShowing("Trips", in: app))
        app.typeKey("1", modifierFlags: .command)
        app.typeKey("5", modifierFlags: .command)
        XCTAssertTrue(isShowing("Settings", in: app))
    }

    /// A third-width Split View window is compact: Hereabouts shows the iPhone's tabs and no sidebar. XCUITest can't open Split View,
    /// so `--force-compact` (Debug) gives the window the compact width. A real window goes to O39.
    func testACompactWindowOnAnIPadGetsTheIPhoneLayout() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--ui-test-library", UUID().uuidString, "--demo-library", "--force-compact"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Home"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(app.windows.firstMatch.horizontalSizeClass, .compact)
        // The Duo's compact window draws its tabs as plain buttons, not in a tab bar.
        func tab(_ name: String) -> XCUIElement { app.tabBars.buttons[name].exists ? app.tabBars.buttons[name] : app.buttons[name].firstMatch }
        for name in ["Find", "Places", "Trips", "Lent out", "Settings"] {
            XCTAssertTrue(tab(name).waitForExistence(timeout: 5), "\(name) is a tab")
        }
        XCTAssertFalse(row("All places", app).exists, "No sidebar")
        XCTAssertEqual(addButtons(app).count, 1, "Find's own Add a thing bar, with no sidebar to hold one")
        tab("Places").tap()
        XCTAssertTrue(app.staticTexts["Garage"].firstMatch.waitForExistence(timeout: 5))
        wakeShortcuts(app)
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["Trips"].waitForExistence(timeout: 5), "The shortcuts work in this layout too")
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.textFields["item.name"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
    }

    /// Dragging a thing onto a place in the sidebar moves it there.
    func testDraggingAThingOntoAPlaceInTheSidebarMovesIt() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        // Garage and Bedroom both stay on screen in the Duo's short sidebar; Hall closet scrolls Bedroom away.
        openSection("Garage", in: app)
        let drill = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch
        XCTAssertTrue(drill.waitForExistence(timeout: 5))
        let bedroom = row("Bedroom", app)
        XCTAssertTrue(bedroom.exists, app.debugDescription)
        drill.press(forDuration: 1.0, thenDragTo: bedroom, withVelocity: .slow, thenHoldForDuration: 1.0)
        XCTAssertTrue(drill.waitForNonExistence(timeout: 8), "The thing left the Garage")
        openSection("Bedroom", in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch.waitForExistence(timeout: 5), "...and is in the Bedroom")
    }

    /// All things has its own row in the sidebar. What's picked there moves together when one of them is dragged.
    func testDraggingSeveralThingsFromAllThings() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        openSection("All things", in: app)
        func thing(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        XCTAssertTrue(thing("Rain jacket").waitForExistence(timeout: 5), app.debugDescription)
        thing("Rain jacket").tap()
        XCTAssertTrue(app.buttons["item.move"].waitForExistence(timeout: 5), "It opens beside the list")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "All things, wide"; shot.lifetime = .keepAlways; add(shot)
        app.buttons["all.select"].tap()
        thing("Base layers").tap(); thing("Rain jacket").tap()
        XCTAssertTrue(app.buttons["Move 2 things"].waitForExistence(timeout: 5), app.debugDescription)
        thing("Rain jacket").press(forDuration: 1.0, thenDragTo: row("Garage", app), withVelocity: .slow, thenHoldForDuration: 1.0)
        XCTAssertTrue(app.staticTexts["Moved 2 things to Garage."].waitForExistence(timeout: 8), app.debugDescription)
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Moved 2 things to Garage."].waitForNonExistence(timeout: 5))
        XCTAssertTrue(thing("Base layers").label.contains("Drawer 3"), thing("Base layers").label)
        // Archived in the column beside while it's picked: the move can go on without it, but not without saying so.
        app.buttons["all.select"].tap()
        thing("Base layers").tap(); thing("Rain jacket").tap()
        app.buttons["Archive this thing"].firstMatch.tap()
        let left = app.staticTexts["1 thing you picked can't move now, so it's left out."]
        XCTAssertTrue(left.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Move 1 thing"].exists)
        let bar = XCTAttachment(screenshot: app.screenshot()); bar.name = "One left out"; bar.lifetime = .keepAlways; add(bar)
        app.buttons["pick.clear"].tap()
        XCTAssertTrue(left.waitForNonExistence(timeout: 5))
    }

    // MARK: M65 fixes: leaving a Settings page, and links

    /// Opens a page in Settings by the identifier of its row, scrolling to it.
    private func openSettingsPage(_ identifier: String, in app: XCUIApplication) {
        openSection("Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ OR label == %@", identifier, identifier)).firstMatch
        for _ in 0..<12 where !row.exists {
            // A drag in the detail column, to the right of the sidebar.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.7)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.2)))
        }
        XCTAssertTrue(row.exists, "\(identifier) is in Settings")
        row.tap() // scrolls it into view
    }

    private func openLink(_ path: String, in app: XCUIApplication) {
        app.open(URL(string: "hereabouts://demo/\(path)")!)
    }

    private func drill(_ app: XCUIApplication) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch }

    /// Leaving an open Settings page through the sidebar used to quit the app.
    func testLeavingASettingsPageThroughTheSidebarKeepsTheAppRunning() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        openSettingsPage("settings.homes", in: app)
        XCTAssertTrue(app.navigationBars["Homes"].waitForExistence(timeout: 5))
        openSection("Garage", in: app)
        XCTAssertTrue(drill(app).waitForExistence(timeout: 5), "Garage shows after leaving Homes")
        XCTAssertEqual(app.state, .runningForeground)
        openSettingsPage("settings.homes", in: app)
        XCTAssertTrue(app.navigationBars["Homes"].waitForExistence(timeout: 5))
        openSection("Find", in: app)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5), "Find shows after leaving Homes")
        XCTAssertEqual(app.state, .runningForeground)
        // Coming back to Settings starts at the list.
        openSection("Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Homes"].exists)
    }

    /// A link that arrives while a Settings page is open does the same.
    func testALinkWhileASettingsPageIsOpenKeepsTheAppRunning() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        openSettingsPage("settings.homes", in: app)
        XCTAssertTrue(app.navigationBars["Homes"].waitForExistence(timeout: 5))
        openLink("item/Cordless%20drill", in: app)
        // Beside its room, or over the room's things where the screen is narrow.
        XCTAssertTrue(app.navigationBars["Cordless drill"].waitForExistence(timeout: 8) || drill(app).waitForExistence(timeout: 8), "The linked thing's room opens")
        XCTAssertTrue(app.navigationBars["Homes"].waitForNonExistence(timeout: 5), "...and the Settings page has gone")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// With two homes, a link to a thing in the other home opens the thing in Find and stays in this home.
    func testALinkToAThingInAnotherHomeOpensItInFind() throws {
        let app = try launch(.landscapeLeft, extra: ["--second-home"])
        openLink("item/Jam", in: app)
        XCTAssertTrue(app.staticTexts["Jam"].firstMatch.waitForExistence(timeout: 8), "Jam opens")
        XCTAssertTrue(app.staticTexts["Home"].firstMatch.exists, "...and this is still Home")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// A link to a place in the other home switches to that home and opens the place.
    func testALinkToAPlaceInAnotherHomeSwitchesHomes() throws {
        let app = try launch(.landscapeLeft, extra: ["--second-home"])
        openLink("place/Pantry", in: app)
        XCTAssertTrue(app.navigationBars["Pantry"].waitForExistence(timeout: 8), "The Pantry opens")
        XCTAssertTrue(app.staticTexts["Cabin"].firstMatch.exists, "...in the Cabin")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Jam'")).firstMatch.waitForExistence(timeout: 5))
    }

    /// A box label for a place inside a room opens that box, with Put things in this box, not the room.
    func testABoxLabelForANestedPlaceOpensTheBox() throws {
        let app = try launch(.landscapeLeft)
        openLink("place/Rack%202", in: app)
        XCTAssertTrue(app.navigationBars["Rack 2"].waitForExistence(timeout: 8), "Rack 2 itself opens")
        XCTAssertTrue(app.buttons["Put things in this box"].waitForExistence(timeout: 5))
        XCTAssertTrue(drill(app).waitForExistence(timeout: 5))
    }

    /// A box that is open inside its room is another stack with a bound path: leaving it for another room must not quit the app.
    func testLeavingABoxThroughTheSidebarKeepsTheAppRunning() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        openLink("place/Rack%202", in: app)
        XCTAssertTrue(app.navigationBars["Rack 2"].waitForExistence(timeout: 8))
        openSection("Bedroom", in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Base layers'")).firstMatch.waitForExistence(timeout: 5), "Bedroom shows")
        XCTAssertEqual(app.state, .runningForeground)
        // Tapping through Places inside is the same stack.
        openSection("Garage", in: app)
        let wall = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back wall'")).firstMatch
        XCTAssertTrue(wall.waitForExistence(timeout: 5)); wall.tap()
        XCTAssertTrue(app.navigationBars["Back wall"].waitForExistence(timeout: 5))
        openSection("Find", in: app)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: M65 fixes: editors in the window, trips and Find results kept across a fold

    /// The place editor and Add a place are presented by the window: they still open, cancel and save. (A real fold is O39.)
    func testThePlaceEditorsStillOpenCancelAndSave() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        openSection("Garage", in: app)
        XCTAssertTrue(app.navigationBars["Garage"].waitForExistence(timeout: 5))
        app.buttons["Place options"].tap()
        app.buttons["Edit"].tap()
        let name = app.textFields["place.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Garage")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5), "Cancel closes the editor")
        app.buttons["Place options"].tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.textFields["place.name"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.textFields["place.name"].waitForNonExistence(timeout: 5), "Save closes the editor")
        let add = app.buttons["Add a place"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
        let inner = app.textFields["place.name"]
        XCTAssertTrue(inner.waitForExistence(timeout: 5)); inner.tap(); inner.typeText("Tool chest")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tool chest'")).firstMatch.waitForExistence(timeout: 5), "The new place is inside the Garage")
    }

    /// Plan a trip, New kit, Edit trip and Edit kit are presented by the window too.
    func testTheTripAndKitEditorsStillOpenCancelAndSave() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        openSection("Trips", in: app)
        XCTAssertTrue(app.navigationBars["Trips"].waitForExistence(timeout: 5))
        app.buttons["Plan a trip"].firstMatch.tap()
        let tripName = app.textFields["trip.name"]
        XCTAssertTrue(tripName.waitForExistence(timeout: 5)); tripName.tap(); tripName.typeText("Lake weekend")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(tripName.waitForNonExistence(timeout: 5))
        let newKit = app.buttons["New kit"].firstMatch
        XCTAssertTrue(newKit.waitForExistence(timeout: 5)); newKit.tap()
        let kitName = app.textFields["kit.name"]
        XCTAssertTrue(kitName.waitForExistence(timeout: 5)); kitName.tap(); kitName.typeText("Beach kit")
        // The demo library already has the free plan's one kit, so Save would offer Pro: Cancel is the path to check.
        app.buttons["Cancel"].tap()
        XCTAssertTrue(kitName.waitForNonExistence(timeout: 5))
        // Edit trip, from the trip's own page.
        app.staticTexts["Ski trip"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5))
        app.buttons["Trip options"].tap()
        app.buttons["Edit trip"].tap()
        XCTAssertTrue(app.textFields["trip.name"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.textFields["trip.name"].waitForNonExistence(timeout: 5))
    }

    /// A trip opened from the Trips list is a page in a stack with a bound path. Leaving it for a place in the sidebar must not quit the app.
    func testLeavingATripThroughTheSidebarKeepsTheAppRunning() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        openSection("Trips", in: app)
        let trip = app.staticTexts["Ski trip"].firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 5)); trip.tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5))
        openSection("Garage", in: app)
        XCTAssertTrue(drill(app).waitForExistence(timeout: 5), "Garage shows after leaving the trip")
        XCTAssertEqual(app.state, .runningForeground)
        // The trip the sidebar lists opens directly; leaving that is the same.
        openSection("Trips", in: app)
        XCTAssertTrue(app.navigationBars["Trips"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Ski trip"].exists, "Coming back to Trips starts at the list")
        openSection("Find", in: app)
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// A result in Find opens the thing, with its name in the bar.
    func testAFindResultOpensTheThing() throws {
        let app = try launch(.landscapeLeft)
        showSidebar(app)
        openSection("Find", in: app)
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText("drill")
        let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5)); result.tap()
        XCTAssertTrue(app.navigationBars["Cordless drill"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// The iPad's six store screenshots, on its side so the wide layout shows. Runs only when asked:
    /// `TEST_RUNNER_STORE_SHOTS=<folder> xcodebuild … -only-testing:LocaliserUITests/LocaliserWideUITests/testIPadStoreScreenshots test`
    func testIPadStoreScreenshots() throws {
        guard let path = ProcessInfo.processInfo.environment["STORE_SHOTS"], !path.isEmpty else { throw XCTSkip("Set TEST_RUNNER_STORE_SHOTS to a folder to take store screenshots") }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // The app's own screenshot is cut off on its side, so take the whole screen and draw it the right way up.
        func shot(_ app: XCUIApplication, _ name: String) throws {
            sleep(1)
            let screen = XCUIScreen.main.screenshot().image, format = UIGraphicsImageRendererFormat()
            format.scale = screen.scale; format.opaque = true
            try UIGraphicsImageRenderer(size: screen.size, format: format).pngData { _ in screen.draw(at: .zero) }.write(to: folder.appendingPathComponent("\(name).png"))
        }
        func row(_ name: String, _ app: XCUIApplication) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        // 3: say it has moved, over the room it's in.
        var app = try launch(.landscapeLeft, extra: ["--store-demo", "--voice-transcript", "I moved the spare charger to the office left drawer."])
        openSection("Settings", in: app)
        let turnOn = app.buttons["Turn on reminders"]
        if turnOn.waitForExistence(timeout: 5) {
            turnOn.tap()
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
            XCTAssertTrue(turnOn.waitForNonExistence(timeout: 5))
        }
        openSection("Find", in: app)
        let say = app.buttons["find.say"]
        XCTAssertTrue(say.waitForExistence(timeout: 5)); say.tap()
        app.buttons["voice.microphone"].tap()
        XCTAssertTrue(app.buttons["voice.continue"].waitForExistence(timeout: 5)); app.buttons["voice.continue"].tap()
        XCTAssertTrue(app.staticTexts["Move Spare charger here?"].waitForExistence(timeout: 5), app.debugDescription)
        try shot(app, "3-move")
        app.terminate()
        // 1 and 4: the garage, its things, and one of them open beside the list.
        app = try launch(.landscapeLeft, extra: ["--store-demo", "--second-home"])
        openSection("Garage", in: app)
        XCTAssertTrue(app.staticTexts["Back wall"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        row("Spare charger", app).tap()
        XCTAssertTrue(app.buttons["item.move"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(row("Tape measure", app).exists, "The list stays beside the thing")
        try shot(app, "1-places")
        row("Cordless drill", app).tap()
        XCTAssertTrue(app.staticTexts["item.askBack"].waitForExistence(timeout: 5), app.debugDescription)
        try shot(app, "4-lending")
        // 2: every home at once, with this home's first.
        openSection("Find", in: app)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap(); search.typeText("charger\n")
        XCTAssertTrue(app.staticTexts["4 MATCHES"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(row("Camera charger", app).label.contains("Cabin"), row("Camera charger", app).label)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        try shot(app, "2-find")
        // 5: what's left on one side, what's packed on the other.
        openSection("Trips", in: app)
        app.staticTexts["7 of 8 packed"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Still to pack"].exists, app.debugDescription)
        try shot(app, "5-packing")
        // 6: backups and privacy.
        openSection("Settings", in: app)
        let now = app.buttons["settings.backUpNow"]
        for _ in 0..<4 where !(now.exists && now.isHittable) { app.swipeUp(velocity: .slow) }
        now.tap()
        XCTAssertTrue(app.staticTexts["Last backup now"].waitForExistence(timeout: 10), app.debugDescription)
        app.staticTexts["Backups and export"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.navigationBars["Settings"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: 2)), withVelocity: .slow, thenHoldForDuration: 0.5)
        try shot(app, "6-private")
    }

    /// Store screenshots for the Duo's inner screen, upright, from the demo library. Runs only when asked:
    /// `TEST_RUNNER_STORE_SHOTS=<folder> xcodebuild … -only-testing:LocaliserUITests/LocaliserWideUITests/testWideStoreScreenshots test`
    func testWideStoreScreenshots() throws {
        guard let path = ProcessInfo.processInfo.environment["STORE_SHOTS"], !path.isEmpty else { throw XCTSkip("Set TEST_RUNNER_STORE_SHOTS to a folder to take store screenshots") }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // On the Duo the test's own screenshot comes back black, so a script outside takes it with simctl: the test says the screen
        // is ready (`<name>.ready`) and waits for the script's `<name>.done`. It does this only when `external` is in the folder.
        let external = FileManager.default.fileExists(atPath: folder.appendingPathComponent("external").path)
        func store(_ app: XCUIApplication, _ name: String) throws {
            if external {
                try Data().write(to: folder.appendingPathComponent("\(name).ready"))
                let done = folder.appendingPathComponent("\(name).done")
                for _ in 0..<60 where !FileManager.default.fileExists(atPath: done.path) { sleep(1) }
                XCTAssertTrue(FileManager.default.fileExists(atPath: done.path), "The script took no screenshot of \(name)")
            } else {
                try app.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
            }
        }
        // 2: say where it is.
        var app = try launch(.portrait, extra: ["--voice-transcript", "the spare charger is in the blue tin on the garage back wall"])
        // Reminders on, so Settings carries no warning badge.
        openSection("Settings", in: app)
        let turnOn = app.buttons["Turn on reminders"]
        if turnOn.waitForExistence(timeout: 5) {
            turnOn.tap()
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
            XCTAssertTrue(turnOn.waitForNonExistence(timeout: 5))
        }
        openSection("Find", in: app)
        let say = app.buttons["find.say"]
        XCTAssertTrue(say.waitForExistence(timeout: 5)); say.tap()
        app.buttons["voice.microphone"].tap()
        let next = app.buttons["voice.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.buttons["voice.edit"].waitForExistence(timeout: 5), app.debugDescription); app.buttons["voice.edit"].tap()
        XCTAssertTrue(app.textFields["item.name"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["voice.newPlace"].waitForExistence(timeout: 5))
        // A simulator's first keyboard can show a one-time slide-to-type tip over the sheet; close it first.
        let tip = app.buttons.matching(NSPredicate(format: "label == 'Continue' AND identifier != 'voice.continue'")).firstMatch
        if tip.waitForExistence(timeout: 2) { tip.tap(); XCTAssertTrue(tip.waitForNonExistence(timeout: 5)) }
        if app.keyboards.firstMatch.exists { app.keyboards.buttons.matching(NSPredicate(format: "label IN {'return', 'Return', 'done', 'Done'}")).firstMatch.tap() }
        sleep(1)
        try store(app, "2-voice")
        app.terminate()
        // 3: lending. The demo's drill was lent to Sam two evenings ago, so its history line fits the 9:41 status bar.
        app = try launch(.portrait)
        openSection("Lent out", in: app)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cordless drill'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["item.back"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["item.askBack"].waitForExistence(timeout: 5))
        sleep(1)
        try store(app, "3-lending")
        app.terminate()
        // 1, 4, 5: find, trip detail, a room with a box inside.
        app = try launch(.portrait)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("running\n")
        XCTAssertTrue(app.staticTexts["Running shoes"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        sleep(1)
        try store(app, "1-find")
        openSection("Trips", in: app)
        app.staticTexts["1 of 8 packed"].tap()
        XCTAssertTrue(app.navigationBars["Ski trip"].waitForExistence(timeout: 5))
        sleep(1)
        try store(app, "4-trip")
        // 5: no prices, since the English shots stand in for every country.
        openSection("Garage", in: app)
        XCTAssertTrue(app.staticTexts["Back wall"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        try store(app, "5-places")
        // The Unlimited screen, to check its wide layout. Not for the store: the English shots stand in for every country, and it shows prices.
        openSection("Settings", in: app)
        let pro = app.buttons["Hereabouts Unlimited"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5), app.debugDescription); pro.tap()
        XCTAssertTrue(app.staticTexts["Make room for everything."].waitForExistence(timeout: 5), app.debugDescription)
        sleep(2)
        try store(app, "review-pro")
        // On the Duo's inner screen a swipe on the app's own frame lands elsewhere, so drag headings up to the bar instead.
        let bar = app.navigationBars["Unlimited"]
        for label in ["Pay once. No subscription.", "Free and Unlimited"] {
            let heading = app.staticTexts[label]
            if heading.exists && heading.isHittable { heading.press(forDuration: 0.05, thenDragTo: bar, withVelocity: .slow, thenHoldForDuration: 0.3) }
        }
        sleep(1)
        try store(app, "review-pro-more")
    }
}
