"""Draws the CutFrame logo (a film strip with one frame cut out) and writes the Windows icon.
Run from the repo root: python tool/make_icons.py"""
from PIL import Image, ImageDraw

S = 2048  # drawn large, then scaled down for smooth edges
u = S / 200  # the design is on a 200 x 200 grid
BG, FILM, HOLE, ACCENT = "#1e1e1e", "#e6e6e6", "#1e1e1e", "#4c9fff"


def box(x0, y0, x1, y1):
    return [x0 * u, y0 * u, x1 * u, y1 * u]


img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle(box(0, 0, 200, 200), radius=44 * u, fill=BG)
# film strip: left piece, cut gap, right piece
for x0, x1 in [(30, 92), (108, 170)]:
    d.rounded_rectangle(box(x0, 58, x1, 142), radius=8 * u, fill=FILM)
    for hx in range(x0 + 6, x1 - 8, 14):  # sprocket holes
        d.rounded_rectangle(box(hx, 64, hx + 8, 72), radius=2 * u, fill=HOLE)
        d.rounded_rectangle(box(hx, 128, hx + 8, 136), radius=2 * u, fill=HOLE)
    d.rounded_rectangle(box(x0 + 6, 80, x1 - 6, 120), radius=4 * u, fill=ACCENT)  # the frame
# the cut: a blue bar between the pieces
d.rounded_rectangle(box(97, 40, 103, 160), radius=3 * u, fill=ACCENT)


def at(size):
    return img.resize((size, size), Image.LANCZOS)


at(256).save(
    "windows/runner/resources/app_icon.ico",
    sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
)
at(512).save("docs/logo.png")
