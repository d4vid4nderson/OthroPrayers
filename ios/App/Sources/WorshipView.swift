import SwiftUI

/// What there is to hear, as a plain list of it.
///
/// The same restraint as the prayer pages: no artwork, no shelves of album
/// covers. An album is one quiet row that opens onto its own page of tracks;
/// a single recording sits here in full. The only lit thing on either screen
/// is whatever is sounding.
struct WorshipView: View {
    @EnvironmentObject private var player: Player
    @Environment(\.skin) private var skin

    private let albums = Chant.albums
    private let singles = Chant.singles

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if skin.isTerminal { PromptLine(text: "Worship") }
                if !albums.isEmpty {
                    shelf("Collections") {
                        VStack(spacing: 0) {
                            ForEach(albums) { album in
                                NavigationLink(value: album) { row(album) }
                                    .buttonStyle(.plain)
                                if album.id != albums.last?.id {
                                    Divider().padding(.leading, skin.isTerminal ? 0 : 18)
                                }
                            }
                        }
                        .panel()
                    }
                }

                if !singles.isEmpty {
                    shelf("Recordings") { TrackList(tracks: singles) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(skin.ground)
        .rootTitle("Worship")
        .navigationDestination(for: Album.self) { AlbumView(album: $0) }
        .nowPlayingBar()
    }

    private func shelf<Content: View>(_ label: String,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MicroLabel(text: label).padding(.bottom, 10)
            content()
        }
    }

    /// An album's row. It carries the waveform while one of its own tracks is
    /// sounding, so the reader can find their way back to it from here.
    private func row(_ album: Album) -> some View {
        let sounding = player.current.map { album.tracks.contains($0) } ?? false
        return HStack(spacing: 14) {
            ZStack {
                if sounding {
                    Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(skin.accent)
                        .symbolEffect(.variableColor, isActive: player.isPlaying)
                } else if skin.isTerminal {
                    // A console does not own a music-note glyph. It owns
                    // brackets, and a collection nobody is playing is an empty
                    // pair of them. `fixedSize` because three monospaced
                    // characters do not fit the slot a single dot was given,
                    // and without it the brackets wrap one above the other.
                    Text("[ ]")
                        .font(Typeface.label(.caption2))
                        .foregroundStyle(skin.faint)
                        .fixedSize()
                } else {
                    Image(systemName: "music.note.list")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(width: skin.isTerminal ? 26 : 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(album.name)
                    .font(Typeface.display(.body))
                    .foregroundStyle(sounding ? skin.accent : skin.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(album.summary)
                    .font(Typeface.label(.caption))
                    .foregroundStyle(skin.dim)
            }

            Spacer(minLength: 10)

            if skin.isTerminal {
                Text(">").font(Typeface.label(.footnote)).foregroundStyle(skin.accent)
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, skin.isTerminal ? 2 : 18)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(album.name), \(album.summary)")
        .accessibilityHint("Opens the collection")
    }
}

/// One album's page: the whole of it, in the order it is sung.
struct AlbumView: View {
    let album: Album
    @Environment(\.skin) private var skin

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Masthead(title: album.name, note: album.summary)
                TrackList(tracks: album.tracks)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(skin.ground)
        // The name is set as a masthead rather than left to the navigation bar,
        // which truncates anything as long as a monastery's. The bar keeps it
        // too, inline, for where the reader is once the masthead scrolls away.
        .pageTitle(album.name)
        .navigationBarTitleDisplayMode(.inline)
        .nowPlayingBar()
    }

}

/// A list of recordings. Tapping one plays it with the rest of the list behind
/// it, so a collection runs on to its end and the singles run on through each
/// other — never across the two.
struct TrackList: View {
    let tracks: [Track]
    @EnvironmentObject private var player: Player
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(spacing: 0) {
            ForEach(tracks) { track in
                Button {
                    player.tap(track, queue: tracks)
                } label: {
                    row(track)
                }
                .buttonStyle(.plain)
                if track.id != tracks.last?.id {
                    Divider().padding(.leading, skin.isTerminal ? 0 : 18)
                }
            }
        }
        .panel()
    }

    private func row(_ track: Track) -> some View {
        let sounding = player.current == track
        return HStack(spacing: 14) {
            ZStack {
                if sounding {
                    Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(skin.accent)
                        .symbolEffect(.variableColor, isActive: player.isPlaying)
                } else if skin.isTerminal {
                    Rectangle().fill(skin.faint).frame(width: 6, height: 6)
                } else {
                    Circle().fill(.tertiary).frame(width: 7, height: 7)
                }
            }
            .frame(width: 18)

            Text(track.title)
                .font(Typeface.display(.body))
                .foregroundStyle(sounding ? skin.accent : skin.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 10)

            Text(track.length)
                .font(Typeface.label(.caption).monospacedDigit())
                .foregroundStyle(skin.dim)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, skin.isTerminal ? 2 : 18)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(track.title), \(track.length)")
        .accessibilityHint(sounding && player.isPlaying ? "Pauses" : "Plays")
    }
}

extension View {
    /// The sounding bar, on every screen of the worship tab — it must not
    /// vanish just because the reader stepped into a collection.
    func nowPlayingBar() -> some View { modifier(NowPlayingBar()) }
}

private struct NowPlayingBar: ViewModifier {
    @EnvironmentObject private var player: Player

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if player.current != nil { NowPlaying() }
        }
    }
}

/// How far through the track we are.
///
/// Sanctuary uses the system's own bar, because the system draws it well.
/// Terminal draws the two rectangles itself: `ProgressView` is a rounded
/// capsule with a soft track, and a rounded capsule is exactly what the
/// console skin exists to not have.
private struct Meter: View {
    let value: Double
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.isTerminal {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(skin.faint)
                    Rectangle()
                        .fill(skin.accent)
                        .frame(width: geometry.size.width * min(max(value, 0), 1))
                }
            }
            .frame(height: 2)
            .accessibilityHidden(true)
        } else {
            ProgressView(value: value)
                .progressViewStyle(.linear)
                .tint(skin.accent)
                .scaleEffect(x: 1, y: 0.6, anchor: .center)
        }
    }
}

/// The bar that sits above the tab bar while something is sounding.
private struct NowPlaying: View {
    @EnvironmentObject private var player: Player
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(spacing: 0) {
            Meter(value: player.progress)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(player.current?.title ?? "")
                        .font(Typeface.display(.subheadline))
                        .lineLimit(1)
                    if let source = player.current?.source {
                        MicroLabel(text: source)
                    }
                }

                Spacer(minLength: 8)

                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.body)
                }
                .accessibilityLabel("Next")
            }
            .tint(skin.accent)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .modifier(NowPlayingSurface())
        .padding(.horizontal, skin.isTerminal ? 0 : 12)
        .padding(.bottom, skin.isTerminal ? 0 : 6)
    }
}

/// What the sounding bar sits on.
///
/// Sanctuary floats it: a tinted glass pill above the tab bar. Terminal pins
/// it to the full width with a rule over it, which is where a status line
/// belongs — a floating rounded panel is the one shape a console never draws.
private struct NowPlayingSurface: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.isTerminal {
            VStack(spacing: 0) {
                Rule()
                content.background(skin.ground)
            }
        } else {
            content.glassEffect(.regular.tint(skin.accent.opacity(0.12)),
                                in: .rect(cornerRadius: skin.corner))
        }
    }
}
