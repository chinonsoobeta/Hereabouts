# Reddit video: "Where's my…? HERE."

A 55-second ad for Reddit, 1080 × 1350 (4:5, which fills the feed on phones and sits well on desktop), 30 fps. Reddit plays video muted until it's tapped, so every idea is carried by the words on screen; the music and sounds are a bonus.

**The idea.** Everyone has a list of "Where's my…?" questions. The app's icon is the answer: a purple **HERE.** stamp inside a hand-drawn marigold circle. The ad asks the questions, then answers each one with the app: stamps thud down, the marigold circle draws itself around the answer, and the app's own screens move in a phone that pushes in on what matters. Everything is drawn in the app's look: paper (F6F1E9), purple ink (5B3DB8), marigold (F4A63A), Fraunces for headings and Atkinson Hyperlegible for labels, stamps tilted the way the app tilts them, and dotted leader lines.

**Sound.** A soft marimba tune at 75 beats a minute in D major, synthesized for this video (no licensed music), that climbs a note with each question and starts its groove on the HERE. stamp, with a low thud under each stamp, a pencil scratch under each handwritten question and a soft whoosh when the phone moves.

| Time | Picture | Words on screen |
| --- | --- | --- |
| 0:00–0:05 | **Hook.** Blank notebook paper. Four questions write themselves on, one every 0.8 seconds, each a little crooked, like notes on a fridge. They slide away and one line writes on in italics. | "Where's the spare key?" "Who has my drill?" "Which box are the coats in?" "Did I pack the charger?" Then: "You put it somewhere sensible. Then you forgot where." |
| 0:05–0:09 | **The answer.** The HERE. stamp slams down in the middle (a thud, a little shake), and the marigold circle draws itself around it. The name rises underneath. | "Hereabouts" "remembers where you put things." |
| 0:09–0:19 | **Say it.** A big microphone button pulses; the sentence appears word by word as if spoken, and the marigold highlighter sweeps under the thing, the box and the place. The phone rises with the New thing screen already filled in, and pushes in on the new place, which gets the marigold circle. | Stamp: SAY IT. "Just say where you put it." Spoken: "the spare charger is in the blue tin on the garage back wall", with small stamps under the marked words: THING, PLACE, INSIDE. Then: "It fills in the rest." |
| 0:19–0:27 | **Find it.** In the phone, "running" is typed into search and one answer comes back. The camera pushes in on it, the circle draws around "is in Hall closet", and a HALL CLOSET stamp lands beside it. | Stamp: FIND IT. "Type a word. Get the place." Then: "Or ask Siri: “Where's my passport in Hereabouts?”" |
| 0:27–0:35 | **Lend it.** The Lent out tab, then the drill. Two big stamps slam onto the screen one after the other, then shrink back into place on the phone. The camera pushes in on It's back, and the circle draws around Text Sam. | Stamp: LEND IT. "Remember who has it." Stamps: WITH SAM, ASK FOR IT BACK: IN 5 DAYS. Then: "And when to ask for it back." Caption: "A reminder on the day. One tap to text them." |
| 0:35–0:40 | **Every place.** The phone drops away. Notebook cards zoom into each other: Garage opens into Back wall, which opens into Rack 2, where the drill is, and the circle draws around it. The path builds above the cards. | Stamp: PLACES. "Every room, shelf and box." Path: "Garage › Back wall › Rack 2". |
| 0:40–0:44 | **Pack it.** The phone returns on the Ski trip list, and the camera glides down past the places it's sorted by. | Stamp: PACK IT. "Packing lists sorted by place." The circle marks the "Bedroom › Drawer 3" group. |
| 0:44–0:49 | **Private.** Three stamps thud down one after another, each at its own angle. | NO ACCOUNT. NO ADS. NO TRACKING. Then: "Your notebook stays on your iPhone." |
| 0:49–0:55 | **End card.** The app icon settles in the middle, with the name, the line and the App Store badge. The tune resolves. | "Hereabouts" "Find your things." App Store badge. "Free for your first 15 things. On iPhone and iPad." "hereaboutsapp.com" |

A small HERE. stamp sits in the top-right corner from 0:09 to 0:49, so the brand stays on screen whenever someone scrolls in mid-way.

Rules the copy follows: no middle dots between words; claims match the app (no account, no ads or analytics, the notebook is saved on the iPhone, free for 15 things); the demo library supplies every name on screen, so no real person's details appear.

## Post text for Reddit

Title: **I made a notebook app for remembering where you put things (and who borrowed them)**

Body: keep it short and personal, in your own words, then the link. Something like: "I kept losing track of spare keys, chargers and the drill I lent out, so I built Hereabouts. You say or type where you put something, then search for it later. It also remembers who you lent things to and nudges you to ask for them back. No account, no ads, no tracking. Free for your first 15 things. https://apps.apple.com/app/id6832324775"

## How it's made

The finished video is `Hereabouts Reddit ad 1080x1350.mp4` in the promo folder (`~/Documents/Hereabouts Promo Screenshots/Reddit video/`): 55 seconds, H.264 at 30 fps with AAC stereo, about 63 MB. It is kept out of the repository because of its size.

`RedditVideo/render.swift` draws every frame with Core Graphics: paper, stamps, the marigold circle, the notebook cards and a phone that shows the app recording. It uses the app's fonts from `Localiser/Design/Fonts`, the app icon from the asset catalog, and the App Store badge from `Site`. It also synthesizes the soundtrack. `RedditVideo/mux.swift` puts the two together without re-encoding. The phone footage is the simulator recording of `testPreviewTour`, the same run that made the App Store preview (see `Docs/Store/README.md`). Run from the repository root:

```bash
swiftc -O -o render Docs/Marketing/RedditVideo/render.swift
RECORDING=path/to/raw.mov ./render stills 5.9,13.6,25.6,30.7,38.3,47 sheet.jpg
RECORDING=path/to/raw.mov ./render video video.mp4
./render audio audio.m4a
swift Docs/Marketing/RedditVideo/mux.swift video.mp4 audio.m4a hereabouts-reddit.mp4
```

The scene timings above are the ones in `render.swift`; the source seconds of the recording it uses for each scene are in its `footage(_:)` function.
