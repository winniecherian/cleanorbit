"""Draws the CleanOrbit app icon (light, dark, tinted) at 1024x1024. python3 tools/make_icon.py"""
import math, os, cairocffi as cairo
OUT = os.path.join(os.path.dirname(__file__), "..", "CleanOrbit", "Assets.xcassets", "AppIcon.appiconset")
S = 1024

def sparkle(c, x, y, r):
    c.move_to(x, y - r)
    for i in range(4):
        a1 = math.pi / 2 * i - math.pi / 2
        a2 = a1 + math.pi / 4
        c.curve_to(x + math.cos(a1) * r * 0.15, y + math.sin(a1) * r * 0.15,
                   x + math.cos(a2) * r * 0.12, y + math.sin(a2) * r * 0.12,
                   x + math.cos(a1 + math.pi / 2) * r, y + math.sin(a1 + math.pi / 2) * r)
    c.close_path()

def draw(path, mode):
    surf = cairo.ImageSurface(cairo.FORMAT_RGB24, S, S)
    c = cairo.Context(surf)
    # background
    if mode == "tinted":
        c.set_source_rgb(0, 0, 0)
    else:
        g = cairo.LinearGradient(0, 0, S, S)
        if mode == "dark":
            g.add_color_stop_rgb(0, 0.03, 0.04, 0.10); g.add_color_stop_rgb(1, 0.06, 0.05, 0.16)
        else:
            g.add_color_stop_rgb(0, 0.06, 0.10, 0.27); g.add_color_stop_rgb(1, 0.24, 0.13, 0.52)
        c.set_source(g)
    c.paint()
    if mode != "tinted":
        glow = cairo.RadialGradient(S * 0.5, S * 0.48, 0, S * 0.5, S * 0.48, S * 0.5)
        glow.add_color_stop_rgba(0, 0.30, 0.90, 0.85, 0.28); glow.add_color_stop_rgba(1, 0.30, 0.90, 0.85, 0)
        c.set_source(glow); c.paint()
    cx, cy = S / 2, S / 2 + 10
    # photo card (back half of orbit drawn first)
    def orbit(front):
        c.save(); c.translate(cx, cy); c.rotate(-0.42); c.scale(1, 0.36)
        c.set_line_width(46 / 0.36 * 0.36)
        if front: c.arc(0, 0, 390, 0, math.pi)
        else: c.arc(0, 0, 390, math.pi, 2 * math.pi)
        c.restore()
        if mode == "tinted":
            c.set_source_rgba(1, 1, 1, 0.95 if front else 0.55)
        else:
            og = cairo.LinearGradient(cx - 390, cy, cx + 390, cy)
            og.add_color_stop_rgba(0, 0.20, 0.95, 0.80, 0.95 if front else 0.55)
            og.add_color_stop_rgba(1, 0.35, 0.70, 1.00, 0.95 if front else 0.55)
            c.set_source(og)
        c.set_line_width(40); c.set_line_cap(cairo.LINE_CAP_ROUND); c.stroke()
    orbit(False)
    w, h, r = 380, 440, 64
    x0, y0 = cx - w / 2, cy - h / 2
    c.new_sub_path()
    c.arc(x0 + w - r, y0 + r, r, -math.pi / 2, 0); c.arc(x0 + w - r, y0 + h - r, r, 0, math.pi / 2)
    c.arc(x0 + r, y0 + h - r, r, math.pi / 2, math.pi); c.arc(x0 + r, y0 + r, r, math.pi, 3 * math.pi / 2)
    c.close_path()
    if mode == "tinted":
        c.set_source_rgba(1, 1, 1, 0.9)
    else:
        cg = cairo.LinearGradient(0, y0, 0, y0 + h)
        cg.add_color_stop_rgb(0, 0.98, 0.99, 1.0); cg.add_color_stop_rgb(1, 0.86, 0.91, 0.98)
        c.set_source(cg)
    c.fill()
    # mountains + sun inside the card
    inner = (0.16, 0.22, 0.45) if mode != "tinted" else (0, 0, 0)
    c.set_source_rgb(*inner)
    c.move_to(x0 + 50, y0 + h - 70); c.line_to(x0 + 150, y0 + h - 200); c.line_to(x0 + 220, y0 + h - 120)
    c.line_to(x0 + 270, y0 + h - 170); c.line_to(x0 + w - 50, y0 + h - 70); c.close_path(); c.fill()
    c.arc(x0 + w - 110, y0 + 120, 42, 0, 2 * math.pi); c.fill()
    orbit(True)
    # planet on orbit + sparkles
    px, py = cx + 300, cy - 175
    if mode == "tinted": c.set_source_rgb(1, 1, 1)
    else:
        pg = cairo.RadialGradient(px - 18, py - 18, 4, px, py, 58)
        pg.add_color_stop_rgb(0, 1.0, 0.95, 0.70); pg.add_color_stop_rgb(1, 1.0, 0.62, 0.25)
        c.set_source(pg)
    c.arc(px, py, 54, 0, 2 * math.pi); c.fill()
    c.set_source_rgba(1, 1, 1, 0.95)
    sparkle(c, cx - 290, cy - 250, 70); c.fill()
    sparkle(c, cx - 210, cy + 290, 40); c.fill()
    surf.write_to_png(path)

os.makedirs(OUT, exist_ok=True)
draw(os.path.join(OUT, "AppIcon.png"), "light")
draw(os.path.join(OUT, "AppIcon-Dark.png"), "dark")
draw(os.path.join(OUT, "AppIcon-Tinted.png"), "tinted")
print("icons written")
