#!/usr/bin/env python3
"""Generate Salman.ttf TrueType Persian font from assets/letters/*.svg.

Usage:
    python tools/generate_font.py
    python tools/generate_font.py --svg-dir assets/letters --output assets/fonts/Salman.ttf

Requirements:
    pip install fonttools
"""

import argparse
import math
import os
import re
import xml.etree.ElementTree as ET

from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib.tables._g_l_y_f import flagOverlapSimple

# ---------------------------------------------------------------------------
# Font Metrics (mapped from 400x400 SVG grid with writing baseline at y=270)
# ---------------------------------------------------------------------------
UPM = 1000
SVG_BASELINE_Y = 270.0
SCALE = 3.4  # 18px SVG stroke -> ~61 font units; Alef top (y=81) -> ~643; descender (y=372) -> ~-347
ASCENT = 800
DESCENT = -380
SIDEBEARING = 48  # horizontal padding on non-connecting edges (font units)

# Letter definitions: (id, base_unicode, alias_unicodes, supported_positions)
# Note: Alef's `alef_initial.svg` is Alef with Madda (آ, U+0622), which is right-joining only.
PERSIAN_LETTERS = [
    ("alef", 0x0627, [], ["isolated", "final"]),
    ("be", 0x0628, [], ["isolated", "initial", "medial", "final"]),
    ("pe", 0x067E, [], ["isolated", "initial", "medial", "final"]),
    ("te", 0x062A, [], ["isolated", "initial", "medial", "final"]),
    ("se", 0x062B, [], ["isolated", "initial", "medial", "final"]),
    ("jim", 0x062C, [], ["isolated", "initial", "medial", "final"]),
    ("che", 0x0686, [], ["isolated", "initial", "medial", "final"]),
    ("he_jimi", 0x062D, [], ["isolated", "initial", "medial", "final"]),
    ("khe", 0x062E, [], ["isolated", "initial", "medial", "final"]),
    ("dal", 0x062F, [], ["isolated", "final"]),
    ("zal", 0x0630, [], ["isolated", "final"]),
    ("re", 0x0631, [], ["isolated", "final"]),
    ("ze", 0x0632, [], ["isolated", "final"]),
    ("zhe", 0x0698, [], ["isolated", "final"]),
    ("sin", 0x0633, [], ["isolated", "initial", "medial", "final"]),
    ("shin", 0x0634, [], ["isolated", "initial", "medial", "final"]),
    ("sad", 0x0635, [], ["isolated", "initial", "medial", "final"]),
    ("zad", 0x0636, [], ["isolated", "initial", "medial", "final"]),
    ("ta", 0x0637, [], ["isolated", "initial", "medial", "final"]),
    ("za", 0x0638, [], ["isolated", "initial", "medial", "final"]),
    ("eyn", 0x0639, [], ["isolated", "initial", "medial", "final"]),
    ("gheyn", 0x063A, [], ["isolated", "initial", "medial", "final"]),
    ("fe", 0x0641, [], ["isolated", "initial", "medial", "final"]),
    ("qaf", 0x0642, [], ["isolated", "initial", "medial", "final"]),
    ("kaf", 0x06A9, [0x0643], ["isolated", "initial", "medial", "final"]),
    ("gaf", 0x06AF, [], ["isolated", "initial", "medial", "final"]),
    ("lam", 0x0644, [], ["isolated", "initial", "medial", "final"]),
    ("mim", 0x0645, [], ["isolated", "initial", "medial", "final"]),
    ("nun", 0x0646, [], ["isolated", "initial", "medial", "final"]),
    ("vav", 0x0648, [], ["isolated", "final"]),
    ("he", 0x0647, [0x06C1], ["isolated", "initial", "medial", "final"]),
    ("ye", 0x06CC, [0x064A, 0x0649], ["isolated", "initial", "medial", "final"]),
]


# ---------------------------------------------------------------------------
# SVG Path Sampling & Clean Stroke-to-Outline Expansion
# ---------------------------------------------------------------------------
def sample_svg_path(d, step_px=3.0):
    """Parse an SVG path d string (M, L, Q, C) into a list of sampled polylines."""
    tokens = re.findall(r"[MLQCZmlqcz]|-?\d+(?:\.\d+)?", d)
    subpaths = []
    cur = []
    cx = cy = 0.0
    sx = sy = 0.0
    i = 0
    cmd = None

    while i < len(tokens):
        t = tokens[i]
        if t in ("M", "L", "Q", "C", "Z", "m", "l", "q", "c", "z"):
            cmd = t
            i += 1
        if cmd == "M":
            if cur:
                subpaths.append(cur)
            cx, cy = float(tokens[i]), float(tokens[i + 1])
            sx, sy = cx, cy
            i += 2
            cur = [(cx, cy)]
            cmd = "L"
        elif cmd == "L":
            nx, ny = float(tokens[i]), float(tokens[i + 1])
            i += 2
            dist = math.hypot(nx - cx, ny - cy)
            steps = max(1, int(math.ceil(dist / step_px)))
            for s in range(1, steps + 1):
                u = s / steps
                cur.append((cx + (nx - cx) * u, cy + (ny - cy) * u))
            cx, cy = nx, ny
        elif cmd == "Q":
            x1, y1, x2, y2 = map(float, tokens[i : i + 4])
            i += 4
            approx = math.hypot(x1 - cx, y1 - cy) + math.hypot(x2 - x1, y2 - y1)
            steps = max(8, int(math.ceil(approx / step_px)))
            for s in range(1, steps + 1):
                u = s / steps
                om = 1.0 - u
                px = om * om * cx + 2.0 * om * u * x1 + u * u * x2
                py = om * om * cy + 2.0 * om * u * y1 + u * u * y2
                cur.append((px, py))
            cx, cy = x2, y2
        elif cmd == "C":
            x1, y1, x2, y2, x3, y3 = map(float, tokens[i : i + 6])
            i += 6
            approx = (
                math.hypot(x1 - cx, y1 - cy)
                + math.hypot(x2 - x1, y2 - y1)
                + math.hypot(x3 - x2, y3 - y2)
            )
            steps = max(12, int(math.ceil(approx / step_px)))
            for s in range(1, steps + 1):
                u = s / steps
                om = 1.0 - u
                px = (
                    om**3 * cx
                    + 3.0 * om**2 * u * x1
                    + 3.0 * om * u**2 * x2
                    + u**3 * x3
                )
                py = (
                    om**3 * cy
                    + 3.0 * om**2 * u * y1
                    + 3.0 * om * u**2 * y2
                    + u**3 * y3
                )
                cur.append((px, py))
            cx, cy = x3, y3
        elif cmd in ("Z", "z"):
            if cur and math.hypot(sx - cx, sy - cy) > 1e-4:
                cur.append((sx, sy))
            cx, cy = sx, sy
        else:
            raise ValueError(f"Unsupported SVG path command: {cmd}")

    if cur:
        subpaths.append(cur)
    return subpaths


def dedupe_points(pts, min_dist=0.4):
    if not pts:
        return []
    out = [pts[0]]
    for p in pts[1:]:
        if math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) >= min_dist:
            out.append(p)
    return out


def split_at_sharp_turns(pts, radius, max_angle_deg=24.0):
    """Split polyline at corners, reversals, or bends tighter than 1.25 * radius.

    Each resulting piece is guaranteed smooth enough that offsetting by `radius`
    produces a clean, non-self-intersecting ribbon with zero swallowtail holes.
    """
    pts = dedupe_points(pts, min_dist=0.5)
    if len(pts) <= 2:
        return [pts]

    max_angle = math.radians(max_angle_deg)
    pieces = []
    cur = [pts[0], pts[1]]

    for idx in range(1, len(pts) - 1):
        p0, p1, p2 = pts[idx - 1], pts[idx], pts[idx + 1]
        v1x, v1y = p1[0] - p0[0], p1[1] - p0[1]
        v2x, v2y = p2[0] - p1[0], p2[1] - p1[1]
        l1 = math.hypot(v1x, v1y)
        l2 = math.hypot(v2x, v2y)
        if l1 < 1e-6 or l2 < 1e-6:
            continue
        dot = max(-1.0, min(1.0, (v1x * v2x + v1y * v2y) / (l1 * l2)))
        angle = math.acos(dot)

        # Estimate local radius of curvature: R ~= avg_len / angle
        local_r = (0.5 * (l1 + l2)) / angle if angle > 1e-4 else 1e9
        if angle > max_angle or local_r < radius * 1.35:
            pieces.append(cur)
            cur = [p1, p2]
        else:
            cur.append(p2)

    if len(cur) >= 2:
        pieces.append(cur)
    return pieces


def signed_area(contour):
    """Positive area => CCW in standard math/font coords (y up); negative => CW."""
    area = 0.0
    n = len(contour)
    for i in range(n):
        x1, y1 = contour[i]
        x2, y2 = contour[(i + 1) % n]
        area += x1 * y2 - x2 * y1
    return 0.5 * area


def ensure_cw_font_space(contour):
    """TrueType outer filled contours must be clockwise (negative signed area in y-up coords)."""
    if signed_area(contour) > 0:
        return list(reversed(contour))
    return contour


def ribbon_to_contour(pts, radius, cap_steps=10):
    """Expand a smooth non-folding polyline (in y-up font coords) into one CW closed outline."""
    pts = dedupe_points(pts, min_dist=0.5)
    if len(pts) == 1:
        return circle_to_contour(pts[0][0], pts[0][1], radius, steps=20)

    n = len(pts)
    # Unit tangents per vertex
    tangents = []
    for i in range(n):
        if i == 0:
            dx, dy = pts[1][0] - pts[0][0], pts[1][1] - pts[0][1]
        elif i == n - 1:
            dx, dy = pts[-1][0] - pts[-2][0], pts[-1][1] - pts[-2][1]
        else:
            d1x, d1y = pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]
            d2x, d2y = pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]
            l1 = math.hypot(d1x, d1y) or 1.0
            l2 = math.hypot(d2x, d2y) or 1.0
            dx, dy = d1x / l1 + d2x / l2, d1y / l1 + d2y / l2
        mag = math.hypot(dx, dy) or 1.0
        tangents.append((dx / mag, dy / mag))

    # Left normal = (-ty, tx), right normal = (ty, -tx)
    left_pts = []
    right_pts = []
    for (x, y), (tx, ty) in zip(pts, tangents):
        left_pts.append((x - ty * radius, y + tx * radius))
        right_pts.append((x + ty * radius, y - tx * radius))

    # End cap around pts[-1] sweeping clockwise from left_pts[-1] to right_pts[-1]
    ex, ey = pts[-1]
    a_start = math.atan2(left_pts[-1][1] - ey, left_pts[-1][0] - ex)
    end_cap = []
    for k in range(1, cap_steps):
        ang = a_start - math.pi * (k / cap_steps)
        end_cap.append((ex + math.cos(ang) * radius, ey + math.sin(ang) * radius))

    # Start cap around pts[0] sweeping clockwise from right_pts[0] to left_pts[0]
    sx, sy = pts[0]
    a_start2 = math.atan2(right_pts[0][1] - sy, right_pts[0][0] - sx)
    start_cap = []
    for k in range(1, cap_steps):
        ang = a_start2 - math.pi * (k / cap_steps)
        start_cap.append((sx + math.cos(ang) * radius, sy + math.sin(ang) * radius))

    contour = left_pts + end_cap + list(reversed(right_pts)) + start_cap
    return ensure_cw_font_space(contour)


def circle_to_contour(cx, cy, radius, steps=20):
    """Create a CW circle contour in y-up font space."""
    pts = []
    for k in range(steps):
        ang = -2.0 * math.pi * (k / steps)  # clockwise
        pts.append((cx + math.cos(ang) * radius, cy + math.sin(ang) * radius))
    return ensure_cw_font_space(pts)


def extract_svg_elements(svg_path):
    """Extract only letter body strokes (#CFD8DC / #B0BEC5) and dots from an SVG."""
    root = ET.parse(svg_path).getroot()
    strokes = []
    dots = []
    for elem in root:
        tag = elem.tag.split("}")[-1]
        if tag == "path":
            col = (elem.attrib.get("stroke") or "").upper()
            if col in ("#CFD8DC", "#B0BEC5"):
                sw = float(elem.attrib.get("stroke-width", "18"))
                strokes.append((elem.attrib["d"], sw))
        elif tag == "circle":
            col = (elem.attrib.get("fill") or "").upper()
            if col in ("#CFD8DC", "#B0BEC5"):
                dots.append((
                    float(elem.attrib["cx"]),
                    float(elem.attrib["cy"]),
                    float(elem.attrib["r"]),
                ))
    return strokes, dots


def build_tt_glyph_from_contours(contours):
    """Convert a list of closed CW point loops into a TrueType glyph."""
    pen = TTGlyphPen(None)
    for contour in contours:
        if len(contour) < 3:
            continue
        rounded = [(int(round(x)), int(round(y))) for x, y in contour]
        # Remove consecutive duplicate integer vertices
        clean = [rounded[0]]
        for p in rounded[1:]:
            if p != clean[-1]:
                clean.append(p)
        if len(clean) >= 2 and clean[-1] == clean[0]:
            clean.pop()
        if len(clean) < 3:
            continue
        pen.moveTo(clean[0])
        for p in clean[1:]:
            pen.lineTo(p)
        pen.closePath()

    glyph = pen.glyph()
    # Mark overlapping contours explicitly for modern rasterizers (CoreText/FreeType/DirectWrite)
    if len(contours) > 1 and hasattr(glyph, "flags") and glyph.flags:
        glyph.flags[0] |= flagOverlapSimple
    return glyph


def build_letter_glyph(svg_path, connects_left, connects_right, trim_connector_px=20.0):
    """Convert one letter SVG into (TTGlyph, advance_width, lsb).

    For connecting edges, the baseline connector endpoint is placed directly at
    x=0 (left connector) or x=advance_width (right connector) so adjacent letters
    join seamlessly on y=0 with overlapping round caps.
    """
    strokes, dots = extract_svg_elements(svg_path)

    # Sample all strokes in SVG space
    sampled_strokes = []
    all_center_xs = []
    all_outer_xs = []
    baseline_xs = []

    for d, sw in strokes:
        r = sw / 2.0
        for sp in sample_svg_path(d, step_px=3.0):
            sampled_strokes.append((sp, r))
            for x, y in sp:
                all_center_xs.append(x)
                all_outer_xs.append(x - r)
                all_outer_xs.append(x + r)
                if abs(y - SVG_BASELINE_Y) <= 3.0:
                    baseline_xs.append(x)

    for cx, cy, r in dots:
        all_outer_xs.append(cx - r)
        all_outer_xs.append(cx + r)

    min_outer_x = min(all_outer_xs)
    max_outer_x = max(all_outer_xs)
    min_base_x = min(baseline_xs) if baseline_xs else min(all_center_xs)
    max_base_x = max(baseline_xs) if baseline_xs else max(all_center_xs)

    # Gently trim excess flat horizontal baseline tail on connecting sides so
    # joined words have natural, balanced Persian inter-letter spacing.
    left_cut_x = min_base_x + trim_connector_px if connects_left else -1e9
    right_cut_x = max_base_x - trim_connector_px if connects_right else 1e9

    trimmed_strokes = []
    for sp, r in sampled_strokes:
        pts = list(sp)
        if connects_left:
            pts = _trim_baseline_end(pts, left_cut_x, is_left=True)
        if connects_right:
            pts = _trim_baseline_end(pts, right_cut_x, is_left=False)
        trimmed_strokes.append((pts, r))

    # Recompute connector anchor X and outer bounding box after trimming
    outer_xs = []
    left_conn_xs = []
    right_conn_xs = []
    for sp, r in trimmed_strokes:
        for x, y in sp:
            outer_xs.append(x - r)
            outer_xs.append(x + r)
            if abs(y - SVG_BASELINE_Y) <= 3.0:
                left_conn_xs.append(x)
                right_conn_xs.append(x)
    for cx, cy, r in dots:
        outer_xs.append(cx - r)
        outer_xs.append(cx + r)

    min_x_svg = min(outer_xs)
    max_x_svg = max(outer_xs)

    if connects_left and left_conn_xs:
        x_origin_svg = min(left_conn_xs)
        lsb_offset = 0.0
    else:
        x_origin_svg = min_x_svg
        lsb_offset = SIDEBEARING

    def to_font(x_svg, y_svg):
        return (
            (x_svg - x_origin_svg) * SCALE + lsb_offset,
            (SVG_BASELINE_Y - y_svg) * SCALE,
        )

    if connects_right and right_conn_xs:
        adv_x = to_font(max(right_conn_xs), SVG_BASELINE_Y)[0]
    else:
        adv_x = to_font(max_x_svg, SVG_BASELINE_Y)[0] + SIDEBEARING

    advance_width = max(int(round(adv_x)), 120)

    # Build smooth CW contours in font space
    contours = []
    for sp, r_svg in trimmed_strokes:
        r_font = r_svg * SCALE
        font_pts = [to_font(x, y) for x, y in sp]
        for piece in split_at_sharp_turns(font_pts, r_font):
            contours.append(ribbon_to_contour(piece, r_font, cap_steps=10))

    for cx, cy, r_svg in dots:
        fx, fy = to_font(cx, cy)
        contours.append(circle_to_contour(fx, fy, r_svg * SCALE, steps=20))

    glyph = build_tt_glyph_from_contours(contours)
    glyph.recalcBounds(None)
    lsb = glyph.xMin if hasattr(glyph, "xMin") and glyph.xMin is not None else 0
    return glyph, advance_width, int(lsb)


def _trim_baseline_end(pts, cut_x, is_left):
    """Trim only the flat horizontal baseline tail beyond cut_x, preserving at least 16px of connector."""
    if len(pts) < 4:
        return pts

    # Find horizontal extent of non-baseline body points so we never cut into the letter body
    body_xs = [x for x, y in pts if abs(y - SVG_BASELINE_Y) > 2.0]
    if body_xs:
        if is_left:
            safe_cut = min(cut_x, min(body_xs) - 16.0)
        else:
            safe_cut = max(cut_x, max(body_xs) + 16.0)
    else:
        safe_cut = cut_x

    def is_flat_tail_point(p):
        x, y = p
        if abs(y - SVG_BASELINE_Y) > 1.2:
            return False
        return x < safe_cut if is_left else x > safe_cut

    start_idx = 0
    while start_idx < len(pts) - 2 and is_flat_tail_point(pts[start_idx]):
        start_idx += 1
    if start_idx > 0:
        pts = [(safe_cut, SVG_BASELINE_Y)] + pts[start_idx:]

    end_idx = len(pts) - 1
    while end_idx > 1 and is_flat_tail_point(pts[end_idx]):
        end_idx -= 1
    if end_idx < len(pts) - 1:
        pts = pts[: end_idx + 1] + [(safe_cut, SVG_BASELINE_Y)]

    return pts


# ---------------------------------------------------------------------------
# Supporting Utility Glyphs (.notdef, space, ZWNJ, ZWJ, Kashida, Punctuation)
# ---------------------------------------------------------------------------
def build_notdef_glyph():
    outer = [(60, 0), (60, 620), (460, 620), (460, 0)]
    inner = [(120, 60), (400, 60), (400, 560), (120, 560)]  # CCW hole
    pen = TTGlyphPen(None)
    for contour in (outer, inner):
        pen.moveTo(contour[0])
        for p in contour[1:]:
            pen.lineTo(p)
        pen.closePath()
    g = pen.glyph()
    g.recalcBounds(None)
    return g, 520, 60


def build_empty_glyph(advance):
    pen = TTGlyphPen(None)
    return pen.glyph(), advance, 0


def build_kashida_glyph():
    r = 9.0 * SCALE
    c = ribbon_to_contour([(0.0, 0.0), (160.0, 0.0)], r, cap_steps=10)
    g = build_tt_glyph_from_contours([c])
    g.recalcBounds(None)
    return g, 160, int(g.xMin)


def build_period_glyph():
    r = 10.5 * SCALE
    c = circle_to_contour(SIDEBEARING + r, r, r, steps=20)
    g = build_tt_glyph_from_contours([c])
    g.recalcBounds(None)
    adv = int(round((SIDEBEARING + r) * 2))
    return g, adv, int(g.xMin)


def build_persian_comma_glyph():
    """Persian comma (،): sits near baseline and curves up-right."""
    r = 8.5 * SCALE
    pts = sample_svg_path("M 200 264 C 194 246, 206 232, 224 228", step_px=3.0)[0]
    min_x = min(x for x, _ in pts) - 8.5
    max_x = max(x for x, _ in pts) + 8.5
    fpts = [((x - min_x) * SCALE + SIDEBEARING, (SVG_BASELINE_Y - y) * SCALE) for x, y in pts]
    c = ribbon_to_contour(fpts, r, cap_steps=10)
    g = build_tt_glyph_from_contours([c])
    g.recalcBounds(None)
    adv = int(round((max_x - min_x) * SCALE + SIDEBEARING * 2))
    return g, adv, int(g.xMin)


def build_persian_question_glyph():
    r = 9.0 * SCALE
    pts = sample_svg_path(
        "M 170 154 C 154 128, 178 104, 210 108 C 242 112, 246 144, 224 164 C 206 180, 200 198, 200 220",
        step_px=3.0,
    )[0]
    min_x = min(x for x, _ in pts) - 9.0
    max_x = max(x for x, _ in pts) + 9.0
    fpts = [((x - min_x) * SCALE + SIDEBEARING, (SVG_BASELINE_Y - y) * SCALE) for x, y in pts]
    contours = [ribbon_to_contour(p, r, cap_steps=10) for p in split_at_sharp_turns(fpts, r)]
    dot_x = (200 - min_x) * SCALE + SIDEBEARING
    dot_y = (SVG_BASELINE_Y - 258) * SCALE
    contours.append(circle_to_contour(dot_x, dot_y, 10.5 * SCALE, steps=20))
    g = build_tt_glyph_from_contours(contours)
    g.recalcBounds(None)
    adv = int(round((max_x - min_x) * SCALE + SIDEBEARING * 2))
    return g, adv, int(g.xMin)


def build_exclamation_glyph():
    r = 9.0 * SCALE
    x = SIDEBEARING + r
    contours = [
        ribbon_to_contour([(x, (SVG_BASELINE_Y - 110) * SCALE), (x, (SVG_BASELINE_Y - 220) * SCALE)], r),
        circle_to_contour(x, (SVG_BASELINE_Y - 258) * SCALE, 10.5 * SCALE, steps=20),
    ]
    g = build_tt_glyph_from_contours(contours)
    g.recalcBounds(None)
    adv = int(round((SIDEBEARING + r) * 2))
    return g, adv, int(g.xMin)


def build_dash_glyph(length=180.0):
    r = 8.5 * SCALE
    y = 220.0
    contours = [ribbon_to_contour([(SIDEBEARING + r, y), (SIDEBEARING + r + length, y)], r)]
    g = build_tt_glyph_from_contours(contours)
    g.recalcBounds(None)
    adv = int(round(SIDEBEARING * 2 + r * 2 + length))
    return g, adv, int(g.xMin)


# ---------------------------------------------------------------------------
# Font Assembly & OpenType Arabic/Persian Shaping (GSUB)
# ---------------------------------------------------------------------------
def generate_font(svg_dir, output_path, trim_connector_px=30.0):
    glyph_order = [
        ".notdef",
        "space",
        "uni200C",  # ZWNJ (nim-faseleh)
        "uni200D",  # ZWJ
        "uni0640",  # Kashida / Tatweel
        "period",
        "uni060C",  # Persian comma ،
        "uni061F",  # Persian question mark ؟
        "exclam",
        "hyphen",
        "endash",
        "emdash",
    ]
    glyphs = {}
    metrics = {}
    cmap = {}

    glyphs[".notdef"], adv, lsb = build_notdef_glyph()
    metrics[".notdef"] = (adv, lsb)

    glyphs["space"], adv, lsb = build_empty_glyph(260)
    metrics["space"] = (adv, lsb)
    cmap[0x0020] = "space"
    cmap[0x00A0] = "space"

    glyphs["uni200C"], adv, lsb = build_empty_glyph(0)
    metrics["uni200C"] = (adv, lsb)
    cmap[0x200C] = "uni200C"

    glyphs["uni200D"], adv, lsb = build_empty_glyph(0)
    metrics["uni200D"] = (adv, lsb)
    cmap[0x200D] = "uni200D"

    glyphs["uni0640"], adv, lsb = build_kashida_glyph()
    metrics["uni0640"] = (adv, lsb)
    cmap[0x0640] = "uni0640"

    glyphs["period"], adv, lsb = build_period_glyph()
    metrics["period"] = (adv, lsb)
    cmap[0x002E] = "period"

    glyphs["uni060C"], adv, lsb = build_persian_comma_glyph()
    metrics["uni060C"] = (adv, lsb)
    cmap[0x060C] = "uni060C"

    glyphs["uni061F"], adv, lsb = build_persian_question_glyph()
    metrics["uni061F"] = (adv, lsb)
    cmap[0x061F] = "uni061F"

    glyphs["exclam"], adv, lsb = build_exclamation_glyph()
    metrics["exclam"] = (adv, lsb)
    cmap[0x0021] = "exclam"

    glyphs["hyphen"], adv, lsb = build_dash_glyph(180.0)
    metrics["hyphen"] = (adv, lsb)
    cmap[0x002D] = "hyphen"

    glyphs["endash"], adv, lsb = build_dash_glyph(280.0)
    metrics["endash"] = (adv, lsb)
    cmap[0x2013] = "endash"

    glyphs["emdash"], adv, lsb = build_dash_glyph(420.0)
    metrics["emdash"] = (adv, lsb)
    cmap[0x2014] = "emdash"

    isol_rules = []
    init_rules = []
    medi_rules = []
    fina_rules = []

    # 1) Add Alef with Madda (آ, U+0622) from alef_initial.svg
    alef_madda_svg = os.path.join(svg_dir, "alef_initial.svg")
    if os.path.exists(alef_madda_svg):
        g_name = "alef_madda"
        glyph_order.append(g_name)
        g, adv, lsb = build_letter_glyph(alef_madda_svg, connects_left=False, connects_right=False, trim_connector_px=0.0)
        glyphs[g_name] = g
        metrics[g_name] = (adv, lsb)
        cmap[0x0622] = g_name

        # Final Alef with Madda (ـآ): reuse alef_final stroke + madda hat from alef_initial
        alef_fin_svg = os.path.join(svg_dir, "alef_final.svg")
        if os.path.exists(alef_fin_svg):
            g_fin_name = "alef_madda.fina"
            glyph_order.append(g_fin_name)
            g_fin, adv_f, lsb_f = _build_alef_madda_final(alef_fin_svg, alef_madda_svg, trim_connector_px)
            glyphs[g_fin_name] = g_fin
            metrics[g_fin_name] = (adv_f, lsb_f)
            fina_rules.append(f"  sub {g_name} by {g_fin_name};")

    # 2) Add all 32 Persian letters and their positional forms
    for letter_id, base_cp, aliases, positions in PERSIAN_LETTERS:
        base_glyph_name = f"{letter_id}.isol"
        for pos in positions:
            suffix = {"isolated": "isol", "initial": "init", "medial": "medi", "final": "fina"}[pos]
            g_name = f"{letter_id}.{suffix}"
            svg_path = os.path.join(svg_dir, f"{letter_id}_{pos}.svg")
            if not os.path.exists(svg_path):
                raise FileNotFoundError(f"Missing SVG: {svg_path}")

            connects_left = pos in ("initial", "medial")
            connects_right = pos in ("medial", "final")
            g, adv, lsb = build_letter_glyph(
                svg_path,
                connects_left=connects_left,
                connects_right=connects_right,
                trim_connector_px=trim_connector_px,
            )
            glyph_order.append(g_name)
            glyphs[g_name] = g
            metrics[g_name] = (adv, lsb)

            if pos == "isolated":
                cmap[base_cp] = g_name
                for alias_cp in aliases:
                    cmap[alias_cp] = g_name
            elif pos == "initial":
                init_rules.append(f"  sub {base_glyph_name} by {g_name};")
            elif pos == "medial":
                medi_rules.append(f"  sub {base_glyph_name} by {g_name};")
            elif pos == "final":
                fina_rules.append(f"  sub {base_glyph_name} by {g_name};")

    # Build TrueType font via fontTools FontBuilder
    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(glyph_order)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=ASCENT, descent=DESCENT, lineGap=120)

    fb.setupNameTable({
        "familyName": "Salman",
        "styleName": "Regular",
        "uniqueFontIdentifier": "Salman-Regular-1.0",
        "fullName": "Salman Regular",
        "version": "Version 1.000",
        "psName": "Salman-Regular",
        "description": "Persian handwriting practice font generated from Salman letter SVGs.",
    })
    fb.setupOS2(
        sTypoAscender=ASCENT,
        sTypoDescender=DESCENT,
        sTypoLineGap=120,
        usWinAscent=ASCENT,
        usWinDescent=abs(DESCENT),
        ulUnicodeRange1=1 << 13,  # Arabic bit
        ulCodePageRange1=(1 << 0) | (1 << 6),  # Latin 1 + Arabic
    )
    fb.setupPost()

    # Add OpenType Arabic/Persian positional shaping (GSUB)
    fea_lines = [
        "languagesystem DFLT dflt;",
        "languagesystem arab dflt;",
        "languagesystem arab FAR ;",
        "",
    ]
    if isol_rules:
        fea_lines += ["feature isol {"] + isol_rules + ["} isol;", ""]
    if init_rules:
        fea_lines += ["feature init {"] + init_rules + ["} init;", ""]
    if medi_rules:
        fea_lines += ["feature medi {"] + medi_rules + ["} medi;", ""]
    if fina_rules:
        fea_lines += ["feature fina {"] + fina_rules + ["} fina;", ""]

    addOpenTypeFeaturesFromString(fb.font, "\n".join(fea_lines))

    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    fb.save(output_path)
    print(f"Generated {output_path} ({len(glyph_order)} glyphs, {len(cmap)} Unicode mappings).")


def _build_alef_madda_final(alef_fin_svg, alef_madda_svg, trim_connector_px):
    """Combine alef_final body with the madda hat stroke from alef_initial."""
    fin_strokes, _ = extract_svg_elements(alef_fin_svg)
    madda_strokes, _ = extract_svg_elements(alef_madda_svg)
    # Second stroke in alef_initial.svg is the wavy madda hat
    hat_strokes = madda_strokes[1:] if len(madda_strokes) > 1 else []

    all_strokes = []
    baseline_xs = []
    outer_xs = []
    for d, sw in fin_strokes:
        r = sw / 2.0
        for sp in sample_svg_path(d, step_px=3.0):
            all_strokes.append((sp, r, True))
            for x, y in sp:
                outer_xs.extend([x - r, x + r])
                if abs(y - SVG_BASELINE_Y) <= 3.0:
                    baseline_xs.append(x)

    # Shift madda hat horizontally so it centers over alef_final's vertical stem (x=176 vs x=200)
    stem_x = min(x for sp, _, _ in all_strokes for x, _ in sp)
    hat_shift_x = stem_x - 200.0
    for d, sw in hat_strokes:
        r = sw / 2.0
        for sp in sample_svg_path(d, step_px=3.0):
            shifted = [(x + hat_shift_x, y - 28.0) for x, y in sp]
            all_strokes.append((shifted, r, False))
            for x, _ in shifted:
                outer_xs.extend([x - r, x + r])

    right_cut_x = max(baseline_xs) - trim_connector_px
    trimmed = []
    for sp, r, is_body in all_strokes:
        pts = _trim_baseline_end(sp, right_cut_x, is_left=False) if is_body else sp
        trimmed.append((pts, r))

    min_x_svg = min(x - r for sp, r in trimmed for x, _ in sp)
    right_conn_x = max(x for sp, _ in trimmed for x, y in sp if abs(y - SVG_BASELINE_Y) <= 3.0)

    def to_font(x_svg, y_svg):
        return (
            (x_svg - min_x_svg) * SCALE + SIDEBEARING,
            (SVG_BASELINE_Y - y_svg) * SCALE,
        )

    adv_x = int(round(to_font(right_conn_x, SVG_BASELINE_Y)[0]))
    contours = []
    for sp, r_svg in trimmed:
        r_font = r_svg * SCALE
        fpts = [to_font(x, y) for x, y in sp]
        for piece in split_at_sharp_turns(fpts, r_font):
            contours.append(ribbon_to_contour(piece, r_font, cap_steps=10))

    g = build_tt_glyph_from_contours(contours)
    g.recalcBounds(None)
    return g, adv_x, int(g.xMin)


def main():
    parser = argparse.ArgumentParser(description="Generate Salman.ttf from Salman letter SVGs.")
    parser.add_argument("--svg-dir", default="assets/letters", help="Directory containing letter SVGs.")
    parser.add_argument("--output", default="assets/fonts/Salman.ttf", help="Output TrueType font path.")
    parser.add_argument(
        "--trim-connector",
        type=float,
        default=30.0,
        help="Trim flat baseline connector length (in SVG px) on connecting sides for tighter word joining.",
    )
    args = parser.parse_args()
    generate_font(args.svg_dir, args.output, trim_connector_px=args.trim_connector)


if __name__ == "__main__":
    main()
