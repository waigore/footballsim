#!/usr/bin/env python3
"""Generate the left-panel icons for the league season.

One white, alpha-only glyph per panel destination, drawn at 4x and reduced, so
`draw_texture_rect(..., tint)` can colour it (gold when active, soft otherwise)
without a second asset. The shared style is a flat sports-broadcast glyph on a
96-unit grid with a 7-unit stroke: no emoji, no engine icon, no photograph.

Run from the repository root:

    python3 tools/ui/make_league_icons.py
"""

from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 96
SS = 4  # supersampling factor
OUT = Path("assets/ui/league")
EXTRA_OUT = Path("assets/icons/league")
ICONS = ("fixtures", "table", "europe", "calendar", "interest", "stats", "system",
         "player_interest", "star")
EXTRA_ICONS = ("conmebol", "pulse", "afc")
WHITE = (255, 255, 255, 255)
CLEAR = (0, 0, 0, 0)


def _canvas() -> Image.Image:
    return Image.new("RGBA", (SIZE * SS, SIZE * SS), (255, 255, 255, 0))


def _draw_fixtures(d: ImageDraw.ImageDraw) -> None:
    """A football: ring, centre pentagon and five seams."""
    s = SS
    cx = cy = 48 * s
    d.ellipse([cx - 32 * s, cy - 32 * s, cx + 32 * s, cy + 32 * s], outline=WHITE, width=7 * s)
    pts = []
    for i in range(5):
        a = -90 + i * 72
        import math

        pts.append((cx + 13 * s * math.cos(math.radians(a)),
                    cy + 13 * s * math.sin(math.radians(a))))
    d.polygon(pts, fill=WHITE)
    for px, py in pts:
        vx, vy = px - cx, py - cy
        n = (vx * vx + vy * vy) ** 0.5 or 1.0
        d.line([px, py, cx + vx / n * 30 * s, cy + vy / n * 30 * s], fill=WHITE, width=5 * s)


def _draw_table(d: ImageDraw.ImageDraw) -> None:
    """A ranked table: three leading places and their rows."""
    s = SS
    d.line([16 * s, 13 * s, 80 * s, 13 * s], fill=WHITE, width=7 * s)
    for i, y in enumerate((30, 50, 70)):
        d.rectangle([16 * s, (y - 5) * s, 26 * s, (y + 5) * s], fill=WHITE)
        d.line([36 * s, y * s, (80 - i * 6) * s, y * s], fill=WHITE, width=7 * s)


def _draw_calendar(d: ImageDraw.ImageDraw) -> None:
    """A month page: frame, top band, two hangers and a dot grid."""
    s = SS
    d.rounded_rectangle([16 * s, 22 * s, 80 * s, 80 * s], radius=8 * s, outline=WHITE, width=7 * s)
    d.line([16 * s, 38 * s, 80 * s, 38 * s], fill=WHITE, width=7 * s)
    d.line([32 * s, 14 * s, 32 * s, 26 * s], fill=WHITE, width=7 * s)
    d.line([64 * s, 14 * s, 64 * s, 26 * s], fill=WHITE, width=7 * s)
    for row in range(2):
        for col in range(3):
            x, y = (32 + col * 16) * s, (52 + row * 16) * s
            d.rectangle([x - 3 * s, y - 3 * s, x + 3 * s, y + 3 * s], fill=WHITE)


def _draw_interest(d: ImageDraw.ImageDraw) -> None:
    """A star: the shortlist mark, matching the yellow names on the sheets."""
    import math

    s = SS
    cx = cy = 48 * s
    pts = []
    for i in range(10):
        a = math.radians(-90 + i * 36)
        r = (32 if i % 2 == 0 else 13) * s
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon(pts, fill=WHITE)


def _draw_star(d: ImageDraw.ImageDraw) -> None:
    """A filled five-point star: the player shortlist toggle."""
    import math

    s = SS
    cx = cy = 48 * s
    pts = []
    for i in range(10):
        a = math.radians(-90 + i * 36)
        r = (34 if i % 2 == 0 else 14) * s
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon(pts, fill=WHITE)


def _draw_player_interest(d: ImageDraw.ImageDraw) -> None:
    """A player bust with a star badge: the watchlist mark for people, not clubs."""
    import math

    s = SS
    cx = 40 * s
    d.ellipse([cx - 12 * s, 16 * s, cx + 12 * s, 40 * s], fill=WHITE)
    d.pieslice([cx - 24 * s, 44 * s, cx + 24 * s, 92 * s], 180, 360, fill=WHITE)
    star_x = 68 * s
    star_y = 68 * s
    pts = []
    for i in range(10):
        a = math.radians(-90 + i * 36)
        r = (16 if i % 2 == 0 else 7) * s
        pts.append((star_x + r * math.cos(a), star_y + r * math.sin(a)))
    d.polygon(pts, fill=WHITE)


def _draw_stats(d: ImageDraw.ImageDraw) -> None:
    """A rising bar chart on its axes."""
    s = SS
    d.line([18 * s, 16 * s, 18 * s, 80 * s], fill=WHITE, width=7 * s)
    d.line([18 * s, 80 * s, 82 * s, 80 * s], fill=WHITE, width=7 * s)
    for i, h in enumerate((18, 32, 46)):
        x = (28 + i * 18) * s
        d.rectangle([x, (78 - h) * s, x + 11 * s, 78 * s], fill=WHITE)


def _draw_system(d: ImageDraw.ImageDraw) -> None:
    """A gear: ring, eight teeth and the hole."""
    import math

    s = SS
    cx = cy = 48 * s
    for i in range(8):
        a = math.radians(i * 45)
        x, y = cx + 30 * s * math.cos(a), cy + 30 * s * math.sin(a)
        d.ellipse([x - 9 * s, y - 9 * s, x + 9 * s, y + 9 * s], fill=WHITE)
    d.ellipse([cx - 26 * s, cy - 26 * s, cx + 26 * s, cy + 26 * s], fill=WHITE)
    d.ellipse([cx - 11 * s, cy - 11 * s, cx + 11 * s, cy + 11 * s], fill=CLEAR)


def _draw_europe(d: ImageDraw.ImageDraw) -> None:
    """A globe: rim, equator and two meridians."""
    s = SS
    cx = cy = 48 * s
    d.ellipse([cx - 32 * s, cy - 32 * s, cx + 32 * s, cy + 32 * s], outline=WHITE, width=7 * s)
    d.line([cx - 32 * s, cy * s, cx + 32 * s, cy * s], fill=WHITE, width=6 * s)
    d.ellipse([cx - 14 * s, cy - 32 * s, cx + 14 * s, cy + 32 * s], outline=WHITE, width=6 * s)
    d.arc([cx - 26 * s, cy - 30 * s, cx + 26 * s, cy + 30 * s], 200, 340, fill=WHITE, width=6 * s)


def _draw_conmebol(d: ImageDraw.ImageDraw) -> None:
    """A trophy cup with a low handle bar, unlike the UEFA globe."""
    s = SS
    cx = 48 * s
    d.rounded_rectangle([cx - 24 * s, 20 * s, cx + 24 * s, 58 * s], radius=10 * s,
                        outline=WHITE, width=7 * s)
    d.rectangle([cx - 8 * s, 58 * s, cx + 8 * s, 68 * s], fill=WHITE)
    d.rectangle([cx - 18 * s, 68 * s, cx + 18 * s, 76 * s], fill=WHITE)
    d.arc([cx - 36 * s, 24 * s, cx - 16 * s, 52 * s], 90, 270, fill=WHITE, width=6 * s)
    d.arc([cx + 16 * s, 24 * s, cx + 36 * s, 52 * s], 270, 90, fill=WHITE, width=6 * s)


def _draw_pulse(d: ImageDraw.ImageDraw) -> None:
    """A heartbeat trace across a baseline: the living-arcs monitor mark."""
    s = SS
    pts = [(14, 52), (30, 52), (38, 30), (48, 74), (58, 44), (66, 52), (82, 52)]
    d.line([(x * s, y * s) for x, y in pts], fill=WHITE, width=7 * s, joint="curve")
    d.rectangle([12 * s, 68 * s, 84 * s, 72 * s], fill=WHITE)


def _draw_afc(d: ImageDraw.ImageDraw) -> None:
    """A sun rising over a horizon: the Asian club competitions mark."""
    s = SS
    cx, cy = 48 * s, 60 * s
    d.pieslice([cx - 24 * s, cy - 24 * s, cx + 24 * s, cy + 24 * s], 180, 360, fill=WHITE)
    d.rectangle([12 * s, 64 * s, 84 * s, 71 * s], fill=WHITE)
    d.rectangle([24 * s, 77 * s, 72 * s, 82 * s], fill=WHITE)
    for x1, y1, x2, y2 in ((48, 14, 48, 28), (20, 26, 29, 36), (76, 26, 67, 36),
                           (10, 48, 20, 50), (86, 48, 76, 50)):
        d.line([x1 * s, y1 * s, x2 * s, y2 * s], fill=WHITE, width=6 * s)


def build(name: str) -> Image.Image:
    im = _canvas()
    d = ImageDraw.Draw(im)
    globals()[f"_draw_{name}"](d)
    return im.resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    EXTRA_OUT.mkdir(parents=True, exist_ok=True)
    for name in ICONS:
        path = OUT / f"{name}.png"
        build(name).save(path)
        print(f"wrote {path}")
    for name in EXTRA_ICONS:
        path = EXTRA_OUT / f"{name}.png"
        build(name).save(path)
        print(f"wrote {path}")


if __name__ == "__main__":
    main()
