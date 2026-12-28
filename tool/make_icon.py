# Pokretanje iz glavnog foldera: pip install cairocffi && python3 tool/make_icon.py && dart run flutter_launcher_icons
# Ikona aplikacije Duha: sunce izlazi iznad horizonta, a horizont prelazi u kvačicu.
import math, cairocffi as cairo
S = 1024

def squircle(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()

def background(ctx, size, rounded):
    g = cairo.LinearGradient(0, 0, size, size)
    g.add_color_stop_rgb(0, 0x09/255, 0x4F/255, 0x49/255)
    g.add_color_stop_rgb(1, 0x13/255, 0x9C/255, 0x87/255)
    if rounded:
        squircle(ctx, 0, 0, size, size, size * 0.23)
    else:
        ctx.rectangle(0, 0, size, size)
    ctx.set_source(g)
    ctx.fill()

def mark(ctx, cx, cy, k):
    """Znak oko tačke (cx, cy); k je mjera (1 = puna ikona 1024)."""
    sun_c = (cx + 175 * k, cy - 40 * k)
    # Sunce (zlatno) sa sjajem; sve ispod horizonta je skriveno.
    ctx.save()
    ctx.rectangle(0, 0, 4096, cy - 40 * k)
    ctx.clip()
    for r, a in [(280, 0.08), (215, 0.13)]:
        ctx.arc(sun_c[0], sun_c[1], r * k, 0, 2 * math.pi)
        ctx.set_source_rgba(1, 0.80, 0.35, a)
        ctx.fill()
    sg = cairo.RadialGradient(sun_c[0] - 40 * k, sun_c[1] - 70 * k, 10 * k, sun_c[0], sun_c[1], 155 * k)
    sg.add_color_stop_rgb(0, 1.0, 0.86, 0.45)
    sg.add_color_stop_rgb(1, 0.95, 0.66, 0.20)
    ctx.arc(sun_c[0], sun_c[1], 150 * k, 0, 2 * math.pi)
    ctx.set_source(sg)
    ctx.fill()
    ctx.restore()
    # Kvačica čiji dugi krak postaje horizont.
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    ctx.set_line_join(cairo.LINE_JOIN_ROUND)
    ctx.set_line_width(78 * k)
    ctx.set_source_rgb(1, 1, 1)
    ctx.move_to(cx - 245 * k, cy + 30 * k)
    ctx.line_to(cx - 95 * k, cy + 175 * k)
    ctx.line_to(cx + 120 * k, cy - 40 * k)
    ctx.stroke()
    ctx.set_line_width(40 * k)
    ctx.move_to(cx + 120 * k, cy - 40 * k)
    ctx.line_to(cx + 345 * k, cy - 40 * k)
    ctx.set_source_rgba(1, 1, 1, 0.9)
    ctx.stroke()

def render(path, rounded=True, bg=True, k=1.0, size=S):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(surf)
    if bg:
        background(ctx, size, rounded)
    mark(ctx, size / 2 - 50 * k, size / 2 + 20 * k, k)
    surf.write_to_png(path)

render('assets/icon/icon.png', rounded=True, k=1.12)
render('assets/icon/icon_square.png', rounded=False, k=1.12)
# Prilagodljiva Android ikona: znak u sigurnoj zoni (oko 60 %), pozadina posebno.
render('assets/icon/foreground.png', bg=False, k=1.12)
surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S); background(cairo.Context(surf), S, False); surf.write_to_png('assets/icon/background.png')
print('ok')
