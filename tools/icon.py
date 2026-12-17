#!/usr/bin/env python3
"""Tasks8020 launcher icon in the Sailfish OS stock style (Calendar, Notes, Clock, Messages):
a rounded shape with one sharp corner, a bright diagonal gradient, and a light cream symbol.
Drawn at 1024 px and scaled down to every launcher size."""
import sys
from PIL import Image, ImageDraw, ImageFilter

S = 1024
OUT = sys.argv[1] if len(sys.argv) > 1 else "icons"

def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))

def gradient(size, c1, c2):
    """Diagonal gradient, c1 at the top-left, c2 at the bottom-right."""
    g = Image.new("RGBA", (size, size))
    px = g.load()
    for y in range(size):
        for x in range(size):
            px[x, y] = lerp(c1, c2, (x + y) / (2 * (size - 1)))
    return g

def leaf(size, box, r, sharp):
    """Mask of a rounded rectangle with radius r and one sharp corner ('tl','tr','br','bl')."""
    m = Image.new("L", (size, size), 0)
    corners = tuple(c != sharp for c in ("tl", "tr", "br", "bl"))
    ImageDraw.Draw(m).rounded_rectangle(box, radius=r, fill=255, corners=corners)
    return m

def render():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    pad = 12

    # Outer shape: almost a circle, sharp bottom-left corner like the stock Settings icon.
    outer = leaf(S, (pad, pad, S - pad, S - pad), (S - 2 * pad) // 2 - 2, "bl")
    grad = gradient(256, (88, 196, 255, 255), (64, 70, 214, 255)).resize((S, S), Image.BICUBIC)
    img.paste(grad, (0, 0), outer)

    # Soft shadow under the inner card.
    cb = (214, 236, 770, 792)
    shadow = leaf(S, (cb[0] + 10, cb[1] + 24, cb[2] + 10, cb[3] + 24), 134, "bl")
    shadow = shadow.filter(ImageFilter.GaussianBlur(22)).point(lambda v: v * 0.30)
    img.paste(Image.new("RGBA", (S, S), (20, 24, 90, 255)), (0, 0), shadow)

    # Cream tick box, echoing the outer shape (sharp bottom-left too).
    card = leaf(S, cb, 134, "bl")
    cream = gradient(64, (255, 252, 236, 255), (243, 234, 205, 255)).resize((S, S), Image.BICUBIC)
    img.paste(cream, (0, 0), card)

    # The check mark: bold, rounded ends, deep blue, swinging out past the top-right of the box.
    tick = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(tick)
    w = 118
    pts = [(338, 520), (464, 646), (790, 262)]
    d.line(pts, fill=255, width=w, joint="curve")
    for x, y in (pts[0], pts[-1]):
        d.ellipse((x - w // 2, y - w // 2, x + w // 2, y + w // 2), fill=255)
    # thin dark outline in the outer colour so the part outside the box reads on the blue
    edge = tick.filter(ImageFilter.MaxFilter(19))
    img.paste(Image.new("RGBA", (S, S), (255, 252, 236, 255)), (0, 0),
              Image.composite(edge, Image.new("L", (S, S), 0), outer))
    img.paste(gradient(64, (40, 92, 200, 255), (34, 40, 150, 255)).resize((S, S), Image.BICUBIC), (0, 0), tick)
    return img

big = render()
for size in (86, 108, 128, 172, 256):
    big.resize((size, size), Image.LANCZOS).save(f"{OUT}/{size}.png")
if len(sys.argv) > 2: big.resize((512, 512), Image.LANCZOS).save(sys.argv[2])
