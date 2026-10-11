#!/usr/bin/env python3
"""Draws the Terminal theme's app icon, light, dark and tinted.

    >/
    Prayers

The app carries two finished designs, and the home screen is where the choice
between them is least deniable: a book that opens as a console should not be
reached through a gold medallion. So Terminal brings its own icon, and iOS
swaps to it the moment the theme changes.

The mark is the same one Terminal Weather wears, which is the point — these
are two apps built from one idea about what a screen is for, and the prompt is
the part of that idea that fits in a rounded square. Set in JetBrains Mono
SemiBold, vendored under its open font licence. It is deliberately not the
family the app itself uses: SF Mono is the system face and reads as *system*,
where JetBrains Mono reads as an editor, and at icon size that difference is
most of the joke.

The backgrounds are iOS's own, not black and white. A pure #000 tile is the
one thing that cannot sit on a dark home screen without looking like a hole,
so the dark icon runs systemGray5 to systemBackground and the light one runs
systemBackground to systemGray5 — the same two steps the system uses for an
elevated surface, in the same order the light tile uses them.

    python3 generate_terminal_icon.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

SIZE = 1024
SS = 2  # Supersample, then downsample. The glyphs are the only curves here.
W = SIZE * SS

# iOS semantic colours, light and dark.
SYSTEM_BACKGROUND = ((255, 255, 255), (0, 0, 0))
SYSTEM_GRAY_5 = ((229, 229, 234), (44, 44, 46))
LABEL = ((0, 0, 0, 255), (255, 255, 255, 255))

LINES = [">/", "Prayers"]
# Eight columns, not seven.
#
# Fitting the type to the longest line here would set "Prayers" one step
# larger than "Terminal" is set on the weather icon, and two icons from the
# same hand with the same mark and different type sizes look like a mistake
# rather than a pair. The grid is the shared thing, so the column count is
# shared and this tile simply leaves its eighth column empty — which is what
# a terminal does with a word that does not fill the line.
COLUMNS = 8

# The text starts 9.5% in and the lines step 18.8% apart, both measured off
# the weather icon so the two sit together on a home screen. What is not
# inherited is the top margin: that icon has three lines and this one has two,
# so a shared constant would leave this tile sagging. The block is placed by
# its optical centre instead, lifted a little above the true one — type
# centred by arithmetic always looks low.
TEXT_LEFT = int(0.095 * W)
LINE_STEP = int(0.188 * W)
OPTICAL_LIFT = 0.035

FONT_PATHS = [
    Path(__file__).parent / "fonts" / "JetBrainsMono-SemiBold.ttf",
    Path("/System/Library/Fonts/SFNSMono.ttf"),
    Path("/System/Library/Fonts/Menlo.ttc"),
]
ICONS = Path("ios/App/Resources/Assets.xcassets/AppIcon-Terminal.appiconset")

CONTENTS = """{
  "images" : [
    {
      "filename" : "AppIcon-Terminal-1024.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        { "appearance" : "luminosity", "value" : "dark" }
      ],
      "filename" : "AppIcon-Terminal-1024-dark.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        { "appearance" : "luminosity", "value" : "tinted" }
      ],
      "filename" : "AppIcon-Terminal-1024-tinted.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
"""


def load_font(size: int) -> ImageFont.FreeTypeFont:
    for path in FONT_PATHS:
        try:
            font = ImageFont.truetype(str(path), size)
        except OSError:
            continue
        try:
            # Only the system face is variable; JetBrains Mono ships SemiBold
            # as its own file and raises here, which is the right answer.
            font.set_variation_by_name("Semibold")
        except (OSError, AttributeError, ValueError):
            pass
        return font
    raise SystemExit("no monospaced font found")


def fitted_font() -> ImageFont.FreeTypeFont:
    """Grows the type until the longest line fills the usable width."""
    target = W - 2 * TEXT_LEFT
    size = 10
    while load_font(size + 2).getlength("M" * COLUMNS) <= target:
        size += 2
    return load_font(size)


def gradient(top: tuple[int, int, int],
             bottom: tuple[int, int, int]) -> Image.Image:
    """Vertical, and gentle. The tile should read as lit from above, not as a
    gradient someone applied to it."""
    image = Image.new("RGB", (W, W))
    draw = ImageDraw.Draw(image)
    for y in range(W):
        position = y / (W - 1)
        draw.line(
            [(0, y), (W, y)],
            fill=tuple(round(a + (b - a) * position)
                       for a, b in zip(top, bottom)))
    return image


def draw_icon(background: Image.Image, ink: tuple[int, int, int, int],
              font: ImageFont.FreeTypeFont) -> Image.Image:
    draw = ImageDraw.Draw(background)
    # `getbbox` is relative to the drawing origin, so one call on a capital
    # gives the distance down to the cap. Hanging the text from its cap rather
    # than from the font's ascender is what puts the ink where the margin says
    # it is — the ascender carries internal leading that the eye does not see.
    cap_top = font.getbbox("T")[1]
    cap_height = font.getbbox("T")[3] - cap_top
    block = LINE_STEP * (len(LINES) - 1) + cap_height
    top = (W - block) / 2 - OPTICAL_LIFT * W
    for index, line in enumerate(LINES):
        draw.text((TEXT_LEFT, top - cap_top + index * LINE_STEP),
                  line, font=font, fill=ink)
    return background


def main() -> None:
    font = fitted_font()
    ICONS.mkdir(parents=True, exist_ok=True)
    (ICONS / "Contents.json").write_text(CONTENTS)

    for name, appearance in [("AppIcon-Terminal-1024", 0),
                             ("AppIcon-Terminal-1024-dark", 1)]:
        tile = gradient(
            SYSTEM_BACKGROUND[appearance] if appearance == 0
            else SYSTEM_GRAY_5[appearance],
            SYSTEM_GRAY_5[appearance] if appearance == 0
            else SYSTEM_BACKGROUND[appearance])
        icon = draw_icon(tile, LABEL[appearance], font)
        icon.resize((SIZE, SIZE), Image.LANCZOS).save(ICONS / f"{name}.png")
        print(f"wrote {name}.png")

    # Tinted: the system supplies the colour, so this one is only a mask —
    # flat black, white ink, no gradient to be tinted into a smear.
    tinted = draw_icon(Image.new("RGB", (W, W), (0, 0, 0)),
                       (255, 255, 255, 255), font)
    tinted.resize((SIZE, SIZE), Image.LANCZOS).save(
        ICONS / "AppIcon-Terminal-1024-tinted.png")
    print("wrote AppIcon-Terminal-1024-tinted.png")


if __name__ == "__main__":
    main()
