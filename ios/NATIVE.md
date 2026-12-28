# The native app

A SwiftUI app — no WebView. This is the app; there is no longer a website
beside it.

> **Most of this has compiled on a Mac, but not all of it.** The Swift is
> written on Linux, where there is no Swift toolchain and no iOS SDK, so
> nothing can be type-checked here. The core built and ran; anything added
> since may still need fixes on the first build. Everything *generated* — the
> content model, the structure, the fonts, the icons — is verified on every
> change.

## How the content gets here

`build.py` stays the single source of truth for every word of prayer. Two
generators turn it into data the app reads at launch:

```sh
python3 build.py            # writes build/*.html, and ios/Content/structure.json
python3 export_content.py   # writes ios/Content/content.json
```

The pages in `build/` are an intermediate step and are gitignored — nothing is
served anywhere. See the root [README](../README.md) for the whole chain.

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

Deployment target is **iOS 27.0**, for second-iteration Liquid Glass and
`.crossFade`. Drop it to 18.0 in `project.yml` if you need older devices; the
app uses stock components, so it degrades to the pre-Liquid-Glass look rather
than breaking.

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

## What going native bought

- **Real Dynamic Type.** Every size is a semantic text style, so the app follows
  the phone's own text-size, bold-text and contrast settings. The bespoke
  three-step control the web version carried is gone — nothing else on the
  device knew about it.
- **Local notifications** for each hour. No server, nothing leaves the phone.
- **VoiceOver** that reads a prayer as one passage, with the contents disclosure
  announcing its own state.
- **The app icon follows the phone's appearance** — light, dark, tinted.

## Sending an order of prayers

The arrange screen can send the order on it to someone else who has the app,
so that people praying an office together are all on the same one. **Send this
order** opens a new message with a card in it: the app's icon, "Order of
prayers for Morning Prayer", and "Tap to use it in the Prayers app". Tapping
the card on the other phone opens the app, which asks before anything is
replaced, says what would be, and then opens the office.

It is a copy, made once. There is no server and no sync: if the sender changes
the order later, they send it again. *Restore printed order* undoes it, as it
does any arrangement, but does not bring back an arrangement it replaced.

What travels is only references, never the text of a prayer or anything about
the sender. As a link:

    prayers://order?p=pb-morning&o=j3,j1,pb-general.j5&v=2

- `p` is the office's slug.
- `o` is the prayers in order, each a heading's id in `content.json`. One
  borrowed from another page has that page's slug and a full stop in front.
  In slugs and ids, anything but plain letters, digits and hyphens is written
  as `~` and two hex digits for each UTF-8 byte.
- `v` is the version of the form. It is last so that a link cut short is
  refused rather than read as a shorter office.

**Both people need the same build.** Heading ids are numbered down the page, so
on builds with different content the same id can be a different prayer, and
nothing can tell. Prayers the receiver's edition lacks altogether are skipped,
and the confirmation says how many. Build 2612281557 only knows the older form
below, and says this one could not be read. A card needs a build with the
add-on in it on both phones; earlier ones can only use links.

**The card.** Messages only draws one for a web page or for an app with its own
Messages add-on, and there is no website, so the app has an add-on:
`ios/Messages`, bundle id `com.orthoprayers.western.messages`. A card can carry
an http, https or data URL and nothing else (`MSMessage` silently drops any
other) of at most 5,000 characters, so it carries the same order as

    data:,order?t=Morning~20Prayer&p=pb-morning&o=j3,j1,pb-general.j5&v=2

with the office's title, `t`, in front for the add-on to show. The add-on turns
that back into the link and opens the app with it. iOS lets an add-on open its
own app only, and only while the app is on the Home Screen. If the app does not
open by itself, the add-on has an **Open in Prayers** button. Opened from
Messages' own list of apps, it says where orders are sent from.

**When it is a plain link instead.** Where the phone cannot send messages, or
the order is too long for a card, the row opens the share sheet with the link
as text. Links already in people's messages still open the app. Tapping one in
Messages was confirmed on a real phone, with the older form below. Mail and
other apps were not tried, and some do not make links of schemes they do not
know. Before the link it was a file, `Morning Prayer.prayerorder`, but tapping
one in Messages did nothing.

**What the simulator can show.** It cannot send messages from an app, so there
the row always falls back to the link. Its Messages app does run the add-on.

The older form, `prayers://order?d=<base64url of JSON>`, is still accepted
because people have such links in their messages. The app no longer makes it.

`SharedOrder.swift` holds the link, what a card carries, and the limits on what
the app will read; `OrderCard.swift` makes and sends the card;
`IncomingOrder.swift` holds the question and what accepting does.

## TestFlight

Uploads run from GitHub Actions, not from a Mac. Actions → **TestFlight** →
Run workflow. It is manual on purpose: every run consumes a build number and
puts a build in front of testers.

Internal testers (your own team, up to 100) need no review. External testers
require Beta App Review — lighter than App Store review, but still a review.

Already handled in the project:

- `ITSAppUsesNonExemptEncryption: false`, so App Store Connect stops asking
  about export compliance on every upload.
- `PrivacyInfo.xcprivacy` declaring no tracking, no collection, and the one
  required-reason API the app touches (UserDefaults, `CA92.1`).
- A launch screen on the Sanctuary ground, so the first frame is never white.
- The build number is a UTC timestamp, set by the workflow. App Store Connect
  rejects a repeat, and a run number cannot promise to keep increasing across
  workflow renames or re-runs.

### Why signing is done by hand

**This account's App Store Connect API key cannot reach the Developer portal.**
It reads App Store Connect perfectly well — it lists every app on the team —
but all three provisioning endpoints refuse it:

    GET /v1/certificates  -> 403
    GET /v1/bundleIds     -> 403
    GET /v1/profiles      -> 403
    "Unable to find a team with the given Content Provider ID
     '<issuer>' to which you belong."

That is Apple answering a plain HTTPS GET, with no Xcode involved —
`.github/asc_probe.py` is the script that asks, if you want to re-check it
after an account change. Everything Xcode reported during automatic signing was
this error relayed: it could never obtain a distribution identity, so it fell
back to looking for *development* profiles and failed.

The team ID, the role (Admin), the membership and the app record were all
checked and are all fine. The refusal is something about how this key is scoped
to the team, and it is not fixable from the repository.

So the certificate and profile are created in a browser and handed to CI:

| secret | what it is |
|---|---|
| `SIGNING_KEY` | the RSA private key the CSR was made from |
| `SIGNING_PROFILE` | base64 of the `.mobileprovision` |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` | the API key — for *uploading*, which App Store Connect does accept |

There is no `SIGNING_CERT`: the profile already carries the certificate, and
the workflow extracts it from there. One artifact, so a certificate and a
profile cannot be uploaded out of step with each other.

### Renewing, when the certificate expires

Both the certificate and the profile expire **15 November 2027**. The TestFlight
workflow prints the days remaining on every run, warns under 30 days, and fails
outright once past it — so this should not arrive as a surprise upload failure.

Renewing is the same manual round, because the portal still will not issue to
the API key:

```sh
openssl genrsa -out distribution.key 2048
openssl req -new -key distribution.key -out distribution.csr \
  -subj "/CN=OthroPrayers Distribution/C=US"
```

1. developer.apple.com → Certificates → **+** → **Apple Distribution** → upload
   the CSR → download the `.cer`.
2. Profiles → **+** → **App Store Connect** → app ID `com.orthoprayers.western`
   → pick that certificate → download the `.mobileprovision`.
3. Update `SIGNING_KEY` with the new private key, and `SIGNING_PROFILE` with
   `base64 -w0` (or `base64 -i` on macOS) of the new profile.

The CSR deliberately carries no email address: it ends up inside a certificate
committed nowhere, but quoted in logs, and an address there serves no purpose.

### If you do get to a Mac

None of the above applies. Xcode signs with your logged-in Apple ID rather than
the API key, which sidesteps the portal refusal entirely: open
`Prayers.xcodeproj`, **Product › Archive**, **Distribute App**.

The Messages add-on needs its own App ID, `com.orthoprayers.western.messages`,
and its own provisioning profile, as the widgets do. Xcode makes both with
automatic signing; the GitHub workflow, with its one profile, does not.

### The worship recordings

`project.yml` lists `Music` as a source, but **`ios/Music/` is not in this
repository** and neither is `hymns/`: the recordings are other people's
published work and this repo is public. A fresh clone therefore has the
Worship screen's manifest but none of its audio.

To restore them on a machine that has the files, put them in `hymns/` — a
folder of recordings becomes a collection with its own page, a loose file
beside the folders becomes a single — and run:

```sh
python3 export_music.py
```

That normalises the names, reads each duration, stages the audio into
`ios/Music/` where `project.yml` picks it up as a folder reference, and
rewrites `ios/Content/music.json`.

### The app icon

Vector. `assets/icons/app-icon.svg` is the master, with the lettering converted
to outlines so it carries no font dependency and renders identically anywhere.
Nothing is upscaled at any size, which matters on TestFlight: the icon is the
first thing a tester sees and App Store Connect renders it large.

```sh
python3 generate_icons.py --ios
```

That writes the Xcode catalog with all three iOS appearances and copies it into
the project. It also cuts the Messages add-on's icon and the picture on an
order's card from the finished icon; `--messages` does only that, and needs
nothing but Pillow. It still emits a few web favicons alongside them, left over from
the website; they are harmless and uncommitted.

## Still to do

- **Widgets** are in `ios/Widgets`: a home screen tile and a Lock Screen line.
  They have two designs where the app has seven themes, so a console theme
  sets them as Terminal and every other theme as Sanctuary. The app hands that
  across on the App Group `group.com.orthoprayers.western`
  (`SkinStore` in `Skin.swift`), and only when it runs. A tap opens
  `prayers://page/<slug>?at=<unit>`, the prayer and not merely its page. The
  extension needs its own provisioning profile, `com.orthoprayers.western.widgets`.

The Capacitor fallback (`ios/www`, `capacitor.config.json`, `package.json`) is
gone, along with the website it wrapped. This app is the only one now.
