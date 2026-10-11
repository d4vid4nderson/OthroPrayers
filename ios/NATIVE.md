# The native app

A SwiftUI app — no WebView — built from the same content as the site.

> **None of the Swift in here has ever been compiled.** It was written on Linux,
> where there is no Swift toolchain and no iOS SDK, so nothing could be
> type-checked. Expect the first build to need fixes. Everything *generated* —
> the content model, the structure, the fonts, the icons — has been verified.

## How the content gets here

`build.py` stays the single source of truth for every word of prayer. Two
generators turn it into data the app reads at launch:

```sh
python3 build.py            # writes the pages, and ios/Content/structure.json
python3 export_content.py   # writes ios/Content/content.json
```

- **`structure.json`** — the four hours with their time windows, each book's
  section order, and the extras.
- **`content.json`** — 16 pages as semantic blocks: headings, rubrics, verses,
  their inline marks, and cross-references between pages.

The Xcode project references `ios/Content/` where the generators write it, so
the app cannot drift from the site. Re-run both and rebuild; that is the whole
content workflow.

`export_content.py` refuses to drop anything it does not recognise — if you add
a new kind of markup to `build.py`, it will fail loudly rather than silently
lose a line of a prayer.

## Building it

```sh
brew install xcodegen
cd ios && xcodegen generate && open Prayers.xcodeproj
```

Then set your team under **Signing & Capabilities** (or put the Team ID in
`project.yml` under `DEVELOPMENT_TEAM`).

Deployment target is **iOS 26.0**, for Liquid Glass. Drop it to 18.0 in
`project.yml` if you need older devices; the app uses stock components, so it
degrades to the pre-Liquid-Glass look rather than breaking.

## How it adopts iOS 27

Deliberately, by using stock components rather than hand-painting surfaces:
`TabView`, `NavigationStack`, `.toolbar`, `Form`. The system gives those Liquid
Glass, with the specular highlights, scroll-edge behaviour and morphing that a
hand-rolled material cannot reproduce. What the app supplies is the palette, the
type and the restraint.

One place is marked for you to upgrade on the Mac: the hero card on Today uses
`.background(.regularMaterial, …)` because that is an API I could be certain of
without a compiler. There is a comment in `TodayView.swift` showing the
`.glassEffect(…)` form to try once it builds.

## The two themes

The app carries two finished designs, chosen in **Settings › Theme**:

- **Sanctuary** — the app as drawn. Serif on a near-black ground, one warm
  gold, Liquid Glass where the system will draw it.
- **Terminal** — the same book re-set as a console. Monospaced throughout,
  black, amber for anything you can touch, rules where Sanctuary has cards and
  rectangles where it has capsules. It is the Terminal Weather look, from the
  same palette values.

This is a choice between two systems, not a colour picker: every token lives in
`App/Sources/Skin.swift` and is read from the environment as `\.skin`, so a
view that names a colour or a corner radius directly has stepped around the
seam and will be wrong in one of the two. `Design.swift` holds the primitives
that know about both — `Masthead`, `PromptLine`, `ActionButton`, `panel()`,
`pill()`, `consoleList()`, `pageTitle()`.

**The home screen icon follows the theme.** Terminal brings its own, drawn by
`generate_terminal_icon.py` into `AppIcon-Terminal.appiconset` and switched at
runtime with `setAlternateIconName`. Two build settings ship it —
`ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` and
`ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS` — and dropping either one
fails silently, which is what `ThemeUITests.testTheIconFollowsTheTheme` is
there to catch. iOS raises its own "You have changed the icon" alert on every
change and there is no public way to silence it.

```sh
python3 generate_terminal_icon.py     # needs Pillow
```

## The widgets

Two, in the `PrayersWidgets` extension:

- **Prayer** — small, medium and large home screen tiles.
- **Prayer Line** — the Lock Screen, rectangular or inline.

### What a tile shows

Long-pressing a tile and choosing *Edit Widget* opens one question with three
answers, declared as a `WidgetConfigurationIntent` in `PrayerIntent.swift`:

- **A prayer each hour** — the default, and the point of the thing: a prayer
  you did not go looking for.
- **A prayer I choose** — one prayer, always. The picker lists the pool
  alphabetically with the page each prayer is printed on underneath it,
  because the book sets four different Collects, and it searches the text as
  well as the title so "have mercy" finds the Jesus Prayer.
- **The office due now** — not a prayer at all: which hour it is and what
  follows. A door rather than a page, so the large tile carries the whole
  day's offices with the current one lit, the medium the next two, and the
  small the next one; every row is its own link, because somebody looking at
  Compline in the afternoon is as likely to be reading ahead as to be behind.

The reader's choice is stored as `slug#title`, which survives a rebuild of the
book in a way an index into the pool would not. A tile set to a prayer a later
edition has stopped printing falls back to the rotation rather than going
blank.

### Which prayer

**Deterministic, not random.** `PrayerPool` seeds a shuffle on the day and
indexes it by the hour, so every time WidgetKit asks — on a reload, after a
reboot, when the tile is added to a second home screen — it gets the same
answer for the same hour, and the order is different tomorrow. The pool is the
book's prayers minus its lists (the duties, the fasting norms, the Mass essay),
filtered by length to what each tile can actually hold, and deduplicated by
text: the book prints the Hail Mary at morning, noon and evening, which is
right in a book and would have made it three times as likely to come up here.

### Which skin

The tiles follow the app. `Settings` writes the theme to an App Group
(`group.com.orthoprayers.western`, `SkinStore` in `Skin.swift`) and wakes the
timelines; a tile reads it when it draws rather than carrying it in the
timeline entry, because a theme is not a fact about an hour of the day. If the
group ever failed to provision, the tiles would quietly draw Sanctuary — which
is the right way round for a failure nobody sees.

Each skin gets the half of its own page design that survives at tile scale:
Terminal keeps the prompt line, the rules and the amber; Sanctuary keeps the
gold ornament, the serif and the quiet. Terminal's tile is **not** painted the
app's pure black but `#0E0E0E`, the same value the Terminal Weather and
calendar tiles use — iOS draws a specular rim along the top and bottom edge of
every widget and nothing turns it off, and against pure black that rim is a lit
outline floating in a void. Two terminal widgets stacked on one home screen
also have to be the same black, or the newer one reads as a rendering fault.

The extension compiles `Skin.swift` and `Model.swift` from the app rather than
going through a framework: the amber has to be defined exactly once, and the
content types have to describe `content.json` exactly once. Tapping a tile
opens through the `prayers://page/<slug>` deep link.

Type is set in **points** here, not text styles: WidgetKit hands out a
rectangle of a fixed size, and a prayer at the accessibility sizes would be
clipped off the bottom of it. `TileType` steps the size and line count by the
length of the prayer so that every length lands at roughly the same printed
height — the measure is what is held constant, not the number.

## What the native version gains over the WebView

- **Real Dynamic Type.** Every size is a semantic text style, so the app follows
  the phone's own text-size, bold-text and contrast settings. The web version's
  bespoke three-step control is gone — nothing else on the device knew about it.
- **Local notifications** for each hour. No server, nothing leaves the phone.
- **VoiceOver** that reads a prayer as one passage, with the contents disclosure
  announcing its own state.
- **The app icon follows the phone's appearance** — bronze, steel, tinted.

## TestFlight

Already handled in the project:

- `ITSAppUsesNonExemptEncryption: false`, so App Store Connect stops asking
  about export compliance on every upload.
- `PrivacyInfo.xcprivacy` declaring no tracking, no collection, and the one
  required-reason API the app touches (UserDefaults, `CA92.1`).
- A launch screen on the Sanctuary ground, so the first frame is never white.
- `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `project.yml` — bump
  `CURRENT_PROJECT_VERSION` for every upload; App Store Connect rejects a repeat.

What you still have to do:

1. The app record exists in App Store Connect as **Orthodox - Western Rite**,
   bundle ID `com.orthoprayers.western`. The widgets sign as
   `com.orthoprayers.western.widgets`; automatic signing creates that App ID on
   the first archive.
2. `./ios/archive.sh --upload`, or **Product › Archive** in Xcode.
3. Internal testers (your own team, up to 100) need no review. **External
   testers require Beta App Review**, which is lighter than full App Store
   review but is still a review — and a prayer book that is entirely offline
   content is a much easier case to make than a thin web wrapper.

### Making a build

```sh
./ios/archive.sh              # archive and export
./ios/archive.sh --upload     # and upload to App Store Connect
```

It bumps `CURRENT_PROJECT_VERSION` for you, because App Store Connect rejects a
build number it has already seen. Upload needs an App Store Connect API key —
put the two identifiers in `ios/asc.env` (gitignored) and the `.p8` itself in
`~/.appstoreconnect/private_keys/`:

```
ASC_ISSUER_ID=...
ASC_KEY_ID=...
```

### The one thing worth fixing first

The app icon masters are **356px, cut from a screenshot**, so the 1024px icons
are a ~2.9× upscale. That was tolerable for sideloading; on TestFlight the icon
is the first thing a tester sees, and App Store Connect renders it large. If you
can find the original artwork at full size, drop it in and re-run:

```sh
python3 generate_icons.py --ios
```

## Still to do

- **The Capacitor app is still here** (`ios/www`, `capacitor.config.json`,
  `package.json`). It still works, and is the fallback until this one builds.
  Delete it once you are happy.
