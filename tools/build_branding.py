#!/usr/bin/env python3
"""Build every HarvestInn branding asset from vector sources.

Writes SVGs to branding/ and rasterizes them with `rsvg-convert` (librsvg):
  branding/concepts/concept_{a,b,c}.svg      the first three concepts (history, not rebuilt)
  branding/logo.svg                          master logo: the inn at golden hour
  branding/wordmark.svg                      logo + "HarvestInn" lettering
  branding/ios/AppIcon.appiconset/*          all iOS sizes + Contents.json (opaque)
  branding/android/adaptive/*                adaptive foreground/background 432px
  branding/android/legacy/mipmap-*/          legacy launcher icons
  branding/splash/*, branding/store/*        splash screens, 1024x500 feature graphic
  branding/icon_256.png                      Godot project icon

Run: python3 tools/build_branding.py   (needs: brew install librsvg)
"""
import json
import os
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
B = ROOT / "branding"

PALETTE = {
    "barn_red": "#C8553D", "barn_red_dark": "#8E3426", "barn_red_light": "#E07A5F",
    "wheat": "#F2B84B", "meadow": "#6BAA4B", "leaf": "#3E7C3A", "hill": "#7CC35A",
    "cream": "#FBF0D6", "wood": "#E9B872", "wood_dark": "#8A5A3B", "sky": "#8FD3F4",
    "sky_light": "#DDF3FB", "sun": "#FFD86B", "window": "#FFE79A", "ink": "#4A2F1F",
    "dusk_top": "#F2874B", "dusk": "#FFC765", "dusk_low": "#FFE9A8", "field": "#5C9A3E", "field_dark": "#3F7A34",
}
P = PALETTE
def out(w=12):
    return f'stroke="{P["ink"]}" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round"'
OUT = out()

# ---------------------------------------------------------------- shared parts
def sky_bg(w=1024, h=1024):
    """Golden hour, like the game's low sun."""
    return f'''<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="{P["dusk_top"]}"/><stop offset="0.45" stop-color="{P["dusk"]}"/><stop offset="0.8" stop-color="{P["dusk_low"]}"/></linearGradient></defs>
<rect width="{w}" height="{h}" fill="url(#sky)"/>'''

def sun(cx, cy, r):
    """A big low sun with broad soft rays."""
    import math
    rays = ""
    for i in range(14):
        a, d, far = i * math.tau / 14 + 0.11, 0.105, r * 8
        rays += f'<path d="M{cx} {cy} L{cx + far*math.cos(a-d):.0f} {cy + far*math.sin(a-d):.0f} L{cx + far*math.cos(a+d):.0f} {cy + far*math.sin(a+d):.0f} Z"/>'
    return f'''<g fill="#FFF3C4" opacity="0.30">{rays}</g>
<circle cx="{cx}" cy="{cy}" r="{r*1.16:.0f}" fill="#FFF3C4" opacity="0.45"/><circle cx="{cx}" cy="{cy}" r="{r}" fill="#FFF1B8"/>'''

def hills():
    """Sun, then a meadow with ploughed rows running to the door."""
    return sun(512, 470, 330) + f'''
<path d="M0 742 Q512 640 1024 742 V1024 H0 Z" fill="{P["hill"]}"/>
<path d="M0 850 Q512 742 1024 850 V1024 H0 Z" fill="{P["field"]}"/>
<path d="M0 960 Q190 860 380 812 L330 826 Q120 890 0 1024 Z M1024 960 Q834 860 644 812 L694 826 Q904 890 1024 1024 Z" fill="{P["field_dark"]}" opacity="0.55"/>
<path d="M452 800 H572 Q610 900 700 1024 H324 Q414 900 452 800 Z" fill="#F0CB8A"/>
<path d="M476 800 H548 Q566 880 600 960 Q512 1000 424 960 Q458 880 476 800 Z" fill="#FFF0BE" opacity="0.7"/>'''

def inn(scale=1.0, tx=0, ty=0):
    """The mark: a small wooden inn under a gambrel barn roof, lit from inside, a sprout on top.
    Few, fat shapes so it still reads at 40 px."""
    o = out(18)
    return f'''<g transform="translate({tx} {ty}) scale({scale})">
  <ellipse cx="512" cy="792" rx="262" ry="26" fill="#2A1A10" opacity="0.22"/>
  <!-- body, shaded on the right -->
  <rect x="318" y="468" width="388" height="318" rx="18" fill="{P["wood"]}"/>
  <path d="M612 480 H706 V768 Q706 786 688 786 H612 Z" fill="#C98F4E" opacity="0.55"/>
  <path d="M330 498 H694 V526 H330 Z" fill="{P["wood_dark"]}" opacity="0.45"/>
  <rect x="318" y="468" width="388" height="318" rx="18" fill="none" {o}/>
  <!-- gambrel roof -->
  <path d="M250 502 L326 362 L512 280 L698 362 L774 502 Z" fill="{P["barn_red"]}"/>
  <path d="M512 280 L698 362 L774 502 H600 Z" fill="{P["barn_red_dark"]}" opacity="0.42"/>
  <path d="M290 478 L350 374 L506 304" fill="none" stroke="#F09A78" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M250 502 L326 362 L512 280 L698 362 L774 502 Z" fill="none" {o}/>
  <!-- attic window -->
  <circle cx="512" cy="412" r="48" fill="{P["window"]}" {out(16)}/>
  <path d="M512 370 V454 M470 412 H554" stroke="{P["ink"]}" stroke-width="11"/>
  <!-- windows -->
  <g fill="{P["window"]}" {out(16)}><rect x="354" y="566" width="80" height="92" rx="14"/><rect x="590" y="566" width="80" height="92" rx="14"/></g>
  <path d="M394 570 V654 M358 612 H430 M630 570 V654 M594 612 H666" stroke="{P["ink"]}" stroke-width="10"/>
  <!-- open door, lamplight inside -->
  <path d="M456 786 V672 Q456 612 512 612 Q568 612 568 672 V786 Z" fill="#FFD25E" {out(16)}/>
  <path d="M480 780 V684 Q480 642 512 642 Q544 642 544 684 V780 Z" fill="#FFF6D2"/>
  <!-- sprout -->
  <path d="M512 280 V206" fill="none" {out(20)}/>
  <path d="M512 236 C456 240 416 208 408 154 C466 148 508 180 512 236 Z" fill="#7CC35A" {out(16)}/>
  <path d="M512 218 C560 214 604 176 612 120 C556 120 514 160 512 218 Z" fill="{P["meadow"]}" {out(16)}/>
</g>'''

def svg(body, w=1024, h=1024, extra_defs=""):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{extra_defs}{body}</svg>\n'

def wheat(x, y, h, lean=0, k=1.0):
    """One plump wheat stalk; lean tilts the head (degrees), k scales the grains."""
    kern = "".join(
        f'<ellipse cx="{side*19*k}" cy="{-h + (34 + i*36)*k}" rx="{16*k}" ry="{27*k}" transform="rotate({side*30} {side*19*k} {-h + (34 + i*36)*k})" fill="{P["wheat"] if side < 0 else "#E09A2E"}" {out(10)}/>'
        for i in range(3) for side in (-1, 1))
    return f'''<g transform="translate({x} {y}) rotate({lean})">
  <path d="M0 0 V{-h+10}" {out(14)}/>
  <ellipse cx="0" cy="{-h + 2}" rx="{15*k}" ry="{30*k}" fill="{P["wheat"]}" {out(10)}/>{kern}</g>'''


def refined_mark():
    """App icon: the inn fills the tile, framed by wheat in the foreground."""
    return inn(scale=1.2, tx=-102, ty=-72) + wheat(207, 1062, 433, -12, 1.45) + wheat(74, 1040, 300, -16, 1.35) + wheat(817, 1062, 433, 12, 1.45) + wheat(950, 1040, 300, 16, 1.35)


# ---------------------------------------------------------------- final assets
LOGO = svg(sky_bg() + hills() + refined_mark())                         # opaque app icon master
FG = svg(inn(scale=0.62, tx=195, ty=210), 1024, 1024)            # adaptive foreground (66% safe zone)
BG = svg(sky_bg() + f'<g transform="translate(-230 -460) scale(1.45)">{hills()}</g>')   # path meets the smaller inn's door

# ---------------------------------------------------------------- lettering as paths
_FONTS = {}

def _font(name, wght):
    """Instance the bundled variable font at a weight (fontTools), cached."""
    key = (name, wght)
    if key not in _FONTS:
        from fontTools.ttLib import TTFont
        from fontTools.varLib import instancer
        f = TTFont(str(ROOT / "assets" / "fonts" / f"{name}.ttf"))
        axes = {"wght": wght}
        if "wdth" in [a.axisTag for a in f["fvar"].axes]:
            axes["wdth"] = 100
        _FONTS[key] = instancer.instantiateVariableFont(f, axes)
    return _FONTS[key]


def text_paths(segments, size, x, y, font="Fredoka", wght=600, anchor="start", stroke=0, spacing=0):
    """Render [(text, fill), ...] as SVG <path>s so assets never depend on installed fonts."""
    from fontTools.pens.svgPathPen import SVGPathPen
    f = _font(font, wght)
    upm = f["head"].unitsPerEm
    gs, cmap, hmtx = f.getGlyphSet(), f.getBestCmap(), f["hmtx"]
    sc = size / upm
    glyphs, adv = [], 0.0
    for text, fill in segments:
        for ch in text:
            g = cmap.get(ord(ch))
            if g is None:
                continue
            glyphs.append((g, adv, fill))
            adv += hmtx[g][0] + spacing / sc
    width = adv * sc
    x0 = x - width / 2 if anchor == "middle" else x
    parts = []
    for g, off, fill in glyphs:
        pen = SVGPathPen(gs)
        gs[g].draw(pen)
        d = pen.getCommands()
        if not d:
            continue
        st = f' stroke="{P["ink"]}" stroke-width="{stroke / sc:.1f}" stroke-linejoin="round" paint-order="stroke"' if stroke else ""
        parts.append(f'<path transform="translate({x0 + off * sc:.2f} {y}) scale({sc:.5f} {-sc:.5f})" d="{d}" fill="{fill}"{st}/>')
    return "\n".join(parts)


NAME = [("Harvest", P["barn_red"]), ("Inn", P["meadow"])]


def wordmark(w=1600, h=520, bg=None):
    bgr = f'<rect width="{w}" height="{h}" fill="{bg}"/>' if bg else ""
    return svg(f'''{bgr}<g transform="translate(0 {(h-520)//2})">{inn(scale=0.5, tx=-10, ty=60)}</g>
{text_paths(NAME, 200, 500, h//2 + 70, stroke=11, spacing=2)}''', w, h)


def splash(w, h):
    s = min(w, h) / 1024 * 0.7
    tx, ty = (w - 1024 * s) / 2, h * 0.30 - 512 * s
    fs = 0.15 * min(w, h)
    return svg(f'''<rect width="{w}" height="{h}" fill="{P["cream"]}"/>
<path d="M0 {h*0.82} Q{w/2} {h*0.74} {w} {h*0.82} V{h} H0 Z" fill="{P["hill"]}"/>
<path d="M0 {h*0.9} Q{w*0.3} {h*0.86} {w*0.6} {h*0.89} T{w} {h*0.88} V{h} H0 Z" fill="{P["meadow"]}"/>
{inn(scale=s, tx=tx, ty=ty)}
{text_paths(NAME, fs, w/2, h*0.30 + 512*s + fs*1.1, anchor="middle", stroke=fs*0.06)}''', w, h)


FEATURE_BODY = lambda: f'''{sky_bg(1024, 500)}
{sun(215, 235, 165)}
<path d="M0 400 Q512 330 1024 400 V500 H0 Z" fill="{P["hill"]}"/>
<path d="M0 450 Q300 420 600 446 T1024 440 V500 H0 Z" fill="{P["meadow"]}"/>
{inn(scale=0.40, tx=10, ty=50)}
{text_paths(NAME, 94, 430, 240, stroke=6)}
{text_paths([("Grow · Cook · Host · Trade", P["ink"])], 34, 436, 304, font="Nunito", wght=800)}'''

IOS_SIZES = [  # (idiom, size pt, scale)
    ("iphone", 20, 2), ("iphone", 20, 3), ("iphone", 29, 2), ("iphone", 29, 3),
    ("iphone", 40, 2), ("iphone", 40, 3), ("iphone", 60, 2), ("iphone", 60, 3),
    ("ipad", 20, 1), ("ipad", 20, 2), ("ipad", 29, 1), ("ipad", 29, 2), ("ipad", 40, 1),
    ("ipad", 40, 2), ("ipad", 76, 1), ("ipad", 76, 2), ("ipad", 83.5, 2), ("ios-marketing", 1024, 1),
]
ANDROID_LEGACY = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}


def fontconfig_env():
    """Point librsvg/fontconfig at the bundled OFL fonts without installing them."""
    conf = pathlib.Path(tempfile.gettempdir()) / "harvestinn-fonts.conf"
    conf.write_text(f'''<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig><dir>{ROOT / "assets" / "fonts"}</dir><include ignore_missing="yes">/opt/homebrew/etc/fonts/fonts.conf</include></fontconfig>''')
    return {**os.environ, "FONTCONFIG_FILE": str(conf)}


ENV = None

def raster(src: pathlib.Path, dst: pathlib.Path, w: int, h=None, opaque=False):
    dst.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["rsvg-convert", "-w", str(w), "-h", str(h or w), str(src), "-o", str(dst)]
    if opaque:
        cmd[1:1] = ["-b", P["dusk"]]
    subprocess.run(cmd, check=True, env=ENV)


def write(path: pathlib.Path, text: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    return path


def main():
    global ENV
    ENV = fontconfig_env()
    logo = write(B / "logo.svg", LOGO)
    wm = write(B / "wordmark.svg", wordmark())
    raster(wm, B / "wordmark.png", 1600, 520)
    write(B / "palette.json", json.dumps(PALETTE, indent=2))

    # iOS (no transparency: rendered with an opaque background colour)
    ios = B / "ios" / "AppIcon.appiconset"
    images = []
    for idiom, pt, sc in IOS_SIZES:
        px = int(round(pt * sc))
        fn = f"icon_{px}.png"
        raster(logo, ios / fn, px, opaque=True)
        images.append({"idiom": idiom, "size": f"{pt:g}x{pt:g}", "scale": f"{sc}x", "filename": fn})
    write(ios / "Contents.json", json.dumps({"images": images, "info": {"version": 1, "author": "harvestinn"}}, indent=2))

    # Android
    fg = write(B / "android" / "adaptive" / "foreground.svg", FG)
    bg = write(B / "android" / "adaptive" / "background.svg", BG)
    raster(fg, B / "android" / "adaptive" / "ic_launcher_foreground.png", 432)
    raster(bg, B / "android" / "adaptive" / "ic_launcher_background.png", 432)
    for dpi, px in ANDROID_LEGACY.items():
        raster(logo, B / "android" / "legacy" / f"mipmap-{dpi}" / "ic_launcher.png", px)
    raster(logo, B / "android" / "playstore_512.png", 512, opaque=True)

    # Splash + store
    for name, (w, h) in {"splash_portrait": (1242, 2688), "splash_landscape": (2688, 1242)}.items():
        p = write(B / "splash" / f"{name}.svg", splash(w, h))
        raster(p, B / "splash" / f"{name}.png", w, h)
    p = write(B / "store" / "feature_graphic.svg", svg(FEATURE_BODY(), 1024, 500))
    raster(p, B / "store" / "feature_graphic_1024x500.png", 1024, 500)

    raster(logo, B / "icon_256.png", 256)
    print("branding built:", sum(1 for _ in B.rglob("*.png")), "PNGs")


if __name__ == "__main__":
    main()
