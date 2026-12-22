#!/usr/bin/env python3
"""Draw a legend panel directly onto the rendered PNG.

Mapnik has no built-in legend renderer, and this pipeline doesn't have a
templating/compositing tool beyond what's already installed (python3-pil,
added alongside this script) — so this just opens the finished render and
draws swatches + labels onto a corner with Pillow, in place.

Covers this fork's own additions (rail, bike infra/routes, bus routes,
public land, contours) — not an exhaustive symbol reference for every
upstream layer; water/forest/buildings were deliberately dropped as too
generic to be worth a legend row.
"""
import argparse
import math
import os
import tempfile

from PIL import Image, ImageDraw, ImageFont

# Default Pillow-managed limit is a defense against untrusted decompression
# bombs; our own render at --width 16000 --height 19350 (see README) is
# ~309 megapixels, comfortably past the point where Pillow would otherwise
# raise instead of warn. It's our own file, so disable the check outright.
Image.MAX_IMAGE_PIXELS = None

EARTH_RADIUS = 6378137.0  # must match 07_render.py
FONT_DIR = "/usr/share/fonts/truetype/dejavu"
SYMBOL_DIR = "/opt/OpenTopoMap/mapnik/symbols-otm"

# (label, swatch kind, color, extra)
# swatch kind: "line" (solid stroke), "dotted" (small evenly-spaced dots —
# bike-routes.xml is actually dashed, but at swatch size a dashed pattern
# and a dotted one are hard to tell apart, and "dotted" is what's called
# for), "symbol" (an SVG icon from symbols-otm, rasterized through mapnik so
# the legend uses the exact same asset the map does — `extra` is the
# filename), or "land" (colored outline + a lighter tint of the same color for
# the fill, matching how public land actually renders: a border drawn at
# full stroke-opacity plus a wash-thin fill — see areas.xml/
# public-lands-border.xml — rather than a flat, fully-saturated block).
# Colors match inc/entities.xml.inc and the relevant styles-otm/*.xml —
# kept in sync by hand, not computed from the XML, so re-check both if a
# color changes.
ENTRIES = [
    ("Passenger Rail", "line", "#e31a1c", 5),
    ("Bike Infrastructure — Dedicated", "line", "#0e4d0e", 4),
    ("Bike Infrastructure — Shared", "line", "#5a9c3a", 4),
    ("Signed Bike Route", "dotted", "#8e44ad", 3),
    ("Bus Route", "line", "#ff7f00", 4),
    ("Federal Land", "land", "#8b5a2b", None),
    ("Regional Land", "land", "#4a7c1f", None),
    ("Local Land", "land", "#5b8a6b", None),
    ("Contour Line — 10 Meter Interval", "line", "#c45700", 2),
    # Secure bike parking. The `color` here is documentation only — the icon
    # is rasterized from the SVG, which carries its own fill — but it is
    # kept accurate so a mismatch is visible when editing.
    ("Secure Bike Parking — BikeLink Locker", "symbol", "#d98c00", "bicycle_parking_bikelink.svg"),
    ("Secure Bike Parking — Bike Hub", "symbol", "#2f7d32", "bicycle_parking_bikehub.svg"),
    ("Secure Bike Parking — Bike Hub Valet", "symbol", "#1565c0", "bicycle_parking_bikehub_valet.svg"),
    ("Secure Bike Parking — Other", "symbol", "#707070", "bicycle_parking_secure.svg"),
]


def render_svg_symbol(filename, target_px):
    """Rasterize a symbols-otm SVG to an RGBA PIL image ~target_px tall.

    Pillow cannot rasterize SVG and the image has no rsvg/inkscape/ImageMagick,
    but it does have python3-mapnik, and mapnik renders SVG PointSymbolizers
    (that is why these icons are SVG in the first place — see
    symbols-otm/bicycle_parking_bikelink.svg). Going through mapnik means the
    legend is rasterizing the *same file* the map draws, so the two cannot
    drift in shape or color the way a hand-maintained legend bitmap would.

    Returns None if anything goes wrong, so a legend is still produced (minus
    that swatch) rather than failing the whole render at the last step.
    """
    try:
        import mapnik
    except ImportError:
        return None

    path = os.path.join(SYMBOL_DIR, filename)
    if not os.path.exists(path):
        return None

    # The icons are authored at 14x14; scale up to the requested row height.
    scale = max(1.0, target_px / 14.0)
    canvas = int(14 * scale) + 8
    xml = (
        '<Map background-color="rgba(0,0,0,0)" srs="+proj=latlong">'
        '<Style name="s"><Rule><PointSymbolizer file="%s" transform="scale(%s)"'
        ' allow-overlap="true"/></Rule></Style>'
        '<Layer name="l" srs="+proj=latlong"><StyleName>s</StyleName><Datasource>'
        '<Parameter name="type">csv</Parameter>'
        '<Parameter name="inline">x,y\n0,0</Parameter>'
        '</Datasource></Layer></Map>'
    ) % (path, scale)

    tmp = None
    try:
        with tempfile.NamedTemporaryFile("w", suffix=".xml", delete=False) as fh:
            fh.write(xml)
            tmp = fh.name
        m = mapnik.Map(canvas, canvas)
        mapnik.load_map(m, tmp)
        m.zoom_to_box(mapnik.Box2d(-1, -1, 1, 1))
        img = mapnik.Image(canvas, canvas)
        mapnik.render(m, img)
        return Image.frombytes("RGBA", (canvas, canvas), img.tostring()).copy()
    except Exception:
        return None
    finally:
        if tmp and os.path.exists(tmp):
            os.unlink(tmp)


def ground_metres_per_pixel(west, south, east, north, width_px):
    """True ground metres per pixel at the map's centre latitude.

    The render is spherical Mercator, where a pixel covers *more* ground the
    closer you get to the equator -- so the mercator-metre width of the bbox
    divided by the pixel width is NOT a ground distance and would overstate a
    scale bar by 1/cos(lat), about 26% at this latitude. Multiplying by
    cos(centre latitude) converts it. The residual error across one of these
    maps (cos varies over its ~0.4 degree height) is well under a percent,
    which is finer than a printed scale bar can be read.
    """
    merc_west = math.radians(west) * EARTH_RADIUS
    merc_east = math.radians(east) * EARTH_RADIUS
    merc_per_px = (merc_east - merc_west) / width_px
    return merc_per_px * math.cos(math.radians((south + north) / 2.0))


def nice_distance(max_metres):
    """Largest 1/2/5 x 10^n metre value that fits in max_metres."""
    if max_metres <= 0:
        return 1000
    exp = math.floor(math.log10(max_metres))
    for mult in (5, 2, 1):
        candidate = mult * (10 ** exp)
        if candidate <= max_metres:
            return int(candidate)
    return int(10 ** exp)


def format_distance(metres):
    if metres >= 1000:
        km = metres / 1000.0
        return ("%g km" % km)
    return "%d m" % metres


def blend_with_white(hex_color, alpha):
    r, g, b = (int(hex_color[i:i + 2], 16) for i in (1, 3, 5))
    return tuple(int(255 * (1 - alpha) + c * alpha) for c in (r, g, b))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--image", default="/opt/output/peninsula.png")
    parser.add_argument("--corner", default="bottom-left",
                         choices=["bottom-left", "bottom-right", "top-left", "top-right"])
    parser.add_argument("--margin", type=int, default=150)
    # Needed only for the scale bar. Without all four the panel still renders,
    # just without a scale bar, so an old-style call keeps working.
    parser.add_argument("--bbox-west", type=float)
    parser.add_argument("--bbox-south", type=float)
    parser.add_argument("--bbox-east", type=float)
    parser.add_argument("--bbox-north", type=float)
    parser.add_argument("--scale", type=float, default=1.0,
                         help="multiply all panel/font/swatch sizes (tune for --width/--height renders other than the default)")
    args = parser.parse_args()

    s = args.scale
    title_size = int(34 * s)
    entry_size = int(24 * s)
    row_h = int(56 * s)
    pad = int(36 * s)
    swatch_w = int(70 * s)
    swatch_gap = int(20 * s)

    title_font = ImageFont.truetype(f"{FONT_DIR}/DejaVuSans-Bold.ttf", title_size)
    entry_font = ImageFont.truetype(f"{FONT_DIR}/DejaVuSans.ttf", entry_size)

    im = Image.open(args.image).convert("RGB")
    draw = ImageDraw.Draw(im)

    title = "Legend"
    title_h = draw.textbbox((0, 0), title, font=title_font)[3]
    # The scale bar lives INSIDE the legend panel, below the entries, rather
    # than floating separately in a corner: one box can't collide with the
    # other, and it needs no second placement decision per map.
    have_bbox = None not in (args.bbox_west, args.bbox_south, args.bbox_east, args.bbox_north)
    bar_block_h = int(row_h * 2.3) if have_bbox else 0

    # Bar length is sized off the *image*, not the panel: at 300 DPI a bar
    # scaled to the panel came out ~0.8in, too short to measure against. ~5.5%
    # of image width lands near 1.7in on both maps. The panel is then widened
    # to fit it if needed, rather than the bar being clipped to the panel.
    mpp = bar_m = bar_px = None
    if have_bbox:
        mpp = ground_metres_per_pixel(
            args.bbox_west, args.bbox_south, args.bbox_east, args.bbox_north, im.width)
        bar_m = nice_distance(im.width * 0.055 * mpp)
        bar_px = int(round(bar_m / mpp))

    panel_h = pad * 2 + title_h + int(10 * s) + row_h * len(ENTRIES) + bar_block_h
    text_w = max(draw.textbbox((0, 0), label, font=entry_font)[2] for label, *_ in ENTRIES)
    panel_w = pad * 2 + swatch_w + swatch_gap + text_w
    if bar_px is not None:
        panel_w = max(panel_w, pad * 2 + bar_px)

    if args.corner.endswith("left"):
        x0 = args.margin
    else:
        x0 = im.width - args.margin - panel_w
    if args.corner.startswith("bottom"):
        y0 = im.height - args.margin - panel_h
    else:
        y0 = args.margin

    draw.rectangle([x0, y0, x0 + panel_w, y0 + panel_h], fill="white", outline="black", width=max(2, int(2 * s)))

    tx, ty = x0 + pad, y0 + pad
    draw.text((tx, ty), title, font=title_font, fill="black")
    ty += title_h + int(10 * s)

    for label, kind, color, extra in ENTRIES:
        cy = ty + row_h // 2
        sx0 = x0 + pad
        sx1 = sx0 + swatch_w
        if kind == "line":
            draw.line([(sx0, cy), (sx1, cy)], fill=color, width=extra)
        elif kind == "symbol":
            icon = render_svg_symbol(extra, int(row_h * 0.62))
            if icon is not None:
                # Centered in the swatch column, same as the other kinds.
                px = sx0 + (swatch_w - icon.width) // 2
                py = cy - icon.height // 2
                im.paste(icon, (px, py), icon)
        elif kind == "dotted":
            dot_r = max(1, extra // 2 + 1)
            step = dot_r * 5
            x = sx0
            while x <= sx1:
                draw.ellipse([x - dot_r, cy - dot_r, x + dot_r, cy + dot_r], fill=color)
                x += step
        else:  # "land": outline in the full-saturation color, fill a light tint of it
            sh = int(row_h * 0.55)
            box = [sx0, cy - sh // 2, sx1, cy + sh // 2]
            draw.rectangle(box, fill=blend_with_white(color, 0.22), outline=color, width=max(3, int(3 * s)))
        lx = sx1 + swatch_gap
        lh = draw.textbbox((0, 0), label, font=entry_font)[3]
        draw.text((lx, cy - lh // 2), label, font=entry_font, fill="black")
        ty += row_h

    scale_note = ""
    if have_bbox:
        bar_h = max(6, int(14 * s))
        bx0 = x0 + pad
        by = ty + int(row_h * 0.45)

        # Alternating black/white halves, the usual topo convention, with an
        # outline so the white half reads against the white panel.
        half = bar_px // 2
        draw.rectangle([bx0, by, bx0 + half, by + bar_h], fill="black")
        draw.rectangle([bx0 + half, by, bx0 + bar_px, by + bar_h], fill="white")
        draw.rectangle([bx0, by, bx0 + bar_px, by + bar_h], outline="black",
                       width=max(2, int(2 * s)))

        for frac in (0.0, 0.5, 1.0):
            lab = format_distance(int(bar_m * frac)) if frac else "0"
            lw_ = draw.textbbox((0, 0), lab, font=entry_font)[2]
            lx_ = bx0 + int(bar_px * frac) - lw_ // 2
            lx_ = max(x0 + int(4 * s), min(lx_, x0 + panel_w - lw_ - int(4 * s)))
            draw.text((lx_, by + bar_h + int(6 * s)), lab, font=entry_font, fill="black")

        # Scale ratio, for anyone measuring off the printed sheet with a ruler.
        # 1 px at 300 DPI is 1/300 in = 0.0000847 m, so the printed ratio is
        # metres-per-pixel / that. Stated as 300 DPI explicitly because it is
        # only true if the file is actually printed at the size README quotes.
        ratio = int(round(mpp / (0.0254 / 300.0)))
        note = "1:%s at 300 DPI" % format(ratio, ",")
        draw.text((bx0, by + bar_h + int(6 * s) + int(entry_size * 1.35)),
                  note, font=entry_font, fill="black")
        scale_note = ", scale bar %s (%s)" % (format_distance(bar_m), note)

    im.save(args.image)
    print(f"wrote legend onto {args.image} ({panel_w}x{panel_h}px panel at {args.corner}){scale_note}")


if __name__ == "__main__":
    main()
