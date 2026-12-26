#!/usr/bin/env python3
"""Build FloatIcons.ttf and ../icons.luau from icons.txt, and SkillIcons17.ttf and ../skills.luau from skills.txt.

Needs python-fonttools."""
from pathlib import Path
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

here = Path(__file__).parent
PX, FIRST = 100, 0xE000  # font units per pixel, first character


def outline(cells):
    """Trace pixels into contours, clockwise, turning right where two only touch at a corner."""
    pen, edges = TTGlyphPen(None), {}
    for x, y in cells:
        for beside, a, b in (((x - 1, y), (x, y), (x, y + 1)), ((x, y + 1), (x, y + 1), (x + 1, y + 1)),
                             ((x + 1, y), (x + 1, y + 1), (x + 1, y)), ((x, y - 1), (x + 1, y), (x, y))):
            if beside not in cells:
                edges.setdefault(a, []).append(b)
    while edges:
        start = p = min(edges)
        path, d = [], None
        while True:
            options = edges[p]
            q = options[0] if len(options) == 1 or d is None else \
                next(t for t in options if (t[0] - p[0], t[1] - p[1]) == (d[1], -d[0]))
            options.remove(q)
            if not options:
                del edges[p]
            step = (q[0] - p[0], q[1] - p[1])
            if step != d:
                path.append(p)
            p, d = q, step
            if p == start:
                break
        for i, (x, y) in enumerate(path):
            (pen.lineTo if i else pen.moveTo)((x * PX, y * PX))
        pen.closePath()
    return pen.glyph()


def build(source, font, family, names, ascent=10, descent=3):  # together the size it is sharp at
    icons, rows = [], None
    for line in (here / source).read_text().splitlines():
        if line.startswith("="):
            _, name, bottom = line.split()
            rows = []
            icons.append((name, int(bottom), rows))
        elif line and rows is not None:
            rows.append(line)

    glyphs, widths = {".notdef": TTGlyphPen(None).glyph()}, {".notdef": 6 * PX}
    for name, bottom, rows in icons:
        assert len({len(r) for r in rows}) == 1, name
        glyphs[name] = outline({(x, bottom + len(rows) - 1 - i) for i, r in enumerate(rows) for x, c in enumerate(r) if c == "#"})
        widths[name] = len(rows[0]) * PX

    fb = FontBuilder((ascent + descent) * PX, isTTF=True)
    fb.setupGlyphOrder(list(glyphs))
    fb.setupCharacterMap({FIRST + i: icon[0] for i, icon in enumerate(icons)})
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({n: (w, glyphs[n].xMin if hasattr(glyphs[n], "xMin") else 0) for n, w in widths.items()})
    fb.setupHorizontalHeader(ascent=ascent * PX, descent=-descent * PX)
    fb.setupOS2(sTypoAscender=ascent * PX, sTypoDescender=-descent * PX, sTypoLineGap=0, usWinAscent=ascent * PX, usWinDescent=descent * PX)
    fb.setupNameTable({"familyName": family, "styleName": "Regular"})
    fb.setupPost()
    fb.font["head"].created = fb.font["head"].modified = 0  # same input, same file
    fb.font.recalcTimestamp = False
    fb.save(here / font)

    lines = [f"-- Made by icons/build.py from icons/{source}.", "return {"]
    lines += [f'  ["{icon[0]}"] = "\\u{{{FIRST + i:X}}}",' for i, icon in enumerate(icons)]
    (here.parent / names).write_text("\n".join(lines + ["}"]) + "\n")


build("icons.txt", "FloatIcons.ttf", "Float Icons", "icons.luau")
build("skills.txt", "SkillIcons17.ttf", "Skill Icons 17", "skills.luau", ascent=13, descent=4)
