# Reddit video: "Where's the spare charger?"

A 33.5-second ad for Reddit, 1080 × 1350 (4:5, which fills the feed on phones and sits well on desktop), 30 fps. Reddit plays video muted until it's tapped, so every idea is carried by the words on screen; the music and sounds are a bonus.

**The idea.** Ask the question everyone asks, then answer it straight away in the app. The HERE. stamp from the icon lands on the answer. Then show how the answer got there (you said it when you put the thing away), where it lives, the lending, and the promise. One spare charger runs through saving, finding and places; the drill lent to Sam is the lending example. Everything is drawn in the app's look: paper (F6F1E9), purple ink (5B3DB8), marigold (F4A63A), Fraunces for headings and Atkinson Hyperlegible for labels, stamps tilted the way the app tilts them, and dotted leader lines.

**Sound.** A soft marimba tune at 75 beats a minute in D major, synthesized for this video (no licensed music). A pickup plays under the question and the groove starts as HERE. lands. There's a low thud under each stamp, a pencil scratch under each new line and when a circle draws, a soft whoosh when the phone moves, and key ticks as "charger" types.

| Time | Picture | Words on screen |
| --- | --- | --- |
| 0:00–0:04 | **Find it.** The question is on screen in the first frame, with the phone already rising. "charger" types into search and one answer comes back. The circle draws around its place, HERE. lands under it, and the path is spelled out large. The question becomes the name, and the stamp flies to the corner. | "Where's the spare charger?" Path: "Garage › Back wall › Blue tin". Then: "Hereabouts remembered." |
| 0:04–0:12 | **Say it.** A microphone card: the sentence arrives word by word and the thing, the box and the place are highlighted. The phone rises on the New thing form with the place filled in, pushes in on it, and a WRITTEN DOWN stamp lands. Then a second card with the Siri phrase. | Stamp: SAY IT. "Save it when you put it away." Spoken: "the spare charger is in the blue tin on the garage back wall". Then: "Hands full? Tell Siri." Card: "“Write something down in Hereabouts”" and "It asks what and where, then writes it down." |
| 0:12–0:17 | **File it.** Notebook cards open into each other: Garage, Back wall, then Blue tin, where the circle marks the spare charger. The path builds above the cards. | Stamp: FILE IT. "Save the exact shelf or box." Path: "Garage › Back wall › Blue tin". |
| 0:17–0:25 | **Lend it.** The Lent out row, then the drill. WITH SAM and ASK FOR IT BACK: IN 5 DAYS slam onto the screen big, then shrink onto the app's own stamps. The camera pushes in and the circle draws around Text Sam. | Stamp: LEND IT. "Keep track of who borrowed it." Then: "When it's due, tap to text Sam." |
| 0:25–0:29 | **Private.** Three stamps thud down one after another, each at its own angle. | NO ACCOUNT. NO ADS. NO TRACKING. Then: "Saved on your device." |
| 0:29–0:33.5 | **End card.** Everything arrives within a second, then holds for four. The tune resolves. | Icon. "Hereabouts" "Try it free for your first 15 things." "Unlimited from $2.99 a month." App Store badge. "For iPhone and iPad" "hereaboutsapp.com" |

A small HERE. stamp sits in the top-right corner from 0:04 to 0:29, so the brand stays on screen whenever someone scrolls in mid-way.

Rules the copy follows: no middle dots between words; claims match the app (no account, no ads or analytics, the notebook is saved on the device, free for 15 things, the Siri phrase is the app's own App Shortcut); the demo library supplies every name on screen, so no real person's details appear. The price is the US monthly price.

## Why it's cut this way

The first cut ran 55 seconds. On 11 December it was reviewed by Codex as a creative director, and by an Opus 5.5 reviewer that had never heard of the app and saw only frames of the video. They agreed on most points, and this cut follows them:

- Answer the hook within the first three seconds.
- Use one example throughout.
- Show that saving takes a sentence or a Siri request.
- Lead the later half with lending.
- Zoom in on every phone shot.
- Drop packing.
- Put the free offer and a price on the end card.

The cold viewer's main reason not to download was having to log things by hand. The Siri card answers that. The first cut's script and renderer are in git history (9184674).

## Post text for Reddit

Title: **I built an iPhone app to remember where I put things and who borrowed them**

Body: keep it short and in your own words, with a true reason you made it if you want one. Say plainly that you do have to tell it where things go, then the link. Something like:

"You tell it where something is when you put it away (say a sentence, or ask Siri), and it finds it again later. It also remembers who borrowed what and reminds you to ask for it back. No account, no ads, no tracking. Free for your first 15 things, then unlimited from $2.99 a month (US), or a yearly plan with a week's free trial. https://apps.apple.com/app/id6832324775"

## How it's made

The finished video is `Hereabouts Reddit ad 1080x1350.mp4` in the promo folder (`~/Documents/Hereabouts Promo Screenshots/Reddit video/`): 33.5 seconds, H.264 at 30 fps with AAC stereo, about 42 MB. A 20 MB copy for previewing on a phone sits beside it, and the first cut is in `First cut (55 s)`. The videos are kept out of the repository because of their size.

`RedditVideo/render.swift` draws every frame with Core Graphics: paper, stamps, the marigold circle, the cards and a phone that shows the app recordings. It uses the app's fonts from `Localiser/Design/Fonts`, the app icon from the asset catalog, and the App Store badge from `Site`. It also synthesizes the soundtrack. `RedditVideo/mux.swift` puts the two together without re-encoding.

The phone footage comes from two simulator recordings of the demo library on the iPhone 18 Pro Max simulator, with the status bar set to 9:41:
- `testAdTour`: the spare charger is said, kept and found.
- `testPreviewTour`: the lending scenes. This is the same run that made the App Store preview; see `Docs/Store/README.md`.

Each test waits for `tour.go` so that `xcrun simctl io <device> recordVideo` can start first. Run from the repository root:

```bash
swiftc -O -o render Docs/Marketing/RedditVideo/render.swift
export TOUR_RECORDING=path/to/ad-tour.mov PREVIEW_RECORDING=path/to/preview-tour.mov
./render stills 0,2.3,8.6,15.8,20.6,31 sheet.jpg
./render video video.mp4
./render audio audio.m4a
swift Docs/Marketing/RedditVideo/mux.swift video.mp4 audio.m4a hereabouts-reddit.mp4
```

Scene start times are the constants `SAY`, `FILE`, `LEND`, `PRIVATE` and `END` in `render.swift`; the moments of each recording it uses are in its `footage(_:)` function.
