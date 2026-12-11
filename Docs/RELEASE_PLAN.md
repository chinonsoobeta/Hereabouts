# Hereabouts 1.0: release plan and checklist

Written 7 November 2026 against commit `ca75b98`. This replaces the 5 November plan. It keeps every open item from that plan and adds the owner's decisions of 7 November:

- Return, warranty and expiry dates leave the app, along with receipt scanning. They may become a separate app later. The "ask for it back" date for lent things stays.
- Settings moves from the gear at the top left into its own tab, at the bottom right.
- The widget's new job is two quick buttons, Find and Say it, plus a medium widget listing what you've lent out.
- Voice memos are attempted for 1.0. If they aren't good enough in time, they move to 1.1.
- Codex rewrites every piece of wording in the app so it reads naturally.

`FEATURE_PLAN.md` stays the record of what each feature is, and item M39 updates it for these decisions. `BETA_AND_RELEASE.md` stays the home of the listing text, the review notes and the beta script. The raw reviews are in `RELEASE_PLAN_SECOND_OPINION.md`.

Nothing in this plan authorises an upload, a purchase, a message to anyone, an invitation or a submission. Each one needs the owner's explicit go-ahead at the time.

**How to read it**

- **O** items are the owner's (checklist A, section 4). **M** items are done on this Mac (checklist B, section 5). Feature codes are the ones in `FEATURE_PLAN.md`.
- Every M item gives the file and line, the change, the check that proves it, and where it came from.
- Source key: **P** = the 4 November plan. **X1** = Codex's review of it. **C2** = Claude's file-by-file pass, 5 November. **X2** = Codex's file-by-file pass, 5 November. **D** = the owner's decisions of 7 November. **merge** = found while writing a plan.
- Priority: **P0** must be in the first TestFlight build. **P1** must be in the submitted build. **Gated** waits for an owner step.
- Effort is in working sessions. These are estimates.

## 1. What 1.0 is

**In 1.0**

- Finding things: places, homes (two free) with moving things and places between them (M62), search, private things, Found it, Put away with the Control Centre button and the Action button, box labels, and shelf-photo names on supported iPhones.
- Lending, with an optional "ask for it back" date and its reminder.
- Trips and packing kits, the Sunday recap and the monthly stocktake.
- Siri: where is it, write it down, put it away, I found it.
- Pro: no limits on things, kits and homes, plus automatic weekly backups (M59). The free plan has 15 things in total, 1 packing kit and 2 homes (M60). Sold monthly, yearly or as Lifetime, with a one-week free trial on yearly only (O4, owner 10 November). Voice memos are unlimited for everyone.
- Settings as the fourth tab, bottom right. The tabs become Find, Places, Trips and Settings.
- The widget's two buttons, Find and Say it, at small size and on the Lock Screen.
- Voice memos. *Ship: the owner checked them on their phone on 8 November and they work well.*
- Five languages (owner, 7 November): English (US), English (UK), French, Spanish and Portuguese (M63).
- The lent-out widget and the shared notebook file (B1), if they pass the cut rule below. *The owner wants both kept (8 November); the shared notebook still waits on O32.*
- iPhone Duo and iPad (owner, 8 November): on a wide screen, places down the side and things beside them (M66), and a native iPad app (M67). Designs: the Duo and iPad design canvases.

**Out of 1.0**

- Return, warranty and expiry dates, receipt scanning, pasting an order email (A9), the Due tab, Add to Calendar, the share sheet (B3) and the "What's due?" Siri phrase. The last commit before they go is tagged so a separate app can start from it (M1).
- B4 iCloud sync, unless it passes its two-device week during the beta. B6 household sharing. Both are 1.1.
- A Mac layout. Mac and Vision Pro stay off in App Store Connect.
- Buying Lifetime while subscribed (O5). Apple's purchase sheet handles it; the app explaining it waits for 1.1.
- Anything else new. During the beta, only fixes go in.

**Voice rule.** Voice memos ship in 1.0 only if all of these hold when Stage 1 ends:

1. M20 is merged, within its three sessions.
2. On the 50 practice sentences in M20, at least 90% come back with the right name and place, corrections included.
3. A place the notebook doesn't know is never filled in on its own, and nothing is saved without a tap.
4. It works with no network on iOS 26.

Otherwise the microphone button and the widget's Say it button are switched off for 1.0, and voice memos become the 1.1 headline.

**Cut rule for the shared notebook and the lent-out widget.** They ship in 1.0 only if, when the first TestFlight build is due, M50 (the safe notebook move) is merged with its tests and the owner's real-notebook move (O32) has passed. Otherwise they move to 1.1. The two widget buttons don't depend on this.

**Release gates.** No public launch with an open data-loss defect, a place filled in without the person seeing it, or missing proof that real reminders arrive. This replaces the wording in `BETA_AND_RELEASE.md` line 47, whose middle gate was about scanned dates (M38 updates it, O2 confirms it).

## 2. Where things stand

**The app**, checked on 4 November 2026 on Xcode 27.2. The code hasn't changed since.

| Check | Result |
| --- | --- |
| Debug build, iPhone 17 simulator | Builds, 12 warning lines |
| Release build, generic iOS device, unsigned | Builds, 10 warning lines. Debug-only code is fenced correctly |
| Release bundle | Both fonts with their licence texts, the privacy manifest, the Control Centre extension, `HereaboutsFreeThings` = 20 |
| Unit tests, iOS 26.5 simulator | 114 run, 0 failures, 6 purchase tests skipped below iOS 27 |
| UI tests | 18, not run since October |
| Reviews | Four whole-app reviews. 32 findings from the last one, all confirmed. Those about receipts, dates and the share sheet are now cut with the feature (section 9) |

**The developer account**, as of 7 November 2026.

| Item | State |
| --- | --- |
| Apple Developer Program | Enrolled 6 November as an individual. Team ID `BRLCAAM57K`, the same as the old free team. Renews 6 November 2027 |
| Free Apps Agreement | Active |
| Paid Apps Agreement | Processing (all forms in, 7 November) |
| Bank account | Active |
| US tax form W-8BEN | Active |
| Canadian GST/HST Form 506 | Active. Registered with the CRA 7 November, annual filing |
| EU trader status | Declared a trader, in review |
| US Certificate of Foreign Status | Active |

Nothing has been uploaded, published, purchased or sent to anyone.

## 3. Order of work

| Stage | Who | Items | Done when | Effort |
| --- | --- | --- | --- | --- |
| 0. Decisions | Owner | O1 to O7 | Each answer is written down in this conversation. O3 and O4 are answered | — |
| 1. Build 1.0 | Mac, Codex (M41 and M64 only) | M1 to M47 and M63, in order, then M64 last | All merged. Unit tests pass on iOS 26.5 and 27.0, all UI tests pass, no warnings. The voice rule is decided | About 14.5 sessions, plus Codex's pass |
| 2. Business, identifiers, site | Owner | O8 to O19 | Paid Apps Agreement active, App Group registered, pages live | CRA and Apple checks take days |
| 3. After those steps | Mac, then owner | M48 to M53, O20 to O33 | Signed device builds on both phones. The cut rule is decided | 1.5 sessions |
| 4. Beta | Owner, then Mac | O34 to O44, M54 to M56, with M66 and M67 built first (owner, 8 November) | A week of real use, on iPhone and iPad. The physical checks and the quality check pass | At least one week, plus about 6 sessions for the Duo and iPad, which may move submission by one to two weeks |
| 5. Submission | Owner | O20 to O30 finished, section 7, O45, O46 | The pre-submit check is all ticked | — |

Stages 1 and 2 run side by side. Inside Stage 1, the cut and the Settings tab go first, because most later items touch the same screens. Each M item is its own commit on `main`, with tests green, except Codex's pass, which uses its own branch (M41). `main` is pushed to the GitHub repository chinonsoobeta/Hereabouts. Nothing is uploaded to App Store Connect without the owner's go-ahead.

Codex's usage is limited, so it does only the wording pass (M41) and the fixes from its review (M42), run once after the feature work is merged, and one of the two adversarial audits at the very end (M64). The wording pass comes first if its usage runs short. Claude builders do every other M item (owner, 7 November).

## 4. Checklist A: owner-blocked

### Decisions

- [x] **O1 Orientation.** Portrait only, decided 7 November (M23).
- [x] **O2 1.0 scope.** Confirm section 1, including the voice rule, the cut rule and the reworded release gate. *13 November (owner): the scope of 1.0 is complete. Added later the same day, at the owner's request: Send feedback in the app (M69).*
- [x] **O3 English variant.** American English (en-US), decided 7 November. Codex's wording pass (M41) settles the spelling.
- [x] **O4 How Pro is sold in 1.0.** Option B, decided 7 November: US$2.99 a month, US$19.99 a year with a two-week trial, and US$49.99 Lifetime, as planned on 12 October. *Changed 10 November (owner): a one-week free trial on yearly and none on monthly.* **Prices by country** (owner, 7 November): the US prices are the base, and every other country gets Apple's automatic equivalent of them, except Canada, which is set by hand to the same numbers in Canadian dollars: CA$2.99, CA$19.99 and CA$49.99. Canadian prices on the App Store are shown before tax, with GST/HST added at checkout, and a price set by hand doesn't follow exchange rates. *Added 8 November (owner): the United Kingdom (£2.99, £19.99, £49.99) and the euro countries of the EU (€2.99, €19.99, €49.99) get the same numbers too. UK and EU prices include VAT. EU countries without the euro keep Apple's automatic equivalents. The Pro screenshot keeps US prices.* M30 and O23 apply, and the review notes make the case for ongoing value (M34). If App Review rejects the subscriptions under guideline 3.1.2(a), the fallback is to detach them and ship Lifetime only (Option A), with the subscriptions returning in 1.1 alongside household sharing.
- [x] **O5 Two product gaps.** Decided 7 November: moving a thing or place to another home is in 1.0 (M62); explaining Lifetime while subscribed waits for 1.1.
- [x] **O6 The phone for the speed check.** The iPhone 16 Pro Max, decided 7 November; results are labelled "slowest phone tested". Original wording: The quality check times search over 5,000 records on the slowest supported phone. Say which phone; if only the iPhone 16 Pro Max is available, the result is labelled "slowest phone tested".
- [x] **O7 The listing's subtitle and wording.** The subtitle "Find things, track returns" has to change. Approve the new subtitle, description and captions after Codex's pass (M36, M41). *Approved 7 November with the rest of the wording (O38): subtitle "Find your things", the description and the captions as in `Docs/BETA_AND_RELEASE.md`.* *12 November (owner: "the app store description should include the lending paragraph"): LEND A THING now ends "Text them a note asking for it back. You pick who gets it in Messages, so Hereabouts never keeps their number." Saved in App Store Connect for version 1.0 in all seven listing languages (French, Spanish and Portuguese in the app's own words for Messages), checked by reading each back: only that paragraph changed. Not submitted.*

### Business and accounts

- [x] **O8 Enrol in the Apple Developer Program.** Done 6 November.
- [x] **O9 Paid Apps Agreement.** Accepted. It turns Active once the bank, both tax forms and Apple's checks are through. See section 2. *Active, checked in App Store Connect on 8 November, along with the bank account, all three tax forms and the Digital Services Act details.*
- [x] **O10 Register with the CRA.** Done 7 November; Form 506 is Active. Use Business Registration Online as a sole proprietor and open a GST/HST account. Enter the 9-digit Business Number and the RT number (usually 0001) on Form 506 in App Store Connect, under Business. Registering means filing GST/HST returns from then on; ask an accountant how often.
- [x] **O11 The leftover US tax row.** Filed 7 November; Active. If "U.S. Certificate of Foreign Status of Beneficial Owner" still shows missing once everything else is in, ask Apple through Contact Us rather than filing a second form.
- [ ] **O12 Small Business Program** (15% commission). Apply once the Paid Apps Agreement is Active, before the first sale. *Applied 8 November; Apple shows it as Pending. Tick when it's approved.* *13 November: still Pending. The Paid Apps Agreement, bank account and tax forms are Active; the Business page shows "Part XX of the Income Tax Act" (Canada) as Missing Info, which only the owner can fill in.* *Filled in by the owner the same day ("No" to personal services, since Hereabouts arranges no work by people) and Active from 13 November. Apple says a missing Part XX answer can block new submissions and payments.*
- [x] **O13 EU contact details.** Decided 7 November: keep the current details for now. They can be changed later under Business, Compliance; Apple checks the new details again, and anything already shown may have been seen or copied.

### Identifiers

- [x] **O14 Bundle ID.** Registered 7 November as `dev.hereabouts.app` ("Hereabouts"), `dev.hereabouts.app.controls` and `dev.hereabouts.app.widget`. The app ID has App Groups, iCloud and In-App Purchase; the widget has App Groups. M61 moves the code to these IDs.
- [x] **O15 App Group.** Registered 7 November as `group.dev.hereabouts.app` and linked to the app and the widget.
- [x] **O15a iCloud Drive container.** Registered 7 November as `iCloud.dev.hereabouts.app` and linked to the app. It can never be deleted.
- [x] **O16 Name.** Check "Hereabouts" is free when you create the app record, and search trademarks where you'll sell. *Owner checked 8 November: clear.*

### Website and mailbox

- [x] **O17 Domain.** Own and host a domain, and tell me the site address and support email (M49). *hereaboutsapp.com bought 8 November at GoDaddy (hereabouts.app was taken). Name servers moved to Cloudflare (Free plan). Site on Cloudflare Pages, project "hereabouts", deployed from `Site/` with `wrangler pages deploy Site --project-name hereabouts --branch main` (no Git link: the GitHub app is tied to another Cloudflare login). hereaboutsapp.com and www attached. Live 8 November: home, /privacy and /support all load on hereaboutsapp.com and www.* *Redeployed 10 November: the home page says the first week is free on yearly.*
- [ ] **O18 Put the two pages live** at `/privacy` and `/support` once M32, M33 and M41 are merged. Open both from a phone off your Wi-Fi. *Both live since 8 November (O17). `/support` redeployed 10 November (owner's go-ahead) so its Family Sharing line covers every plan. Left: open both from a phone off your Wi-Fi.*
- [x] **O19 Support mailbox.** Set it up and test it from a phone. *Cloudflare Email Routing on hereaboutsapp.com, MX/SPF/DKIM added 8 November; support@ forwards to the owner's Gmail (rule active, address verified). Left: send a test from a phone.* *13 November (owner): a test from a phone arrives.*

### App Store Connect

- [x] **O20 App record.** Name, primary language (per O3), bundle ID, SKU. Productivity, with Utilities second. *Created 8 November as "Hereabouts: Find Your Things" (plain "Hereabouts" was already reserved by someone else), English (U.S.), dev.hereabouts.app, SKU hereabouts-ios, Full Access, Apple ID 6832324775. Saved in App Information 8 November: subtitle "Remember where you put it", Productivity with Utilities second, and the name and subtitle for English (U.K.), French, French (Canada), Spanish (Spain), Spanish (Mexico) and Portuguese (Brazil) (see LISTING.md). Age rating saved the same day: every question None or No (owner's OK), calculated 4+ worldwide (Brazil shows ALL, Korea 00+).*
- [ ] **O21 Products.** `dev.hereabouts.pro.lifetime` at US$49.99, non-consumable, Family Sharing on. Then `dev.hereabouts.pro.monthly` at US$2.99 and `dev.hereabouts.pro.yearly` at US$19.99 in the group "Hereabouts Pro", each with a two-week free trial. Family Sharing can't be turned off later. For each product, choose the United States as the base country so Apple fills in the other countries, then change Canada by hand to CA$2.99, CA$19.99 and CA$49.99 (O4). *Done 8 November, and checked after a reload. All three products exist with the US as the base and Apple's equivalents elsewhere. Same-number prices were set by hand in Canada (CAD) and the 21 euro countries of the EU (EUR). The UK couldn't be pinned, because Apple's equivalent already is £2.99, £19.99 and £49.99, so it stays automatic. Family Sharing is on for all three (owner: "move Family Sharing to Pro"). Both plans are on level 1 of the group "Hereabouts Pro" (app name shown: "Hereabouts"), each with a two-week free trial for new subscribers in every country, starting 8 November with no end date. Available in all 175 countries and regions. The 12-month-commitment monthly option was not set up.* *Changed 10 November (owner): yearly's two-week offer was deleted and replaced by one week free for new subscribers in all 175 countries and regions, starting 10 November with no end date; monthly's offer was deleted, so monthly has no trial.*
- [x] **O22 Product metadata.** A display name, description and review screenshot for each product and for the subscription group. *Names and descriptions done 8 November: each product in English (U.S.), French, French (Canada), Spanish (Spain), Spanish (Mexico) and Portuguese (Brazil); the group in English. Review screenshot uploaded 10 November (owner's go-ahead) to Monthly, Yearly and Lifetime: the Pro screen, `Docs/Store/Review/pro.png`, checked after a reload. The subscription group asks for none. Replaced 10 November (owner's go-ahead to update everything the Pro redesign changed) on all three products with the redesigned Pro screen scrolled to the ways to pay, each checked after a reload. Replaced again 12 November (owner's go-ahead) on all three with the retaken Pro screen (lending listed as free); the page's own upload kept failing on Apple's side, so each was finished the way the page does it (reserve, upload, commit, retrying the commit), and each was checked by size afterwards.* *13 November: the Lifetime and Monthly screenshots from 12 November had never finished on Apple's side (no checksum recorded, so "Add for Review" said "You must add a Review Information screenshot"). Both uploaded again, the same `Review/pro.png`; all three now COMPLETE with its checksum.*
- [x] **O23 Billing Grace Period**, 16 days. *On 8 November: 16 days, for all renewals (trial to paid included), in production and the sandbox.*
- [x] **O24 App Privacy.** "Data Not Collected". Voice memos are transcribed on the phone and the recording is not kept, and automatic backups go to the person's own iCloud Drive, which the developer can't see, so this answer doesn't change. Apple's own TestFlight crash reports don't count. *Published 8 November with the owner's OK: Data Not Collected, privacy policy URL https://hereaboutsapp.com/privacy in all seven listing languages.* *13 November: Send feedback (M69) sends a note only when someone taps Send. The name is required and shown on the form, so it meets all four of Apple's optional-disclosure criteria for feedback forms, and the answer stays Data Not Collected (owner's call). The privacy policy describes it.*
- [x] **O25 Age rating.** Expect 4+. *Saved 8 November with the owner's OK: 4+ (see O20).*
- [ ] **O26 URLs.** Privacy Policy and Support URLs. The Terms of Use line goes at the end of the description.
- [x] **O27 Availability.** Turn off Mac and Apple Vision Pro for 1.0. *Done 8 November: both unticked under Pricing and Availability and saved (checked after a reload). iPhone and iPad stay on; iPad comes from the build (M67).*
- [x] **O28 Review notes.** Paste the rewritten notes (M34). No demo account is needed. *Pasted 9 November from `Docs/BETA_AND_RELEASE.md` (1,693 characters, with the iPad and Family Sharing lines), saved and checked after a reload. Paste again if the notes change.*
- [x] **O29 Attach the products to the 1.0 version** before submitting. *13 November (owner's go-ahead): App Store Connect now attaches first products with "Add for Review" on each one, which puts it in a draft submission with the version (Apple's help, "Submit an In-App Purchase"); the version page has no products section any more. Lifetime, the group "Hereabouts Pro", Yearly and Monthly are in one draft submission, each "Ready for Review", not submitted. On submit day, choose the build on the 1.0 page and add the version to the same draft; its Submit button stays off until then. (The API's product `state` still reads MISSING_METADATA; the pages are right.)*
- [x] **O30 TestFlight test information**: a beta description, a feedback email and a review contact. *Saved 8 November: beta description, feedback email, review contact and review notes. Privacy policy URL (hereaboutsapp.com/privacy) and marketing URL (hereaboutsapp.com) added the same day. 11 November (owner): the beta description says "notebook" where it said "library", as the app does.*
- [ ] **O50 Sandbox test accounts** (added 8 November; none exist yet). *Optional (10 November): neither TestFlight nor App Review needs them, since TestFlight purchases are free with the tester's own Apple Account and App Review uses Apple's own accounts. Create one in Users and Access, Sandbox, Test Accounts, only for what a real account can't repeat in O35: the trial a second time, a failed purchase. The owner may add someone else as a sandbox tester later.*
- [x] **O51 Feedback goes live** (added 13 November, M69). 1. Your yes to deploy the Worker (`cd Server/feedback && wrangler deploy`, which also sets up feedback.hereaboutsapp.com) and the updated privacy page. 2. In Terminal, `cd Server/feedback && wrangler secret put FEEDBACK_TO`, then type the Gmail address support@ forwards to. It's already a verified Email Routing address, so the Worker may send to it, and it stays in Cloudflare, out of this public repo. Until it's set, Send says it couldn't send. 3. Send a note from Settings on your phone and check it arrives, and that Reply goes to the email you typed. *14 November: the Worker is deployed on the owner's go-ahead (version d6fa445f), the owner set FEEDBACK_TO, and the privacy page is live (hereaboutsapp.com/privacy, dated 13 November). The first test note got 502: Cloudflare refused to send the email, and the Worker doesn't say why. Next: check FEEDBACK_TO matches the verified destination exactly, or, with the owner's yes, redeploy with the reason logged and read it with `wrangler tail`.* *Later on 14 November the owner redeployed the Worker, and a second test note was accepted (204). Left: the owner checks it arrived and that Reply goes to support@, then sends one from the phone on build 6.* *The owner confirmed it arrived and Reply goes to support@ (14 November). Left: one note from the phone on build 6.* *14 November (owner): build 6 on the phone; Siri's wording for lent things and Send feedback both work. O51 is done.*

### Hands-on checks

- [ ] **O31 Reinstall** on your iPhone and Angela's from the paid team, moving each notebook across with a backup first (M61). Never seed a personal phone with the demo library.
- [x] **O32 Real-notebook move** (only if the shared notebook ships). Install the current build, then the App Group build, open it twice, and check every thing, place and photo is still there. The steps (written with M51):
  1. Before anything else, make a backup in Settings and send it to yourself. Note how many things, places and photos you have (the Find and Places tabs; open three things that have photos).
  2. Build the commit before M51 onto your iPhone, open it, and check the notebook is as you noted. Close it.
  3. Build the App Group commit over the top (don't delete the app). Open it once and check the same counts, and the same three photos. The old notebook is kept on this first launch.
  4. Force-close it and open it a second time. Check the counts and photos again. The old notebook is removed on this launch.
  5. Add a thing with a photo, lend one out, close and open the app once more. All of it should still be there.
  6. If anything is missing at any step, stop, don't delete the app, and send me the backup from step 1. The move falls back to the old notebook when the new one doesn't open or its counts don't match.
  *14 November (owner): the notebook check passes on build 6, so the shared notebook ships (M53).*
- [x] **O33 Shelf photo** on the iPhone 16 Pro Max with Apple Intelligence on. Is it worth keeping? Try it once with Keep private on. *14 November (owner): keep it. It named every thing right in 2 to 3 seconds. One change asked for: names start with a capital ("Laptop", not "laptop"), done test-first in 4f44049 and 86d0868; ships in the next build.*
- [x] **O34 Voice memos in your own words.** Say 20 sentences the way you'd really say them, in a quiet room and a noisy one, with and without Wi-Fi. Note each one it got wrong. This feeds the voice rule. *13 November (owner): voice memos pass.*
- [x] **O35 Sandbox purchases.** Buy each product; start the yearly trial and cancel; restore on a second device; a failed purchase; Ask to Buy; a refund; Family Sharing. After the refund, check everything is still visible, editable and exportable. *13 November (owner): the test purchases pass.*
- [x] **O36 First run on a clean phone.** Introduction, first thing, first place, a voice memo, lending with an ask-back date, a kit, the Sunday recap preview, erase. *13 November (owner): works on a clean phone.*
- [ ] **O37 Screenshots.** Approve the set from M46 (`Docs/Store/iPhone-6.9`). Points to decide:
  - The Pro shot shows the US prices ($2.99, $19.99, $49.99). Canada sees the same numbers, but other countries pay a different amount. Keep it, or ask for a shot without the plans.
  - The voice shot shows the filled-in Put away screen, not the heard sentence. The test also takes the Say where screen with the sentence, if you'd rather show that or both.
  - On the lending shot, the history line says 6:56 PM while the status bar says 9:41.
  - Voice memos ship, so the voice shot is now `2-voice.png`.
  - The 13-inch iPad set from M67 (`Docs/Store/iPad-13`, 2064 × 2752) and the Duo set (`Docs/Store/Duo`, 2853 × 2007, the inner screen). The Pro shots now show "Share Pro with your family" and "2 weeks free".
  - *Uploaded 9 November to English (U.S.), in order 1 to 5: the 6.9-inch set to "iPhone with Dynamic Island (large display)", the iPad set to "iPad 13-inch display" and the Duo set to "iPhone Duo". App Store Connect now lists the 6.1/6.3-inch iPhone (1206 × 2622) as the required size, and it fills that slot from the 6.9-inch set ("Using Existing Assets"). Not submitted. Points above are still yours; a change means a retake and a re-upload.*
  - *Decided 10 November (owner): shot 5 becomes a room with a box inside (`5-places.png`), since the English (U.S.) shots stand in for every country and the Pro screen showed US prices; the lending shot's history line is fixed to fit 9:41 (the demo's drill is now lent two evenings ago); the voice shot stays. All three sets retaken the same day; the Pro screen is kept as `Docs/Store/Review/pro.png` for O22. Uploaded 10 November (owner's go-ahead) in place of the 9 November sets, in order 1 to 5, to the same three slots, each checked after processing. Not submitted.*
  - *Retaken 12 November (owner's go-ahead), all three sets, for the Lent out tab (a row in the iPad and Duo sidebar), "Text Sam" on the lending shot, the place row that reads like a field, and the free Lending row on Pro. Uploaded the same day in place of the 10 November sets, in order 1 to 5, to the same three slots; each slot's files checked by name, size and order. App Store Connect was failing many requests that afternoon (server errors on the app record and on committing uploads), so the iPad and Duo sets went up by adding the new five, checking they were committed, then removing the old five, so no slot was ever empty. Not submitted.* *13 November: 13 of the 15 had never finished on Apple's side (no checksum recorded). Each was uploaded again from the same commit, the stuck copy removed and the order set 1 to 5; all 15 are COMPLETE, checked by name, size and order.*
- [x] **O38 Codex's wording.** Read the before-and-after list from M41 and M42, and mark anything that doesn't sound like you. *Approved 7 November: "I'm happy with the wording."*
- [x] **O39 Physical-device checks**, one tick each: *13 November (owner): the physical-device checks pass.*
  - [ ] iOS 26 on the smallest supported phone you can borrow, and phones with and without Apple Intelligence.
  - [ ] Airplane mode with no iCloud account: create, edit, move, search, a voice memo and relaunch, with nothing lost.
  - [ ] Name-only capture and search timed with 5,000 records, on the iPhone 16 Pro Max (O6).
  - [ ] Every tab, Settings and Pro in light and dark, at the largest text size, and with VoiceOver.
  - [ ] Tips appear once and in order.
  - [ ] Notifications: deny, revoke, an ask-back reminder, force-quit, idle for days, change time zone. The Settings tab's warning shows when notifications are off.
  - [ ] Purchases, done as O35.
  - [ ] Voice: microphone denied, then allowed; a long sentence; a place the notebook doesn't know is left blank; live speech from the microphone (the simulator only tried typed and stand-in text); the first memo downloads the speech model, and after that one works in airplane mode (part 4 of the voice rule).
  - [ ] Siri: "Where is <thing> in Hereabouts", "Write something down in Hereabouts", locked and unlocked. The 16th free thing is refused politely. A private thing's place is never spoken. A missing thing is reported as missing.
  - [ ] Siri finds things, not Find My (M68): open Hereabouts once and wait 10 seconds. Ask "Where's my passport in Hereabouts?" with a real thing's name, then "Find my …" and "Where is my …". Add a thing, wait a few seconds and ask for it. Make a thing private, wait, and check Siri no longer offers it by name. Once in Spanish, French or Portuguese. The Shortcuts app's "Where is it?" picker lists many things, newest first.
  - [ ] Sunday recap, first-Saturday stocktake and trip-eve reminder arrive, open the right sheet, and stop when turned off.
  - [ ] Automatic backups: one arrives in iCloud Drive, a restore from it brings everything back, and turning Pro off keeps the saved ones. A backup made on the other phone shows under "Saved automatically" and restores, and the sixth backup removes the oldest from iCloud Drive.
  - [ ] Widgets: both buttons at small size and on the Lock Screen; the lent-out widget if it ships.
  - [ ] On an iPad, if you have one or can borrow one: the sidebar sideways and upright; Split View, Slide Over and Stage Manager at a third of the width (the iPhone layout); ⌘N, ⌘F and ⌘1 to ⌘5 and the ⌘-hold list; pointer hover; dragging a thing onto a place; the camera prompt (it says "this device"); camera and shelf photos; voice memos; a purchase. Otherwise the simulator runs in M67 stand in.
  - [ ] On an iPhone Duo, if you can try one: fold and unfold mid-task, and check the places and things stay put.
  - [ ] Fold or resize with things open (M65 audit, 9 November). On the Duo, or an iPad window dragged between a third and full width, check that each stays open:
    - a half-typed place name in Edit or Add a place;
    - a half-typed trip in Plan a trip;
    - a half-typed kit in New kit;
    - a thing opened from a Find result;
    - a trip opened from the Trips list;
    - a box opened from its label.
  - [ ] Siri, plural and feminine (M65 audit): "Where are my keys in Hereabouts?"; in French "Où est ma valise dans Hereabouts?"; in Portuguese "Onde está minha mala no Hereabouts?".
- [ ] **O40 Quality-check examples.** 200 capture sentences, written as people would say them, and 100 search pairs, from people who didn't write the code. I freeze the commit and score them (M47).
- [ ] **O41 Ask Angela** whether she'll be the second tester. *10 November: Angela isn't available for now; the owner may add someone else later.*
- [x] **O47 Voice memos in other languages.** Decided 7 November: English only in 1.0. The microphone and Say it buttons show only when the app's language is English; French, Spanish and Portuguese voice memos come in 1.1, each with its own practice sentences and the voice rule.
- [ ] **O48 A fluent reader for each language.** Have someone who speaks French, Spanish, Portuguese and British English read the app in that language (the screenshots from M63 are enough to start), and mark anything that sounds machine-made. Defaults chosen for you, change any: international French (serves France and Canada), one neutral Spanish (Spain and Latin America), Brazilian Portuguese (Portugal falls back to it).
- [x] **O49 Listing languages in App Store Connect.** Approved 7 November; I add them in App Store Connect once O20 and M63 are done. Add English (U.K.), French, French (Canada), Spanish (Spain), Spanish (Mexico) and Portuguese (Brazil) to the listing, and paste the text from `Docs/Localization/LISTING.md` (M63). Screenshots can stay English at first; App Store Connect uses them for every language that has none. *Done 8 November on the 1.0 version page, all seven languages: promotional text, description, keywords, support URL (hereaboutsapp.com/support) and marketing URL (hereaboutsapp.com), checked after a reload. The descriptions leave out the voice paragraph until the voice rule passes; if voice memos ship, add it back in every language before submission. Still empty on that page: screenshots, copyright, the build, and App Review contact and notes.* *10 November (owner's go-ahead): the promotional text and the description's Pro paragraph changed in all seven languages for the one-week trial on yearly and none on monthly, and the review notes now say what the redesigned Pro screen shows; each saved, English (U.S.) and Portuguese (Brazil) checked after a reload. Not submitted.*

### Go-aheads (each one separately, at the time)

- [x] **O42** Upload the first build to TestFlight. *Go-ahead 10 November. Build 1.0 (1) failed Apple's processing (90129, "bundle name or display name that is already taken"): its bundle name was still Localiser. Build 1.0 (2) names the bundle Hereabouts in every language, uploaded 10 November, processed: "Ready to Submit" in TestFlight. Not given to any tester yet (O43).*
- [ ] **O43** Invite each tester. External testers need O30 and Apple's beta review. *10 November (owner's OK): internal group "Internal" in TestFlight with the owner (Account Holder) as its one tester, invited, and build 1.0 (2) in it. Automatic distribution is on (it can't be changed later), so each build uploaded on the owner's go-ahead (O44) reaches the group once processed. No one else invited.* *11 November (owner): two more internal testers, the owner's brother and a friend. Internal testing needs an App Store Connect user, so each was invited with the Developer role alone (the smallest that allows it: no pricing, no listing edits, no submitting) and Create Apps off. Both accepted the same day and are in the group "Internal" (TestFlight shows "Invited" until the app is installed; the friend has installed it). A tester installs the free TestFlight app, signs in with the invited Apple Account and taps Install; the app is under the owner's team, not their own, and the phone needs iOS 26 or later. With one app on the account their access reads "All Apps"; narrow it to Hereabouts if a second app is ever added.*
- [ ] **O44** Upload each later build. *Build 1.0 (3), with the redesigned Pro screen, uploaded 10 November on the owner's go-ahead, for the internal group only. Processed the same evening: "Ready to Submit" and in the group "Internal".* *Build 1.0 (4) uploaded 11 November on the owner's go-ahead ("Build 4: yes"), for the internal group only. It carries the fix for the error line in Settings and the plain wording for every other failure (M65). Processed by 12:15: "Ready to Submit" and in the group "Internal", where the owner and both testers get it through TestFlight.* *Build 1.0 (5) uploaded 12 November on the owner's go-ahead (yes to building Text them, retaking the shots and uploading build 5), for the internal group only (commit e5d376a). It carries the Lent out tab, the place row that reads like a field, the free Lending row on Pro and Text them (M65). The archive passed `scripts/check-release.sh`; App Store Connect received it at 14:29 and was processing it, with no errors, by the time this was written. The Internal group's automatic distribution gives it to the owner and both testers once processed.*
- [ ] **O45** Submit 1.0 for review.
- [ ] **O46** Release it, on manual release. *The version was set to manual release in App Store Connect on 9 November.*

## 5. Checklist B: everything else

### Stage 1, part A: the cut, the Settings tab and the free limits (P0, 3.25 sessions)

- [x] **M1 Keep a starting point for the receipts app.** Tag the current `main` as `receipts-spinoff-base` (local only). Add `Docs/RECEIPTS_SPINOFF.md` listing what a separate app would start from: `Scanning/`, `Dates/DateRules.swift`, `Dates/ReminderService.swift`, `Dates/CalendarExport.swift`, `Dates/DueView.swift`, their tests, and the release-plan findings about them (section 9). · D
- [x] **M2 Remove receipt scanning.** Delete `Scanning/ScanReader.swift`, `ScanView.swift`, `OrderEmail.swift` and `ShareImport.swift`, and every button that opens them. `Recovery/LibraryBackup.swift:162` uses `ScanReader.maximumBytes` for the 20 MB photo check; move that constant into `LibraryBackup` before deleting `ScanReader`. Remove `CreationKind.scan` (`Purchases/ProAccess.swift:6`) and the scan count from `LocaliserStore`. Keep the `ScanRecord` entity in the data model, unused, so no migration is needed. **Check:** the app builds with no reference to the deleted files; `OrderEmailTests` and `ShareImportTests` are deleted; scan cases leave `LocaliserTests`. · D
- [x] **M3 Remove return, warranty and expiry dates.** Remove the Due tab (`LocaliserApp.swift:71`) and `Dates/DueView.swift`, `Dates/CalendarExport.swift`, the "What's due?" intent and its phrases (`System/Intents.swift:145` and `:204`), the `hereabouts://due` link, and the Returning it and Keeping it notification buttons (`Dates/ReminderService.swift:32` to `:34`). Shrink `DeadlineKind` (`Dates/DateRules.swift:43`) to `askBack`. The thing page shows the ask-back date as "Ask for it back · <when>", which also fixes the old "Expires" label. The 50-reminder queue stays for ask-back dates. **Check:** `LendingTests` cover setting, reminding and clearing an ask-back date; no test refers to the removed kinds. · D, X2
- [x] **M4 Follow the cut through.** Every place that mentioned dates or scans:
  - The introduction's reminders page: list the ask-back reminder, the trip-eve reminder, the Sunday recap and the stocktake.
  - The Sunday recap (`Rituals/Rituals.swift:107`): drop dates due this week, keep ask-backs.
  - Tips: remove the Scan and Add to Calendar tips.
  - The demo library: no receipts or return dates.
  - The paywall and the Pro list: no limits on things, kits and homes, automatic backups (M59), and household sharing marked as coming later.
  - `project.yml:64` to `:66`: delete the calendar usage string; take receipts out of the camera and photo strings.
  - Backups: restoring an older backup skips return, warranty and expiry dates and scans, and keeps ask-back dates. On first launch after the update, delete those dates and scans from an existing notebook.
  - **Check:** a restore test with a format-3 backup that holds all four kinds keeps only the ask-back date; a search of the code finds no "receipt", "warranty", "expiry" or "Due" left in visible wording. · D
- [x] **M5 Settings becomes a tab, bottom right.** Add `AppTab.settings` (`LocaliserApp.swift:58`) as the last tab, labelled Settings with the gear symbol, showing `LibrarySettingsView` in its own navigation stack. Remove the gear buttons (`Find/FindView.swift:83` and `:106`, and the `SettingsButton` modifier at `Recovery/LibrarySettingsView.swift:235`). The three `dismiss()` calls in Settings go, since it's no longer a sheet; "Show the introduction again" switches to the Find tab. The notification warning badge moves from the Due tab to the Settings tab. **Check:** UI tests reach Settings and Pro through the tab; the review notes' route becomes "Settings tab, Hereabouts Pro". · D

- [x] **M60 New free limits: 15 things and 1 kit** (owner, 7 November). Numbered last but done with this part. Things count in total across all homes, as now. Set `HEREABOUTS_FREE_THINGS` to 15 at `project.yml:14` and the fallback at `Purchases/ProAccess.swift:14` (and its comment at line 10). Set the kit limit to 1 at `ProAccess.swift:8`. Homes stay at 2. Over-limit notebooks keep everything; only adding is blocked, and archiving frees a space. Free-team phone builds keep 200. **Check:** `LocaliserTests.swift:24` expects 15; a kit test refuses the second kit; `ShelfPhotoTests` still pass with their own limit. · D

- [x] **M61 Move to the Hereabouts identifiers** (owner, 7 November). Numbered last but done with this part. Change every `dev.localiser` identifier to `dev.hereabouts`: the bundle IDs in `project.yml` (and regenerate the project), `ProPlan.prefix` at `Purchases/ProAccess.swift:22` so products become `dev.hereabouts.pro.monthly`, `.yearly` and `.lifetime`, the three products in `LocaliserTests/Localiser.storekit`, `SubscriptionTests`, the Spotlight domain at `System/Spotlight.swift:7`, and the control kind at `HereaboutsControls/HereaboutsControls.swift:13`. Folder and target names stay as they are. A new bundle ID installs as a different app, so the old Hereabouts on your phone and Angela's keeps its notebook: before O31, make "Back up everything" in the old app, restore it in the new one, check it, then delete the old app. **Check:** a search finds no `dev.localiser` outside the docs' history; unit and UI tests pass; a signed device build installs. · D

### Stage 1, part B: wrong answers and privacy leaks (P0, 1 session)

- [x] **M6 A missing thing is reported as missing.** `System/Intents.swift:97` and `System/AppLinks.swift:75` give the recorded place for a thing marked Not there. After the private and archived checks, say "<name> is marked missing. It was last in <path>." **Check:** `IntentsTests` and `AppLinkTests`. · X2
- [x] **M7 The Shortcuts picker doesn't find private things by place or notes.** `System/Intents.swift:50` searches the full index. Keep a private thing only when the query matches its name or another name. **Check:** in `PrivateThingsTests`, a private passport in a drawer isn't found by "drawer", and is found by "passport" with the path "Private". · X2
- [x] **M8 "Several things in this photo?" keeps Keep private.** Add `isPrivate` to `addItems` (`Find/ShelfPhoto.swift:83`) and `ShelfNamesView` (line 89), passed from `Find/FindView.swift:411`. **Check:** `ShelfPhotoTests`. · X2
- [x] **M9 Found it keeps a thing in the right home.** `Find/Finding.swift:15` sets the place but not the home. Set the home as `recordMove` does (`Data/LocaliserStore.swift:193`), and limit `foundSuggestions` (line 27) to the thing's home. **Check:** `FindingTests` with two homes. · X2
- [x] **M10 Trips shows the chosen home.** `Packing/PackingView.swift:9`, `:10` and `:15` read `store.trips`. Use `store.tripsHere` and add `HomeSwitcher()` as Find does (`Find/FindView.swift:125`). **Check:** extend `testAddingAndSwitchingHomes`. · X2
- [x] **M11 Trip-eve reminders go to the nearest trips.** `Dates/ReminderService.swift:119` takes five trips sorted latest first. Sort earliest first in `Rituals.tripsNeedingEveReminder` (`Rituals/Rituals.swift:131`). **Check:** `RitualsTests` with six trips. · X2

### Stage 1, part C: smaller defects (P1, 1.25 sessions)

- [x] **M12 The stocktake leaves lent things out.** Add `!$0.isLent` to `stale` (`Rituals/Rituals.swift:54`). **Check:** `RitualsTests`. · X2
- [x] **M13 No recap banner on the first day.** `Rituals/RitualViews.swift:243` treats an empty read-week key as unread. Seed it with the current week on first appearance. **Check:** a `RitualsTests` case before and after the first Sunday 18:00. · X2
- [x] **M14 Tidying duplicate places keeps packing return places.** `Places/DuplicatePlaces.swift:25` deletes a spare without moving its `tripHomes`. Point them at the keeper first. **Check:** `DuplicatePlacesTests`. · X2
- [x] **M15 Restore saves once.** `Recovery/LibraryBackup.swift:104` saves, then `ensureHomes` (`Data/Homes.swift:71`) saves again. Move the delete loop inside `do` and make one save. **Check:** a format-2 restore over an existing notebook leaves one home and no unsaved changes. · X2
- [x] **M16 The failure screen's copy includes photos.** `LocaliserApp.swift:130` leaves out the `.Localiser_SUPPORT` folder. Add it, or rename the button to say photos stay on the phone. · X2
- [x] **M17 Replaying the introduction at the limit says why.** `Onboarding/OnboardingView.swift:168` ignores Pro. Use `pro.allows(.item, count:)` and show the editor's message (`Find/FindView.swift:434`). **Check:** a unit test for Pro and free. · X2
- [x] **M18 Siri's place choices name the home.** `System/Intents.swift:60` to `:79`: with several homes, title a place "<home> · <path>". **Check:** `IntentsTests`. · X2
- [x] **M19 The paywall UI test on iOS 27.** `LocaliserUITests/LocaliserUITests.swift:28` accepts "Pro isn't available" on any iOS. Accept it only below iOS 27. · X2

### Stage 1, part D: new features (P0, 6.5 sessions)

- [x] **M20 Voice memos, time-boxed to three sessions.** Hold the microphone button on Find, or tap Say it on the widget, and say something like "the spare key's in the blue tin on the hall shelf".
  - **Hearing:** transcribe on the phone with the Speech framework's on-device transcriber (iOS 26), English only. Download the speech model on first use and say so if there's no network then. Keep no recording.
  - **Understanding:** first, rules that split the sentence at words like in, on, under, behind and inside, and match the place half against existing places, other names and path parts. On iPhones with Apple Intelligence, use the on-device Foundation Models framework to pull out the thing and the place when the rules can't.
  - **Saving:** open the existing Put away screen with the name and place filled in. A place the notebook doesn't know stays blank, with a "New place: <words>" suggestion to tap. Nothing saves without a tap. The free limit applies.
  - **Permissions:** add the microphone usage string, and the speech recognition string if the framework asks for it.
  - **Check:** a parser test over 50 practice sentences written now (not the owner's holdout), at least 90% right on name and place; tests that an unknown place is never filled in; a UI test with a stand-in transcript. The voice rule in section 1 decides whether it ships. · D
- [x] **M21 Widget buttons.** A widget extension, `dev.hereabouts.app.widget`: a small widget and a Lock Screen widget with Find (opens search) and Say it (opens the voice memo). They read nothing from the notebook. Give the extension a privacy manifest. If voice memos miss 1.0, the widget shows Find alone. **Check:** both open the right screen on the simulator. · D *Done 7 November: the links open Find and the voice memo (unit tests); tapping the widget itself is checked on the phone in O39.*
- [x] **M22 Help people find Siri.** Add Siri tips to the Find tab for "Where is…" and "Write something down", and a line on the introduction's last page. · D *Done 7 November. The tips are hidden in UI tests (the system view fails the accessibility audit), so their text is checked by eye on the phone (O39, tips).*

- [x] **M59 Automatic backups (Pro).** Numbered last so the other numbers stay put; it belongs in this part. Once a week, and when the app opens if a week has passed, write the same backup "Back up everything" makes (format 3, with the photos the person chose) to the app's iCloud Drive folder, or to the phone if iCloud Drive is off. Keep the last five and delete older ones. Settings shows "Automatic backups: on, last one <when>" with a switch, and Restore lists the saved backups by date. Free keeps the manual button. A lapsed subscription stops new backups but never deletes the saved ones. Add the iCloud Drive container (`iCloud.dev.hereabouts.app`, documents only, no CloudKit) to the entitlements. **Check:** unit tests for the weekly schedule, keeping five, the lapsed-Pro case and restoring from the list; one real backup and restore on a phone (O39). · D *Done 7 November. The backup is encoded and written off the main thread, iCloud Drive files go through a file coordinator, and backups not yet on the phone are listed and downloaded before a restore. Real iCloud behaviour is checked on the phone (O39).*

- [x] **M62 Move to another home** (O5, owner 7 November). Numbered last but done with this part. On a thing's page, "Move to another home" picks a home, then a place in it (or the new home's top level). On a place's page, the same moves the place with everything inside it, its sub-places and their things. Packing kits and trips that point at a moved place keep pointing at it. The Siri place choices and Found it follow the new home (see M9 and M18). Private things stay private. **Check:** `HomesTests` for moving a thing, a place with nested places and things, a place used as a trip's return place, and a move into a home at the free limit (allowed: a move isn't a new thing); a UI test of the thing move. · D

### Stage 1, part E: release hygiene (P0, 1 session)

- [x] **M23 Portrait only** (O1). Set iPhone orientations to portrait at `project.yml:63`; leave iPad as it is for compatibility mode. **Check:** rotating the simulator leaves every screen upright. · P, X1
- [x] **M24 No build warnings.** `Places/BoxLabels.swift:183`, `Support/Support.swift:26`, `Data/NotebookFile.swift:95`. **Check:** zero warnings in Debug and Release. · P
- [x] **M25 Privacy manifest for the Control Centre extension.** Add `HereaboutsControls/PrivacyInfo.xcprivacy`. · P
- [x] **M26 Acknowledgements in Settings**, naming both typefaces with their licences. · P, C2
- [x] **M27 No badge permission.** `Dates/ReminderService.swift:38`: ask for alerts and sounds only. · C2
- [x] **M28 A stale comment** at `Onboarding/OnboardingView.swift:3`. · C2
- [x] **M29 Release check script.** `scripts/check-release.sh` fails unless the free limit is 15 and the kit limit 1, the App Group is as intended, every target has a privacy manifest and both licence texts are present. · P
- [x] **M30 Trial shown per product** `Purchases/ProAccess.swift:83` and `:119` read one trial flag for both plans. · P, X1
- [x] **M31 Signing.** Set `DEVELOPMENT_TEAM` to `BRLCAAM57K` at `project.yml:10`, regenerate, and check a signed device build and an archive succeed. · P

### Stage 1, part F: the facts in the docs (P0, 1 session)

These set what's true. Codex's pass then makes it read well.

- [x] **M32 Support page.** The free plan becomes "15 things, 1 packing kit and 2 homes". Remove receipt answers. Say "Back up everything" carries only the photos you tick. Say a restore replaces the whole notebook. Add how to cancel a subscription. · P, X2, D
- [x] **M33 Privacy page.** Remove receipts and calendar. Add homes, lending and the contact picker, private things, shelf-photo names, box labels, voice memos (transcribed on the phone, recording not kept), automatic backups to your own iCloud Drive, the widget, the trial reminder, what StoreKit tells the app, deleting your data, and support emails. · P, X1, C2, D
- [x] **M34 Review notes.** No account; the free plan; Pro per O4 and what it keeps giving (no limits, weekly automatic backups, household sharing coming in 1.1); the route to the paywall through the Settings tab; sandbox testing; shelf photos and voice understanding on supported devices; the native iPad app (M67); the final URLs. · P, X1, D
- [x] **M35 Reviewer walkthrough.** Ten steps from a fresh install to the paywall and back. · P, X1
- [x] **M36 Description and subtitle.** A draft without receipts or returns, with Homes, lending, private things and voice memos (if they ship), and the Terms of Use line. For the owner to approve in O7. · P, X1, D
- [x] **M37 Screenshot list.** Drop the Due shot. Add voice memos (if they ship), lending and Pro. · merge, D
- [x] **M38 Beta doc.** In `BETA_AND_RELEASE.md`: the release gate at line 47 and the safety rule at line 26 (keep "never fill in an unknown place", drop the date half); the 201st free thing at line 43 becomes the 16th; the checks at lines 34 to 45 match O39; "Owner inputs" (line 131) points here. · X2, D
- [x] **M39 Feature plan.** In `FEATURE_PLAN.md`: A9 and B3 cut, B2 redefined, voice memos added, the receipts app noted for later. · D
- [x] **M40 One owner list.** Replace `HUMAN_BLOCKED.md` with a pointer to checklist A. Mark `CODEX_HANDOFF.md` and `AUDIT_AND_LAUNCH_PLAN.md` as history. · P, merge

### Stage 1, part G: wording that sounds human (Codex)

- [x] **M41 Codex rewrites every piece of wording**, after parts A to F are merged and, ideally, after O3. The brief below is complete, because Codex can't see this conversation. Codex works on a local branch `copy-rewrite`, one commit per area, and pushes nothing. · D *Done 7 November: about 280 changes in `Docs/COPY_CHANGES.md`. Codex stopped once at its usage limit and resumed in the same session; its sandbox couldn't write to git, so I made the per-area commits.*
- [x] **M42 Review and merge.** I read every change against the brief, run all tests, and fix layouts that no longer fit. The owner signs off in O38. Then merge into `main`. · D *Done 7 November (merge fbcb38c). Ten review notes applied, including "Call off trip" (next to the system Cancel button), the privacy line for Pro's default-on backups, and Siri shortcut phrases without a parameter listed first so Siri tips don't show a placeholder. One layout fix: the monthly check's title is now "November check" (the longer one clipped). Unit tests 152 on iOS 26.5 (6 skipped) and on iOS 27; no new UI failures on either.*

**Brief for Codex**

> Rewrite all user-facing wording in the Hereabouts iPhone app, its website and its store listing so it reads as if a thoughtful person wrote it: plain, warm, short, and specific. Hereabouts is a private notebook for where things are in your home. Change the words, not the behaviour.
>
> **In scope:** every string a person can see or hear in `Localiser/` and `HereaboutsControls/` and the widget: screen text, buttons, labels, alerts, errors, empty states, tips, the introduction, notifications, Siri dialogs and App Shortcut phrases, widget text, VoiceOver labels and hints, and the usage strings in `project.yml`. Also `Site/privacy.html`, `Site/support.html`, and the description, subtitle, captions and review notes in `Docs/BETA_AND_RELEASE.md`.
>
> **Out of scope:** code identifiers, comments, logic, layout and file names.
>
> **Rules:**
> 1. Write to one person, as "you". Use contractions. One idea per sentence. Prefer everyday words; no jargon, no marketing tone, no exclamation marks.
> 2. Keep the app's words consistent: thing, place, home, kit, trip, notebook, lend, ask for it back, put away, Pro. Don't introduce synonyms.
> 3. Keep every fact, except prices outside the app: the listing description, review notes and website don't state prices, because they differ by country (the App Store shows each country's price). The paywall must still show the price, the period, the trial terms if any, that it renews automatically, Restore purchases, and the Privacy Policy and Terms of Use links. Privacy promises must stay exactly as strong.
> 4. Spelling: American English throughout (color, favorite, organize, canceled). The current text mixes British and American spellings; make it all American.
> 5. Siri phrases must keep `\(.applicationName)` and stay short enough to say aloud. Don't remove a phrase people may already use.
> 6. Stay about the same length or shorter, so nothing clips at the largest text size.
> 7. When a UI test or unit test matches a string, update the test in the same commit.
>
> **Deliverable:** commits per area (Find, Places, Trips, Settings and Pro, introduction and tips, notifications and Siri, widget and Control Centre, usage strings, website, listing). Add `Docs/COPY_CHANGES.md`, a table of every change with file, line, before and after. All unit and UI tests pass.

### Stage 1, part G2: languages (P1, 2.5 sessions)

- [x] **M63 Five languages** (owner, 7 November), after M42, so the translations start from the final English. A Claude builder does it. English (US) stays the source language; the app adds English (UK), French, Spanish and Portuguese. · P, X1
  - **Groundwork.** The app has no localization yet: no string catalogs and no `String(localized:)`. Set `developmentLanguage: en` and the known regions in `project.yml`, turn on `LOCALIZATION_PREFERS_STRING_CATALOGS` and `SWIFT_EMIT_LOC_STRINGS`, and add string catalogs for the app, `HereaboutsControls` and `HereaboutsWidget`: `Localizable.xcstrings`, `InfoPlist.xcstrings` (usage strings; the display name stays Hereabouts) and `AppShortcuts.xcstrings` (Siri phrases, each keeping the app name).
  - **Make every string localizable.** Text built as a plain `String` (alerts, errors, notification titles and bodies, App Intents dialogs, widget and control text including the lent-out rows' "Since" and "Ask back" in `LentOutRows.swift`, VoiceOver labels, tips) moves to `String(localized:)` or `LocalizedStringResource`. Counts use plural variations ("1 thing", "2 things"). Dates, numbers and prices go through formatters and StoreKit's `displayPrice`, never hand-built.
  - **Translate.** Use `xcodebuild -exportLocalizations` and `-importLocalizations`, or edit the catalogs directly. Write the way the English does: second person, short, warm, no marketing tone. French uses "vous", Spanish "tú", Portuguese "você". `Docs/Localization/GLOSSARY.md` fixes one word per language for thing, place, home, kit, trip, notebook, lend, ask for it back, put away and Found it; "Pro" and "Hereabouts" stay as they are. English (UK) changes only spelling and the odd word (colour, favourite, organise, cancelled). The paywall keeps every fact in every language: price, period, trial, automatic renewal, Restore purchases and both links.
  - **Search** ignores accents, so "cafe" finds "Café".
  - **Voice** is English only in 1.0 (O47): the microphone and Say it buttons hide in the other languages, and their strings are still translated for 1.1.
  - **Prices.** Never written into the app, the listing, the review notes or the website: the paywall shows StoreKit's price for the person's country, and the App Store shows its own (O4).
  - **Listing.** `Docs/Localization/LISTING.md`: the subtitle (30 characters at most), promotional text, description, keywords (100 characters at most) and the review notes' first line, for each App Store language in O49. Nothing is uploaded. The website pages stay English for 1.0.
  - **Check:** a unit test that every catalog entry is translated in every language, that format specifiers match the English, and that every Siri phrase keeps the app name; the UI tests pin English so they stay stable; a screenshot tour of every tab, Settings, Pro and the introduction in each language, at the default and the largest text size, saved to `Docs/Verification/Languages` for O48, with nothing clipped or overlapping.
  - **Done 7 November** (merge 33f4d4c, touch-up d5376da). 751 entries across five catalogs, all translated in en-GB, fr, es and pt-BR. Audit round 1 fixed: "Call off" no longer uses the word on the system Cancel button (fr Renoncer, es Anular, pt-BR Desistir); no gendered words about the person; room icons know French, Spanish and Portuguese room names and the British "Hall cupboard"; listing keywords fit 100 characters and 100 bytes. Unit tests 158/158 on iOS 26.5 and 27. Stays English on purpose: the demo notebook, voice capture, the "Name in Place" typed shortcut, "ERASE", CSV headers and the support email subject. For O48, the least certain words are the Canadian French and Mexican Spanish listing variants and pt-BR "Abandonada" for a called-off trip.

### Stage 1, part H: verification (P0, 1 session)

- [x] **M43 Unit tests** on iOS 26.5 and iOS 27.0, recorded in `BUILD_STATUS.md`. · P, X1
  - **Done 7 November** on main `01a616e`: 158 run on each OS, 0 failures (6 StoreKit skips on 26.5). Recorded in `BUILD_STATUS.md`.
- [x] **M44 All UI tests**, fixed until green. An accessibility-audit exemption only after checking the element by eye. · P
  - **Done 7 November** (merge `01a616e`): every UI test green on iOS 26.5 and 27 (the language tour and store screenshots run on demand), twice each by the builder and once each by me after the merge. Three contrast exemptions, each measured by eye in both modes; the dark-mode Later on the monthly check measured 4.2:1 and was fixed instead (`135204d`). Fixes: Several things sits under the photo, packing rows redraw after a tick, Pro plan names wrap beside the trial stamp.
  - *First pass, 7 November:* 17 tests, 0 failures in two runs in a row (the stocktake demo data and a timing wait in the several-things test). Still open for the second pass, after M41: tapping "Several things in this photo?" just as the photo picker closes can close the whole New thing sheet (`Find/FindView.swift:299`, the tap lands while focus moves to Name); and the lending test's contrast audit has failed now and then.
- [x] **M45 Fresh-install Release walkthrough** on an iOS 27 simulator with the local StoreKit file: skip the introduction, open the Settings tab, open Pro, add 15 things and check the 16th opens the paywall. Screenshots to `Docs/Verification`. · X1 *Done 7 November (`60e7bf7`, run on demand as `testFreshInstallReleaseWalkthrough`). The introduction, 15 things and the 16th opening the paywall pass in Release. Pro opens without plans: in a simulator a fresh install never gets them from the local StoreKit file, in Debug or Release (checked in three steps, `Docs/Verification/M45/README.md`). The plans are proven on a phone by O35 and the reviewer walkthrough rehearsal. A Release UI build needs `ENABLE_TESTABILITY=YES`.*
- [x] **M46 Store screenshots.** Retake the set from M37 with the demo library on the iPhone 17 Pro Max simulator, including Pro. · P, X1 *Done 7 November (`23cdb8b`): five shots at 1320 × 2868 in `Docs/Store/iPhone-6.9`, captions in `Docs/Store/README.md`, dark copies in `Docs/Store/night-review`.*
- [x] **M47 Quality-check harness.** Fixtures and a scoring script for capture (now through the voice parser), search and speed, waiting for O40. · P, X1, D *Done 7 November with 10 stand-in sentences and 10 search pairs (10 of 10 and 9 of 10; "tnet" for Tent is a real miss). O40's examples replace them.*

### Stage 1, part I: adversarial audit (P0, the very last step, 2 sessions)

- [x] **M64 Two adversarial audits of the app's logic** (owner, 7 November), after everything else in Stage 1 is merged. Two auditors work separately and don't see each other's findings until both are done: I do one myself, and Codex (GPT 6.1 Sol, medium reasoning) does the other with the brief below. Each tries to break the code, not to review its style. Claude builders fix what's confirmed; I check each fix. If Codex's usage has run out, this half is recorded as blocked and discussed with the owner, not swapped for another auditor. · D
  - **What counts as the app's logic** (there's no server): the notebook store and its model (`Data/`), backups, restore and automatic backups (`Recovery/`), the notebook move to the App Group (`NotebookFile`), Pro and the free limits (`Purchases/`), lending and reminders, trips, kits, the recap and stocktake (`Rituals/`, `Packing/`), Siri and Shortcuts (`System/Intents.swift`, `PutAwayIntent.swift`), links (`AppLinks.swift`), Spotlight, search, moving between homes, the voice parser, the widget and the Control Center buttons.
  - **Each finding** comes with a failing test that proves it (or exact steps when a test can't), the file and line, what goes wrong for the person, and a severity: data loss or a privacy leak first, then a free limit that can be got round or a wrong answer, then a crash, then the rest. Fixes don't go into the audit branches.
  - **Check:** every confirmed finding is fixed with its test kept, or recorded here as accepted with the reason; then the unit tests on iOS 26.5 and 27.0 and all UI tests run again and pass.
  - *Done 7 November. Twelve findings between the two audits, two of them found by both:*
    - *Mine (`Docs/AUDIT_CLAUDE.md`): three, all fixed. A packed thing loses its return place when that place is deleted (`b71be59`). A clock set ahead stops automatic backups (`222b08a`). A blank Shortcuts search lists private things (`419146c`).*
    - *Codex's (`Docs/AUDIT_CODEX.md`): nine. Two fixed: a stale shared notebook coming back could win over newer edits (`c8e4633`), and Siri didn't say which home (`8a4e97a`). Two were the same bugs as mine. Five accepted, with reasons in that file. Four of those need a backup file edited by hand; the fifth is a voice match on a place tree nested against how people describe it.*
    - *Each fix keeps its test. Unit tests on main (`317981d`): 165 on iOS 27 and 165 with 6 skipped on iOS 26.5. All UI tests: see `BUILD_STATUS.md`, "Adversarial audit (M64)".*

**Brief for Codex (M64)**

> You are auditing the Hereabouts iPhone app (SwiftUI, Swift 6, Core Data, StoreKit 2, App Intents; iOS 26 minimum). Work only in your worktree on a local branch `audit-codex`; never push, never upload, and don't fix anything. Your job is to break the app's logic and prove each break.
>
> **Try at least these:** malformed, truncated, huge or hostile backup files and shared files; a restore over a full notebook; crashes and kills mid-save, mid-move and mid-restore; the App Group move with a missing, damaged, short or stale copy; deleting or moving a place that has nested places, lent things, and trip or kit references; moving things between homes; every way to get past the free limits (15 things in total, 1 kit, 2 homes): Siri, Shortcuts, links, the widget, the Control Center buttons, voice, restore, moving between homes, undo, duplicates; Pro that lapses, is refunded or is shared by Family Sharing, and what a lapsed person can still see, edit and export; private things leaking through Siri, Spotlight, the widget, notifications, search, backups or logs; reminders across time zones, daylight saving, clock changes and months without the day; links with odd or hostile input; search and the voice parser with empty, very long, accented, emoji and right-to-left text; translated strings whose format specifiers don't match; concurrency between the app, the widget and the intents.
>
> **For each finding:** a failing XCTest in `LocaliserTests/Audit/` that proves it (or exact steps when a test can't), the file and line, what goes wrong for the person, and a severity: data loss or privacy leak; limit bypass or wrong answer; crash; other. Compile with `xcodebuild ... build-for-testing` (you can't run simulators; the auditor runs the tests). One commit per finding. Finish with `Docs/AUDIT_CODEX.md`: every finding, ranked, with its test's name. Don't write your model name anywhere.

### Late addition: iPhone Duo and iPad (P1, about 6 sessions)

Decided 8 November: both in 1.0. Built during the beta week, before the TestFlight build that goes to testers (O42), so the beta covers them. Both fall under M65, since they land after M64. Needs the iOS 27.2 simulator runtime for the Duo. The designs are the Duo and iPad design canvases.

- [x] **M66 Places beside things on wide screens** (owner, 8 November). One adaptive layout, used whenever the width is regular: the Duo's 7.6-inch inner screen (regular in both directions, ignores the portrait-only setting) and every iPad. The app keeps its tabs on a compact width (the Duo's outer screen and every iPhone). On a regular width it uses a sidebar-adaptable tab view: a lilac sidebar with the home's name and date, search, Find, Trips and Settings, the places with their counts, and "Add a thing" at the bottom. Picking a place shows its things beside the sidebar; on a wide enough screen (iPad sideways), picking a thing opens it in a third column, otherwise it slides over the things. Find keeps its single column, capped at a comfortable reading width and centred, with the Siri tip and streak card side by side. Trips shows the trips and kits in the sidebar and "Still to pack" beside "Packed". Sheets (New thing, Pro, Settings pages) open as centred form sheets, with New thing in two columns. Folding and unfolding the Duo, and resizing an iPad window, keep the selected place and thing, any open sheet, the voice sheet while held, a search and the introduction's page. **Check:** UI tests on the Duo simulator (sideways and upright) and the iPad 13-inch simulator open each tab, pick a place and a thing, and open New thing; the accessibility audit passes on both; the existing iPhone UI tests still pass unchanged. Screenshots of each screen go to `Docs/Verification/M66`. · D, X1 *Done 8 November: a lilac sidebar beside the content, and the place, thing, open sheets and Settings pages survive a fold or resize both ways. The six Duo wide tests ran once the Duo was unfolded (with M67).*
- [x] **M67 A native iPad app** (owner, 8 November), after M66. Set `TARGETED_DEVICE_FAMILY` to `1,2` at `project.yml:12` and `:71`, keep all four iPad orientations (`project.yml:77`), and support Split View, Slide Over and Stage Manager windows at any size, falling back to the iPhone layout when a window is compact. Add keyboard shortcuts for New thing (⌘N), search (⌘F) and the tabs (⌘1 to ⌘4), pointer hover on rows and buttons, and drag a thing onto a place in the sidebar to move it. Check on iPad: the photo and camera pickers, voice memos and the microphone prompt, Siri, the widgets and the Control Centre button (no Action button), notifications, backups and restore, and purchases. Shelf photos keep their Apple Intelligence check. Store screenshots: a 13-inch iPad set (2064 × 2752) from the demo library alongside M46's iPhone set, plus Duo screenshots if App Store Connect asks for them. Review notes say the app runs on iPad. **Check:** unit tests and every UI test pass on the iPad simulator as well as iOS 26.5 and 27.0 on iPhone; a UI test in a third-width Split View window gets the iPhone layout; `scripts/check-release.sh` confirms the device family. Once a version ships with iPad, later versions keep it. · P, X1, D *Done 8–9 November. The simulator can't open a real third-width window, so a Debug-only `--force-compact` launch argument stands in and the real check is in O39. The camera permission can't vary by device, so it says "this device" everywhere. Unit tests pass on the iPad and both iPhones; the UI suites pass on all three and the wide tests on the Duo's inner screen. A two-week trial now reads "2 weeks" on every iOS version.*
- [x] **M68 Siri finds things, not Find My** (owner, 8 November). Asking Siri where a thing is opens Find My instead of Hereabouts. The app never calls `updateAppShortcutParameters()`, so the "Where is <thing>" phrase can't match a thing's name. Call it after launch and after saves, with the names of things that aren't private. The Siri tips and the introduction teach the phrase with the app name ("in Hereabouts"). **Check:** unit tests for the parameter list (private things left out, the free limit untouched), a simulator check that the App Shortcuts are listed, and the owner asks Siri on their phone (O39). · D *Done 9 November (cd26779, 898f088, f81d24e): the notebook tells Siri the names of up to 100 things that aren't private, archived or deleted, newest first, two seconds after the last save (one call for a whole restore). New phrases "Where's", "Where is my", "Where's my" and "Find my" in all five languages; the Find tip and the introduction teach "Where's my passport in Hereabouts?". Unit tests pass on iPhone iOS 27.0 and 26.5 and the iPad; the iPhone UI suite and the iPad's wide tests pass. The simulator's Shortcuts app couldn't show the App Shortcuts, so the real check is O39. The listing's Siri paragraph now says "in Hereabouts" in all four languages; App Store Connect's descriptions were changed to match on 10 November (owner's OK), all seven languages, checked after a reload.*
- [ ] **M69 Send feedback in the app** (owner, 13 November). Settings › Send feedback opens a page instead of an email: the name (required), the message, and an email for a reply (optional). The page lists exactly what's sent: those, plus the app and iOS versions, and nothing from the notebook. Send posts it over HTTPS to `https://feedback.hereaboutsapp.com/`, a Cloudflare Worker (`Server/feedback`) that checks it and emails it to support through Email Routing. Nothing is stored, and one address can send five notes a minute at most. The address it sends to is the Worker secret `FEEDBACK_TO`, never in this repo. A failed send keeps the text and says so in the app's words; "Prefer email?" still opens a support email. The required name on the form keeps this inside Apple's optional-disclosure rule for feedback forms, so App Privacy stays Data Not Collected (owner, 13 November). · D *Built 13 November: tests eadccb5, code 515a44d. FeedbackTests (6) and the new UI test pass on iOS 27; the Worker's own tests pass (`cd Server/feedback && npm test`), and a local run answered 204, 400, 405, 413, 415 and 429 as it should. `Site/privacy.html` is updated but not live. Left: O51.*

### After an owner step

- [ ] **M48 Builds for both phones** (after M31). Development builds, or TestFlight once O42 is given. · P
- [ ] **M49 Final site address and email** (after O17). `project.yml:12` and `:13`, both pages, the review notes. Then open every Help link from a phone. · P
- [x] **M50 Safe notebook move** (before the App Group is switched on). `Data/NotebookFile.swift:31` removes the original as soon as a flag is set, and line 54 trusts any existing copy. Remove the original only after the group copy opens and its record counts match; otherwise fall back. **Check:** `NotebookFileTests` for a missing, damaged and short copy. · X2
- [x] **M51 Switch on the App Group** (after O15 and M50). `project.yml:16`, the entitlements for the app and the widget, and the 1C8F.1 reason in the privacy manifests. Write the O32 steps. · P, X1
- [x] **M52 The lent-out widget** (after M51). Medium size: who has what, since when, and the ask-back date. Private things show as "A private thing". The app reloads it after saves. · D
- [ ] **M53 Ship or cut** the shared notebook and the lent-out widget, by the cut rule, and record the result here. · merge *Owner, 8 November: ship both. The widget ships. The shared notebook ships once O32 (the owner's real-notebook move on a phone) passes.* *O32 passed 14 November: both ship.*
- [x] **M54 Purchase wording** (after O35). Fix anything that read wrong in the sandbox. · P *13 November: nothing to fix, since the owner's test purchases (O35) passed.*
- [x] **M55 One English.** Done by Codex's pass (M41) in American English. Check with a search for British spellings in the source before the first build; British spellings belong only in the English (UK) catalog (M63). · P *Checked 7 November after M42: the only British spellings left are in code comments, identifiers and test data. Re-run the search in M65.*
- [ ] **M56 Each archive** (after O42 or O44). Raise `CURRENT_PROJECT_VERSION` in `project.yml` (app and both extensions; 4 is the last one uploaded), archive with Xcode 27.2, run `scripts/check-release.sh`, upload only on the go-ahead. · P, X1 *Build 1.0 (3) archived 10 November with the redesigned Pro screen and the introduction's line about the free plan; every release check passes. Uploaded 10 November on the owner's go-ahead (O44); with automatic distribution on, it was processed by 18:15 and is in the group "Internal". Not submitted for review.* *Build 1.0 (4) archived 11 November at 6b7c743; every release check passes. Uploaded the same day on the owner's go-ahead (O44). Not submitted for review.* *Build 1.0 (6) archived 13 November with the Siri wording for lent things and Send feedback; every release check passes. The owner said yes on 14 November; the upload stopped because Xcode's App Store Connect sign-in had expired ("Failed to Use Accounts"). Upload again once the owner signs in under Xcode › Settings › Accounts.* *Uploaded 14 November after the owner signed in again (O44); App Store Connect is processing it. Not submitted for review.* *Build 1.0 (7) archived 14 November at 483dd1a with capitals on shelf photo names (O33); every release check passes. Uploaded the same morning on the owner's go-ahead ("Let's do it"). Not submitted for review.* *Build 1.0 (8), the submission candidate, archived 14 November at 1caff7a, after both pre-submission audits and the beta crash fix (`AUDIT_M65_PRESUBMIT.md`). No warnings, and every release check passes. All tests pass on iOS 27, iOS 26.5 and the iPad; two iPad tests hung once on the simulator, then passed when run again. The owner said yes to the upload and to redeploying the privacy page, which is live. The upload stopped at "Failed to Use Accounts" again and waits for the owner to sign in to Xcode.* *Uploaded 14 November after the owner signed in again. Processed (VALID), and on the owner's go-ahead chosen and saved as version 1.0's build. Version 1.0 was added to the draft beside the three purchases, release set to manual. The owner clicked Submit for Review on 14 November.* *Approved by App Review; released by the owner on 16 November. App Store Connect shows 1.0 as Ready for Sale, and the Lifetime purchase and both Pro subscriptions as Approved.* *Build 1.0.1 (9) archived 7 December at 6e51d03 and the project commit after it: no middle dots between text (4cfc00d) and the rating prompt (after "It's back" or "Found it", once per version, from someone with 10 things on 3 days; Settings › Rate Hereabouts). No warnings, and every release check passes. Unit tests and the iPhone UI tests pass; one StoreKit test hung once, then passed alone. The owner said yes to the upload on 7 December; it stopped at "Failed to Use Accounts" and waits for the owner to sign in to Xcode.* *Uploaded 8 December after the owner signed in again. On the owner's go-ahead the same day: version 1.0.1 created in App Store Connect (manual release, like 1.0), build 9 attached, What's New written in all seven languages (the dots, and Settings › Rate Hereabouts), and the iPhone app preview (`Docs/Store/Preview/iphone-preview.mp4`) uploaded to English (U.S.), 6.7-inch slot, checksum matching.* *Submitted for review 9 December at the owner's request ("Please submit the app for me"); Waiting for Review, manual release. The new age-rating questions (due 15 January 2027) and China mainland's security assessment and AIGC declaration (due 31 January 2027) are left for later, at the owner's word. The preview's poster frame stays at 5 seconds: App Store Connect refused a change while its image was still processing.* *Approved 9 December; released 11 December at the owner's word (they signed in so it could be released). Ready for Sale in 175 countries or regions.*
- [ ] **M57 Sync week** (only if B4 is tried for 1.0). · P
- [ ] **M58 CloudKit schema** to production, for a release with sync. · P, X1
- [ ] **M65 Adversarial check of the late changes** (owner, 7 November), just before the submission archive (M56 for O45). Code that lands after M64 because it waits on an owner step (M50 to M54, and any beta fixes) gets the same treatment as M64, limited to the diff since M64: I try to break it, each finding needs a failing test, fixes are checked, and all tests run again. · D *14 November, the submission build: both audits again, after the hint cards (Claude, and Codex on GPT 6.1 Sol medium). Four findings, each with a test, fixed in `5cf4d26`: see `AUDIT_M65_PRESUBMIT.md`.* *9 November, M66 to M68 done: see `AUDIT_M65_WIDE_CLAUDE.md` and `AUDIT_M65_WIDE_CODEX.md`. Found and fixed:* *10 November: the iOS 26.5 simulator runtime and the HB simulators (HB Duo, HB Claude 27, HB Claude A, iPhone 17 Pro Max) are no longer installed; the device set changed on 9 November at 17:28, not from a session. Left: iOS 27.0 and 27.2, the iPad Pro 13-inch (M5), the iPhone 18 Pro Max and the stock iPhone Duo. The iOS 26 runs here need an iOS 26 runtime downloaded again (owner's OK, it's a download).*
  - *a crash when leaving a Settings page through the iPad sidebar;*
  - *links to another home's things and places;*
  - *box labels opening the room instead of the box;*
  - *half-typed editors and open trips lost on a fold;*
  - *drag data visible outside the app;*
  - *a missing "Where are my" Siri phrase, and feminine forms in French and Portuguese.*

  *All tests pass on main at fb32dd7. Run this check again on anything that lands before the submission archive.*

  *11 November, from the beta (owner's phone, build 3): Settings showed "The operation couldn't be completed. (Cocoa error 134501.)" under Reminders. It wasn't about reminders. The app wrote any failure to refresh the notebook into the reminders line, and the failure was a saved place in the change history that belonged to another notebook file (134501) or had been trimmed away (134301). Fixed in 2af0233, tests in 643f589:*
  - *a saved place that no longer works is forgotten and the history is read from the start, so the error doesn't happen;*
  - *Reminders shows one of two messages in the app's own words, never the system's text;*
  - *if the notebook can't be refreshed, Settings says "Hereabouts couldn't refresh your notebook. Close the app and open it again. Nothing has been deleted." and the Settings tab shows its mark;*
  - *all three lines are in the five languages.*

  *11 November (owner: the same for every other failure): 45 more places could show the system's own error text. None does now (tests 5f05628 and a6c8480, code f44a4c6 and f4221f7):*
  - *the app's own errors keep their words ("Enter a name.", "This backup is damaged. Choose another one.");*
  - *anything else gets one of nine sentences in `Localiser/Support/PlainWords.swift`, each in the five languages: a general one, five for backups and the spreadsheet, two for the App Store and one for voice;*
  - *only a failed restore says the notebook is exactly as it was, because a restore is one save. The general sentence makes no such promise;*
  - *closing the Apple Account prompt during Restore purchases says nothing, since nothing went wrong;*
  - *a test reads the source and fails if any file but `PlainWords.swift` uses `localizedDescription`;*
  - *the screen shown when the notebook won't open keeps one small line, "Details for support:" with the kind of failure (for example "NSCocoaErrorDomain 134110"), so support has something to go on. The system's sentence goes only into the support email. The owner can ask for the line to be hidden.*

  *The iOS 26.5 simulator is back (runtime downloaded 11 November with the owner's OK). Two UI tests failed there and both were faults in the tests (13f5705): one checked that the new-thing sheet had closed without waiting for it, and the accessibility audit reported a different few lines of the Pro screen each run as low contrast when they measure 5.55:1 and 14.38:1 from the audit's own pictures. Below iOS 27 the audit's contrast reports on plain text are passed over on that one screen, with the measurements written beside the rule; on iOS 27 the rule doesn't apply.*

  *All tests pass at f4221f7: 219 unit tests on iOS 27 and on iOS 26.5 (8 skipped there: the App Store tests need iOS 27), 41 UI tests on each with no failures (23 skipped on a phone: the wide-screen tests, the language tour and the store screenshots).*

  *12 November, from the beta (a friend's feedback on build 4, the owner's decisions the same day):*
  - *On New thing, the place row read as a label with the chosen place small and grey at the far end. It now reads like the Name field above it: until a place is chosen it says "Place" in grey, like Name's placeholder, and once one is chosen the place leads in body text with its last part in bold ("Garage › Back wall › **Rack 2**"). The place editor's "Inside" row keeps its label, since it sits among other labelled rows.*
  - *Lending was hard to find at the bottom of Places. Lent out is now its own tab, left of Settings, which stays the rightmost: Find, Places, Trips, Lent out, Settings. It lists what's lent from every home with who has it, since when, where it usually lives and when to ask for it back (in the warning colour once that day has passed). "Lend something" picks a thing in this home that isn't lent out and opens Lend it for it. The section is gone from Places. On wide screens Lent out is a sidebar row with its count, ⌘4 opens it and Settings moves to ⌘5. The lent-out widget and `hereabouts://lent` open the tab.*
  - *The Pro screen didn't make it plain that lending is free. Lending now has its own row, "Who has it, and a reminder to ask for it back", included in Free and Pro, and "Everything else" no longer lists it.*
  - *All new words are in the five languages. The store screenshots (iPhone, iPad and Duo) and the Pro review screenshot show the old tab bar and sidebar, so they need retaking. The owner said yes the same day to retaking and uploading them, and to build 5 for the internal group.*
  - *Telling the borrower (the owner's yes, 12 November): "Text them". A borrower doesn't have the app, so the lender sends the note. The ask-back reminder has a "Text them" button: it opens Hereabouts (so the phone is unlocked first) at the thing, with Messages over it and a note already written ("Hi Sam, could I have my Cordless drill back when you get a chance?"). The lender picks the person in Messages' own To field and taps send, so Hereabouts keeps only the name and never reads contacts or stores a number. The thing page has the same "Text Sam" button under It's back. A device without Messages (an iPad without iMessage, the simulator) shares the note from the thing page instead, and its reminders have no button. The note keeps a private thing's name, since the lender reads it before sending; a reminder that hides names still says only "Ask for something back." The French note says "tu", as a text between friends would. On the thing page, "Where it's been" and "Packed trips" headers are now pencil on paper: the list's own grey measured too faint by the audit.*
  - *Tests dcacd85, code 4315d9f. 224 unit tests pass on iOS 27 and on iOS 26.5 (8 skipped there), and the 43 UI tests pass on both with no failures. On the iPad Pro 13-inch the wide tests pass; in the full run one (shortcuts while a sheet is open) hung waiting for the app to settle and passed in 29 seconds when run again. A simulator has no Messages, so it shows the share sheet with the note instead; the first real check of "Text them" in Messages is on a phone with build 5.* *Checked 13 November by the owner on build 5: "it works perfectly".*
  - *Tests 980a8df, code 10cec2e. 221 unit tests pass on iOS 27 and on iOS 26.5 (8 skipped there). The 42 UI tests pass on iOS 27. On iOS 26.5, two failed in the full run and passed when run again: a dropped keystroke saved "Kettl", and the audit reported the unchanged Backup page's text as not growing with the text size. On the iPad Pro 13-inch the wide tests pass (the store shots run on demand). At the largest text size the audit called the sidebar's "Lent out" clipped beside its count, though it's whole on screen, so it joins "Hall closet" on the list of row names it may report. The Duo's wide tests wait for it to be unfolded.*

  *13 November, from the beta and the owner:*
  - *Siri on a lent thing (owner's wording): "You lent your Cordless drill to Sam on 12 November and haven't received it back yet." With no lend date saved it leaves out the date; a private thing still says only that it's private. Tests ca5a5a7, code af4548f.*
  - *Send feedback in the app (M69). Tests eadccb5, code 515a44d.*
  - *This check, over everything since fb32dd7 (13 November). Two findings, each with a failing test first:*
    - *"Take your notebook with you" said "Nothing leaves this iPhone…", which stopped being true once feedback can be sent. It now says "Your notebook stays on this iPhone, apart from copies you save and, with Pro, weekly backups to your own iCloud Drive", in the five languages, and a test fails if any language promises that nothing leaves (tests 4fdafe0, code 866d2f1).*
    - *What was typed in Send feedback was lost on a fold or an iPad resize, because the page kept it itself. The window keeps it now, as it does every other editor's; an unsent note waits if you leave the page, and after sending the next one starts empty (tests abbaa34, code 29968c2).*
    - *Checked and fine: the feedback Worker (no header injection, size and rate limits, no posts from other sites' pages), Text them (it only opens for a thing that's still lent), the Siri wording, the notebook refresh fix, the Lent out tab and widget, the place row, the Pro screen's buying and restoring, and the British spelling search (M55: none in the English wording).*
  - *All tests pass at 29968c2: 233 unit tests on iOS 27 and on iOS 26.5 (8 skipped there: the App Store tests need iOS 27), and the 44 UI tests on both with no failures (23 skipped on a phone: the wide-screen tests, the language tour and the store screenshots). On the iPad Pro 13-inch the 21 wide tests pass (the store shots run on demand). The first iOS 27 run hung for two hours inside Apple's StoreKit test service on the simulator; after a simulator restart the same test passed in 0.13 seconds. Runs now give each test 10 minutes (`-test-timeouts-enabled YES -default-test-execution-time-allowance 600`), so a stuck one fails instead of holding up the rest.*

### Set aside for the owner

Blocked items found while building. Each waits for a talk with the owner.

- **Voice rule, parts 1 to 3 pass** (7 November): M20 merged within its time box; 48 of the 50 practice sentences right (96%; 47 on the first run, before a plural rule for "shelves"); a place the notebook doesn't know is never filled in; nothing saves without a tap. Part 4, working offline on iOS 26, and live microphone capture need a phone (O39). Voice stays on until then. *8 November: the owner tried voice memos on their phone, found they work well, and decided voice ships in 1.0. The listing descriptions get the voice paragraph back, and store shot 2 stays.*
- **Family Sharing for the monthly and yearly plans.** *Decided 8 November (owner): on for all three Pro products, and Pro lists family sharing as a benefit. Turned on in App Store Connect (O21). The support page, the paywall and the review notes are updated to match.*
- **Signed builds.** An archive signed with the Apple Development certificate for team BRLCAAM57K built and verified on the Mac (M31). Installing on a phone waits for M48.
- **Pushing.** `main` is pushed to the GitHub repository chinonsoobeta/Hereabouts as work lands. Uploads to App Store Connect still wait for the owner's go-ahead.
- **Telling the borrower** (beta feedback, 12 November). *Decided 12 November (owner): build "Text them". Built the same day; see M65.*
- **Feedback in the app** (owner, 13 November). *Written in Settings and sent to support through a Cloudflare Worker on the site's own Cloudflare account, with an optional email for a reply. The name is required so App Privacy stays Data Not Collected (M69, O51).*

## 6. Recommendations

1. **Make the subscription case in the review notes** (O4, M34). Say what Pro keeps getting: weekly automatic backups (M59), regular updates, and household sharing and sync planned for 1.1. Keep Lifetime alongside for people who don't want a subscription. If Apple still objects, ship Lifetime only and bring the plans back in 1.1.
2. **Portrait only** (O1, decided).
3. **Run Codex's pass once**, in American English, after the cut and the Settings tab, so the wording and the spelling are settled together.
4. **Keep voice memos honest.** Show what was heard, never guess a place, keep no recording. If it isn't reliable by the end of Stage 1, ship without it.
5. **Turn off Mac and Vision Pro** (O27).
6. **Tell people Siri can find things** (M22). It's built, and the feedback suggests nobody found it.

## 7. App Review

| Guideline | Usual failure | Hereabouts |
| --- | --- | --- |
| 2.1 Completeness | Crashes, placeholders, products not attached | Products attached (O29). Real phones checked (O31 to O39) |
| 2.1 Completeness | Paywall can't load in review | Products ready and attached. Route to the paywall in the notes. M45 checks the route; O35 proves the plans load |
| 2.1 Data safety | Data loss on update | Release gates; the shared notebook ships only with M50 and O32 |
| 2.3 Accurate metadata | Listing promises what the build lacks | Description rewritten without receipts (M36). Voice and shelf photos only if they ship, "on supported iPhones" |
| 2.3.3 Screenshots | Not the real app | Real screens from the demo library (M46) |
| 3.1.1 In-app purchase | Paying outside Apple | StoreKit only |
| 3.1.2 Subscriptions | Missing terms, unclear trial, thin ongoing value | Terms on the paywall, trial per plan (M30), Terms of Use line, ongoing value from weekly automatic backups (M59) and argued in the notes (M34), Lifetime offered alongside. Fallback: Lifetime only |
| 4.2 Minimum functionality | Thin utility | Native app with Siri, widgets and Control Centre |
| 5.1.1 Privacy policy | Missing or incomplete | Rewritten (M33), live (O18) |
| 5.1.1 Permissions | Vague strings, asking at launch | Calendar permission gone. Microphone and speech asked only when you first record. Badge dropped (M27) |
| 5.1 Privacy claims | App does more than it says | Data Not Collected (O24); Send feedback meets the optional-disclosure rule and the policy describes it (M69). Private-thing promises kept by M7 and M8. Recordings not kept |
| Privacy manifests | Missing reasons | App, Control Centre (M25), widget (M21), App Group reason (M51) |
| Orientation | Broken landscape | Portrait only on iPhone (M23). On iPad and the Duo's inner screen, every orientation is laid out and tested (M66, M67) |

**Pre-submit check**, on the day:

- [ ] The archive is from `main` and passed `scripts/check-release.sh`.
- [ ] It's the exact build tested in TestFlight.
- [ ] The voice rule and the cut rule are recorded, and the description matches them.
- [ ] No open data-loss defect, no place ever filled in unseen, and proof that real reminders arrived.
- [ ] Products attached and ready, with metadata and review screenshots.
- [ ] iPhone and 13-inch iPad screenshots uploaded (and Duo, if asked).
- [ ] Privacy and Support URLs open on a phone off your Wi-Fi.
- [ ] Terms of Use line in the description.
- [ ] Data Not Collected, age rating done, Mac and Vision Pro off.
- [x] Content Rights: no third-party content. *Saved 13 November by the owner.*
- [x] App encryption: nothing to upload. The app declares no non-exempt encryption; Send feedback uses the system's HTTPS, which is exempt.
- [x] Send feedback reaches support from a phone (O51). 14 November.
- [ ] Review notes pasted.
- [ ] Manual release selected.
- [ ] The owner has written "submit" in this conversation.

## 8. Not in 1.0

- **1.1:** household sharing, sync if it missed 1.0, voice memos or the shared notebook if their rules moved them.
- **A separate app:** receipts, returns, warranties and expiry dates, starting from the `receipts-spinoff-base` tag (M1).
- **Later:** a Mac layout, a Face ID lock, NFC tags, an insurance report, Android.

## 9. Where this plan came from

| Run | Date | Reviewer | What it added |
| --- | --- | --- | --- |
| P | 4 Nov | Claude | The first plan, the owner and Mac split, the review table |
| X1 | 4 Nov | Codex, medium reasoning | Factual corrections, the App Group entitlement and reason, privacy-page gaps, the launch gates, beta review, the fresh-install route, per-product trials, ongoing value |
| C2 | 5 Nov | Claude, every file read | Font licences present, the trial reminder, the badge permission, a stale comment |
| X2 | 5 Nov | Codex, low reasoning | 32 findings, all confirmed in the source |
| D | 7 Nov | Owner | Cut receipts and return dates, Settings tab, new widget job, voice memos, the wording pass |

**What happened to the 5 November items**

- **Cut with the receipts feature, recorded in `RECEIPTS_SPINOFF.md` for the separate app:** private source text in calendar notes, the scan count dropping on delete, "no reminders left" on the Due page, both share-sheet fixes, and building the share extension.
- **Folded into M3:** the "Expires" label on ask-back dates.
- **Renumbered:** the 5 November M1, M3 to M6 and M8 are now M6 to M11. M10, M11 and M13 to M18 are now M12 to M19. Hygiene, docs and verification follow as M23 to M47. The safe notebook move and the App Group are now M50 and M51.
- **Not taken:** the accessibility-audit exemptions (each has a by-eye check, the rule in `CODEX_HANDOFF.md` line 31) and the refund-as-expiry test (the local test store can't expire a subscription; the sandbox pass covers it). Shipping without the shared notebook was the owner's call on 12 October; the cut rule handles the risk instead.

## 10. Next step

O3, O4, O10, O11 and O14 to O15a are done. The owner answers the rest of Stage 0 and waits for the Paid Apps Agreement to turn Active. I start Stage 1 with M1 to M5, M60 and M61: the cut, the Settings tab and the new free limits, which don't depend on any answer.
