"""Trace the supplied Kernalscape logo into an editable SVG and render iOS assets.

    python tool/trace_logo.py

Input : assets/brand/source/kernalscape-logo.png   (supplied artwork, untouched)
Output: assets/brand/kernalscape-mark.svg           editable, layered, transparent
        assets/brand/kernalscan-app-icon.svg         1024 opaque icon (white field)
        assets/brand/icon-preview-sizes.png          small-size legibility check
        assets/images/mark.png, 2.0x/, 3.0x/         in-app mark (Flutter asset)
        ios/Runner/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png  (RGB, no alpha)
        ios/Runner/Assets.xcassets/LaunchMark.imageset/LaunchMark@{1,2,3}x.png

The logo has three flat brand colours. Each layer is traced as a filled
silhouette that includes the layers drawn above it, so stacking
sand -> coral -> navy reproduces the artwork with no hairline seams.
Requires numpy, opencv-python and Pillow.
"""
import pathlib

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/brand/source/kernalscape-logo.png"

NAVY = (37, 21, 104)
CORAL = (255, 127, 80)
SAND = (244, 164, 96)
WHITE = (255, 255, 255)
HEX = {NAVY: "#251568", CORAL: "#FF7F50", SAND: "#F4A460"}
SS = 4


def classify(rgb):
    """Label each pixel with the nearest of white/sand/coral/navy."""
    palette = np.array([WHITE, SAND, CORAL, NAVY], dtype=np.int32)
    d = ((rgb[:, :, None, :].astype(np.int32) - palette[None, None]) ** 2).sum(-1)
    return d.argmin(-1)  # 0 white, 1 sand, 2 coral, 3 navy


def trace(mask, epsilon):
    contours, _ = cv2.findContours(
        mask.astype(np.uint8) * 255, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE
    )
    polys = []
    for c in contours:
        if cv2.contourArea(c) < 400:  # drop anti-alias specks
            continue
        approx = cv2.approxPolyDP(c, epsilon, True)
        polys.append([(float(p[0][0]), float(p[0][1])) for p in approx])
    return polys


def main():
    rgb = np.array(Image.open(SRC).convert("RGB"))
    labels = classify(rgb)
    ys, xs = np.nonzero(labels > 0)
    x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    w, h = x1 - x0, y1 - y0
    labels = labels[y0:y1, x0:x1]

    eps = max(w, h) / 1400.0
    layers = [
        (SAND, trace(labels >= 1, eps)),
        (CORAL, trace((labels == 2) | (labels == 3), eps)),
        (NAVY, trace(labels == 3, eps)),
    ]
    # Coral ∪ navy would paint coral under the whole navy stroke; restrict the
    # coral layer to the stem by intersecting with the coral bounding columns.
    coral_cols = np.nonzero((labels == 2).any(0))[0]
    cmin, cmax = coral_cols.min(), coral_cols.max() + 1
    stem = np.zeros_like(labels, dtype=bool)
    stem[:, cmin:cmax] = True
    layers[1] = (CORAL, trace(((labels == 2) | (labels == 3)) & stem, eps))

    def path_d(polys, s=1.0, ox=0.0, oy=0.0):
        out = []
        for poly in polys:
            pts = " L".join(f"{ox + x * s:.1f} {oy + y * s:.1f}" for x, y in poly)
            out.append(f"M{pts} Z")
        return " ".join(out)

    def svg_groups(s=1.0, ox=0.0, oy=0.0, indent="  "):
        names = ["sand-arm", "coral-stem", "navy-arm"]
        return "\n".join(
            f'{indent}<path id="{n}" fill="{HEX[c]}" d="{path_d(p, s, ox, oy)}"/>'
            for n, (c, p) in zip(names, layers)
        )

    out = ROOT / "assets/brand"
    out.mkdir(parents=True, exist_ok=True)
    (out / "kernalscape-mark.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" '
        f'width="{w}" height="{h}">\n  <title>Kernalscape mark</title>\n'
        f"{svg_groups()}\n</svg>\n",
        "utf-8",
    )

    # Icon: mark fits a 600 px box centred on a 1024 white field (inside the
    # iOS mask's safe area, legible at 40 px).
    box = 600.0
    s = box / max(w, h)
    ox = (1024 - w * s) / 2
    oy = (1024 - h * s) / 2
    (out / "kernalscan-app-icon.svg").write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
        'viewBox="0 0 1024 1024">\n  <title>KernalScan app icon</title>\n'
        '  <rect width="1024" height="1024" fill="#FFFFFF"/>\n'
        f"{svg_groups(s, ox, oy)}\n</svg>\n",
        "utf-8",
    )

    def render(size_w, size_h, scale, offx, offy, bg):
        W, H = size_w * SS, size_h * SS
        img = Image.new("RGBA", (W, H), bg)
        for color, polys in layers:
            layer = Image.new("L", (W, H), 0)
            d = ImageDraw.Draw(layer)
            for poly in polys:
                d.polygon(
                    [((offx + x * scale) * SS, (offy + y * scale) * SS) for x, y in poly],
                    fill=255,
                )
            img.paste(Image.new("RGBA", (W, H), (*color, 255)), (0, 0), layer)
        return img.resize((size_w, size_h), Image.LANCZOS)

    icon = render(1024, 1024, s, ox, oy, (255, 255, 255, 255)).convert("RGB")
    icon_dir = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    icon.save(icon_dir / "AppIcon-1024.png", optimize=True)

    def mark_png(height):
        sc = height / h
        return render(round(w * sc), height, sc, 0, 0, (0, 0, 0, 0))

    # Launch tile: the icon as a 96 pt rounded white tile, shown on ink.
    launch = ROOT / "ios/Runner/Assets.xcassets/LaunchMark.imageset"
    launch.mkdir(parents=True, exist_ok=True)
    for k in (1, 2, 3):
        px = 96 * k
        tile = icon.resize((px, px), Image.LANCZOS).convert("RGBA")
        m = Image.new("L", (px * SS, px * SS), 0)
        ImageDraw.Draw(m).rounded_rectangle(
            [0, 0, px * SS - 1, px * SS - 1], radius=int(px * SS * 0.225), fill=255
        )
        tile.putalpha(m.resize((px, px), Image.LANCZOS))
        tile.save(launch / f"LaunchMark@{k}x.png", optimize=True)

    assets = ROOT / "assets/images"
    for k, sub in ((1, ""), (2, "2.0x/"), (3, "3.0x/")):
        p = assets / sub
        p.mkdir(parents=True, exist_ok=True)
        mark_png(40 * k).save(p / "mark.png", optimize=True)

    sizes = [180, 120, 87, 58, 40]
    sheet = Image.new("RGB", (sum(sizes) + 20 * (len(sizes) + 1), 220), (11, 16, 21))
    x = 20
    for sz in sizes:
        sheet.paste(icon.resize((sz, sz), Image.LANCZOS), (x, 20))
        x += sz + 20
    sheet.save(out / "icon-preview-sizes.png")
    print(f"Traced {sum(len(p) for _, p in layers)} polygons; bbox {w}x{h}.")


if __name__ == "__main__":
    main()
