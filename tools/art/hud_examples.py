"""The HUD as its own code lays it out (Player/Hud, AmmoHud and the Zombies
pack's Client, run in the plain Luau command line on a stand-in for Roblox:
hud_stage.luau, hud_play.luau), drawn over a stand-in scene. Where things are
is the code's; the letters and the scene are this script's.

    python3 tools/art/hud_examples.py DIR LUAU FONT.ttf [--plain]

LUAU: the luau command line; FONT: Oswald (fonts.google.com/specimen/Oswald).
--plain: as it is before the picture is uploaded.
"""
import json
import os
import re
import subprocess
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "../..")
MODS = {
    "HudImages": "src/ReplicatedStorage/GlacierModules/HudImages.luau",
    "AmmoHud": "src/ServerScriptService/Glacier1/Player/AmmoHud.luau",
    "Hud": "src/ServerScriptService/Glacier1/Player/Hud.luau",
    "CraftHud": "src/ServerStorage/Packs/Zombies/Systems/Zombies/CraftHud.luau",
    "Client": "src/ServerStorage/Packs/Zombies/Systems/Zombies/Client.luau",
}
W, H, UP = 1280, 720, 2
SHEET = Image.open(os.path.join(ROOT, "assets/hud/hud.png")).convert("RGBA")
FONT = None


def play(luau, folder, plain):
    read = lambda p: open(os.path.join(HERE, p)).read()  # noqa: E731
    out = [read("hud_stage.luau"), "local MODS = {}"]
    for name, path in MODS.items():
        src = open(os.path.join(ROOT, path)).read()
        if name == "HudImages":
            src = re.sub(r"HudImages\.SHEET = \d+", "HudImages.SHEET = %d" % (0 if plain else 1), src)
        out.append("MODS.%s = function(require, script)\n%s\nend" % (name, src))
    out.append("do\n" + read("hud_play.luau") + "\nend")
    path = os.path.join(folder, "hud_run.luau")
    open(path, "w").write("\n".join(out))
    done = subprocess.run([luau, path], capture_output=True, text=True)
    shots = dict(re.match(r"SHOT (\w+) (.*)", line).groups() for line in done.stdout.splitlines() if line.startswith("SHOT "))
    rest = [line for line in done.stdout.splitlines() if not line.startswith("SHOT ")]
    if rest or done.stderr:
        print("\n".join(rest)[:3000], done.stderr[:3000])
    return {k: json.loads(v) for k, v in shots.items()}


def font(size):
    # (Roblox's TextSize is the line's height.)
    return ImageFont.truetype(FONT, max(4, round(size * UP / 1.482)))


def runs(node):
    """The text as (words, size, colour), its tags read."""
    base = (node["TextSize"], tuple(node["TextColor3"]))
    text = node["Text"]
    if not node.get("RichText"):
        return [(text, *base)]
    out, stack = [], [base]
    for part in re.split(r"(<[^>]+>)", text):
        if part.startswith("</"):
            stack.pop()
        elif part.startswith("<"):
            size, colour = stack[-1]
            m = re.search(r'size="(\d+)"', part)
            size = int(m[1]) if m else size
            m = re.search(r'color="#(\w{6})"', part)
            colour = tuple(int(m[1][i:i + 2], 16) / 255 for i in (0, 2, 4)) if m else colour
            stack.append((size, colour))
        elif part:
            out.append((part.replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">"), *stack[-1]))
    return out


def sequence(points, t):
    ts = [p[0] for p in points]
    if isinstance(points[0][1], list):
        return np.stack([np.interp(t, ts, [p[1][i] for p in points]) for i in range(3)], -1)
    return np.interp(t, ts, [p[1] for p in points])


def draw(canvas, node, x, y, w, h, scale):
    kids = {k["ClassName"]: k for k in node["kids"] if k["ClassName"].startswith("UI")}
    pw, ph = max(1, round(w * UP)), max(1, round(h * UP))
    layer = np.zeros((ph, pw, 4))
    solid = 1 - node["BackgroundTransparency"]
    rgb = np.array(node["BackgroundColor3"], float)[None, None]
    grad = kids.get("UIGradient")
    if solid > 0:
        a = np.full((ph, pw), solid)
        col = np.broadcast_to(rgb, (ph, pw, 3)).copy()
        if grad and grad.get("Enabled", True):
            t = (np.linspace(0, 1, ph)[:, None] if grad.get("Rotation") == 90 else np.linspace(0, 1, pw)[None]) * np.ones((ph, pw))
            if grad.get("Color"):
                col = col * sequence(grad["Color"], t)
            if isinstance(grad.get("Transparency"), list):
                a = a * (1 - sequence(grad["Transparency"], t))
        corner = kids.get("UICorner")
        if corner and corner.get("CornerRadius"):
            r = corner["CornerRadius"][0] * min(pw, ph) + corner["CornerRadius"][1] * UP * scale
            m = Image.new("L", (pw * 4, ph * 4), 0)
            ImageDraw.Draw(m).rounded_rectangle([0, 0, pw * 4 - 1, ph * 4 - 1], min(r * 4, pw * 2, ph * 2), fill=255)
            a = a * np.asarray(m.resize((pw, ph), Image.BOX), float) / 255
        layer = np.dstack([col, a])
    if node.get("Image") and node["ImageTransparency"] < 1:
        ox, oy = node["ImageRectOffset"]
        sw, sh = node["ImageRectSize"]
        pic = np.asarray(SHEET.crop((int(ox), int(oy), int(ox + sw), int(oy + sh))).resize((pw, ph), Image.LANCZOS), float) / 255
        layer = np.dstack([pic[..., :3] * np.array(node["ImageColor3"]), pic[..., 3] * (1 - node["ImageTransparency"])])
    if layer[..., 3].max() > 0:
        img = Image.fromarray((np.clip(layer, 0, 1) * 255).astype(np.uint8), "RGBA")
        cx, cy = (x + w / 2) * UP, (y + h / 2) * UP
        if node["Rotation"]:
            img = img.rotate(-node["Rotation"], expand=True, resample=Image.BICUBIC)
        over(canvas, img, round(cx - img.width / 2), round(cy - img.height / 2))
    if node["ClassName"] == "TextLabel" and node["Text"] and node["TextTransparency"] < 1:
        words = [(t, font(s * scale), c) for t, s, c in runs(node)]
        wide = sum(f.getlength(t) for t, f, _ in words)
        align = node.get("TextXAlignment", "Center")
        at = {"Left": x * UP, "Right": (x + w) * UP - wide}.get(align, (x + w / 2) * UP - wide / 2)
        big = max(f.size for _, f, _ in words)
        base = {"Top": y * UP + big * 1.1}.get(node.get("TextYAlignment", "Center"), (y + h / 2) * UP + big * 0.40)
        for part, kind in ((0, "stroke"), (1, "fill")):
            mask = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
            d = ImageDraw.Draw(mask)
            px = at
            for t, f, c in words:
                if kind == "stroke":
                    a = int(255 * (1 - node["TextStrokeTransparency"]) * (1 - node["TextTransparency"]))
                    if a > 0:
                        d.text((px, base), t, font=f, anchor="ls", fill=(0, 0, 0, a), stroke_width=UP, stroke_fill=(0, 0, 0, a))
                else:
                    d.text((px, base), t, font=f, anchor="ls", fill=tuple(int(v * 255) for v in c) + (int(255 * (1 - node["TextTransparency"])),))
                px += f.getlength(t)
            canvas.alpha_composite(mask)


def over(canvas, img, x, y):
    x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + img.width, canvas.width), min(y + img.height, canvas.height)
    if x1 > x0 and y1 > y0:
        canvas.alpha_composite(img.crop((x0 - x, y0 - y, x1 - x, y1 - y)), (x0, y0))


def place(node, px, py, pw, ph, scale, out, order):
    """Where each is, as Roblox puts it: `out` gets (z, order, node, box)."""
    own = next((k["Scale"] for k in node["kids"] if k["ClassName"] == "UIScale"), 1)
    pos, size, anchor = node["Position"], node["Size"], node["AnchorPoint"]
    s = scale * own
    w, h = size[0] * pw + size[1] * s if own == 1 else (size[0] * pw + size[1] * scale) * own, size[2] * ph + size[3] * s if own == 1 else (size[2] * ph + size[3] * scale) * own
    if node.get("AutomaticSize") in ("X", "XY") and node["ClassName"] == "TextLabel":
        w = max(w, sum(font(z).getlength(t) for t, z, _ in runs(node)) / UP)
    x = px + pos[0] * pw + pos[1] * scale - anchor[0] * w
    y = py + pos[2] * ph + pos[3] * scale - anchor[1] * h
    inside(node, x, y, w, h, s, out, order)


def inside(node, x, y, w, h, s, out, order):
    order.append(0)
    out.append((node["ZIndex"], len(order), node, (x, y, w, h, s)))
    kids = [k for k in node["kids"] if not k["ClassName"].startswith("UI")]
    lay = next((k for k in node["kids"] if k["ClassName"] == "UIListLayout"), None)
    if not lay:
        for k in kids:
            place(k, x, y, w, h, s, out, order)
        return
    kids.sort(key=lambda k: k["LayoutOrder"])
    pad = (lay.get("Padding") or [0, 0])[1] * s
    across = lay.get("FillDirection") == "Horizontal"
    boxes = [((k["Size"][0] * w + k["Size"][1] * s), (k["Size"][2] * h + k["Size"][3] * s)) for k in kids]
    total = sum(b[0 if across else 1] for b in boxes) + pad * max(len(kids) - 1, 0)
    ha, va = lay.get("HorizontalAlignment", "Left"), lay.get("VerticalAlignment", "Top")
    at = {"Center": (w - total) / 2, "Right": w - total}.get(ha, 0) if across else {"Center": (h - total) / 2, "Bottom": h - total}.get(va, 0)
    for k, (bw, bh) in zip(kids, boxes):
        if across:
            inside(k, x + at, y + {"Center": (h - bh) / 2, "Bottom": h - bh}.get(va, 0), bw, bh, s, out, order)
        else:
            inside(k, x + {"Center": (w - bw) / 2, "Right": w - bw}.get(ha, 0), y + at, bw, bh, s, out, order)
        at += (bw if across else bh) + pad


def scene(dark):
    """Something to be over: a street or a ruin, out of focus."""
    rng = np.random.default_rng(5 if dark else 8)
    w, h = W * UP // 8, H * UP // 8
    yy, xx = np.mgrid[0:h, 0:w] / np.array([h, w])[:, None, None]
    sky, ground = (np.array([.13, .16, .20]), np.array([.10, .095, .08])) if dark else (np.array([.66, .72, .76]), np.array([.40, .37, .31]))
    img = np.where((yy < .52)[..., None], sky * (1.15 - .5 * yy[..., None]), ground * (.7 + .7 * yy[..., None]))
    for _ in range(16):
        x, wide, top = rng.uniform(-.1, 1), rng.uniform(.05, .18), rng.uniform(.12, .45)
        on = (xx > x) & (xx < x + wide) & (yy > top) & (yy < .56 + rng.uniform(0, .05))
        img[on] = img[on] * .35 + (sky * .3 + ground * .4) * rng.uniform(.5, 1.1)
    img = img * (1 + (rng.random((h, w, 1)) - .5) * .10)
    pic = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((W * UP, H * UP), Image.BICUBIC)
    return pic.convert("RGBA")


def picture(guis, dark):
    canvas = scene(dark)
    for g in sorted(guis, key=lambda g: g.get("DisplayOrder", 0)):
        out, order = [], []
        for k in g["kids"]:
            place(k, 0, 0, W, H, 1, out, order)
        for _, _, node, box in sorted(out, key=lambda o: (o[0], o[1])):
            draw(canvas, node, *box)
    return canvas.convert("RGB")


def main():
    global FONT
    folder, luau, FONT = sys.argv[1:4]
    plain = "--plain" in sys.argv
    os.makedirs(folder, exist_ok=True)
    shots = play(luau, folder, plain)
    for name, guis in shots.items():
        picture(guis, name.startswith("round")).save(os.path.join(folder, name + ("_plain" if plain else "") + ".png"))
    print("drew", ", ".join(shots), "in", folder)


if __name__ == "__main__":
    main()
