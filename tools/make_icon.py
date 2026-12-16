"""Draws the CleanOrbit "Porcelain" app icon (light, dark, tinted) at 1024x1024.
A "C" drawn as an open orbit with a cobalt satellite. python3 tools/make_icon.py"""
import math, os, cairocffi as cairo
OUT = os.path.join(os.path.dirname(__file__), "..", "CleanOrbit", "Assets.xcassets", "AppIcon.appiconset")
S = 1024
INK = (0.078, 0.086, 0.110)
COBALT = (0.184, 0.357, 1.0)

def draw(path, mode):
    surf = cairo.ImageSurface(cairo.FORMAT_RGB24, S, S)
    c = cairo.Context(surf)
    if mode == "light":
        g = cairo.LinearGradient(0, 0, 0, S)
        g.add_color_stop_rgb(0, 1, 1, 1); g.add_color_stop_rgb(1, 0.93, 0.94, 0.96)
        c.set_source(g)
    elif mode == "dark":
        c.set_source_rgb(*INK)
    else:
        c.set_source_rgb(0, 0, 0)
    c.paint()
    cx, cy, r = S / 2 - 22, S / 2, 286
    # the "C": an open arc from 45° to 315° (gap on the right)
    c.set_line_width(110); c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.arc_negative(cx, cy, r, -math.pi / 4, math.pi / 4)
    if mode == "light": c.set_source_rgb(*INK)
    elif mode == "dark": c.set_source_rgb(0.97, 0.97, 0.98)
    else: c.set_source_rgb(1, 1, 1)
    c.stroke()
    # satellite in the gap
    if mode == "tinted": c.set_source_rgba(1, 1, 1, 0.75)
    else: c.set_source_rgb(*COBALT)
    c.arc(cx + r + 20, cy, 70, 0, 2 * math.pi); c.fill()
    surf.write_to_png(path)

os.makedirs(OUT, exist_ok=True)
draw(os.path.join(OUT, "AppIcon.png"), "light")
draw(os.path.join(OUT, "AppIcon-Dark.png"), "dark")
draw(os.path.join(OUT, "AppIcon-Tinted.png"), "tinted")
print("icons written")
