#!/usr/bin/env python3
"""Render keluaran terminal ber-ANSI menjadi PNG bergaya jendela terminal.

Dipakai oleh scripts/make-previews.sh untuk membuat gambar dokumentasi.

    python3 scripts/ansi2png.py --title "fisio sehat" --cmd "fisio sehat" in.ansi out.png

Butuh: Pillow dan font monospace (JetBrains Mono disarankan).
"""
import argparse
import os
import re
import sys
import unicodedata

from PIL import Image, ImageDraw, ImageFilter, ImageFont

# Tema gelap (selaras dengan logo)
BG = (13, 17, 27)
FG = (226, 232, 240)
TITLE_BG = (22, 28, 41)
BORDER = (40, 52, 72)
PAGE_TOP = (18, 30, 50)
PAGE_BOTTOM = (6, 10, 18)

ANSI16 = [
    (30, 30, 30), (248, 113, 113), (74, 222, 128), (251, 191, 36),
    (96, 165, 250), (192, 132, 252), (45, 212, 191), (226, 232, 240),
    (100, 116, 139), (252, 165, 165), (134, 239, 172), (253, 224, 71),
    (147, 197, 253), (216, 180, 254), (94, 234, 212), (255, 255, 255),
]

# Penyesuaian palet 256 agar lebih lembut di gambar
OVERRIDE = {
    43: (45, 212, 191), 78: (74, 222, 128), 79: (52, 211, 153), 221: (251, 191, 36),
    203: (248, 113, 113), 75: (96, 165, 250), 176: (216, 160, 245), 244: (128, 140, 160),
    255: (241, 245, 249), 215: (253, 164, 95), 240: (71, 85, 105),
}


def xterm256(n):
    if n in OVERRIDE:
        return OVERRIDE[n]
    if n < 16:
        return ANSI16[n]
    if n < 232:
        n -= 16
        steps = [0, 95, 135, 175, 215, 255]
        return (steps[n // 36], steps[(n // 6) % 6], steps[n % 6])
    v = 8 + (n - 232) * 10
    return (v, v, v)


SGR = re.compile(r"\x1b\[([0-9;]*)m")
OTHER = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


def parse(text):
    """Hasilkan daftar baris; tiap baris = daftar (teks, fg, bold, dim)."""
    lines = []
    fg, bold, dim = None, False, False
    for raw in text.split("\n"):
        raw = OTHER.sub(lambda m: m.group(0) if m.group(0).endswith("m") else "", raw)
        segs, pos = [], 0
        for m in SGR.finditer(raw):
            if m.start() > pos:
                segs.append((raw[pos:m.start()], fg, bold, dim))
            codes = [int(c) if c else 0 for c in m.group(1).split(";")] if m.group(1) else [0]
            i = 0
            while i < len(codes):
                c = codes[i]
                if c == 0:
                    fg, bold, dim = None, False, False
                elif c == 1:
                    bold = True
                elif c == 2:
                    dim = True
                elif c == 22:
                    bold = dim = False
                elif c == 39:
                    fg = None
                elif 30 <= c <= 37:
                    fg = ANSI16[c - 30]
                elif 90 <= c <= 97:
                    fg = ANSI16[c - 90 + 8]
                elif c == 38 and i + 2 < len(codes) and codes[i + 1] == 5:
                    fg = xterm256(codes[i + 2])
                    i += 2
                elif c == 38 and i + 4 < len(codes) and codes[i + 1] == 2:
                    fg = tuple(codes[i + 2:i + 5])
                    i += 4
                i += 1
            pos = m.end()
        if pos < len(raw):
            segs.append((raw[pos:], fg, bold, dim))
        lines.append(segs)
    while lines and not "".join(s[0] for s in lines[-1]).strip():
        lines.pop()
    while lines and not "".join(s[0] for s in lines[0]).strip():
        lines.pop(0)
    return lines


def find_font(names):
    dirs = [os.path.expanduser("~/.local/share/fonts"), "/usr/share/fonts", "/usr/local/share/fonts"]
    for name in names:
        for d in dirs:
            for root, _, files in os.walk(d):
                if name in files:
                    return os.path.join(root, name)
    return None


# Karakter blok kuadran: A=kiri-atas B=kanan-atas C=kiri-bawah D=kanan-bawah
QUADS = {
    "▘": "A", "▝": "B", "▖": "C", "▗": "D", "▀": "AB", "▄": "CD", "▌": "AC", "▐": "BD",
    "▛": "ABC", "▜": "ABD", "▙": "ACD", "▟": "BCD", "▚": "AD", "▞": "BC", "█": "ABCD",
}


def char_width(ch):
    if unicodedata.east_asian_width(ch) in ("W", "F"):
        return 2
    if ord(ch) >= 0x1F300:
        return 2
    return 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("input")
    ap.add_argument("output")
    ap.add_argument("--title", default="fisio")
    ap.add_argument("--cmd", default="")
    ap.add_argument("--cols", type=int, default=0)
    ap.add_argument("--size", type=int, default=30)
    args = ap.parse_args()

    regular = find_font(["JetBrainsMonoNerdFontMono-Regular.ttf", "JetBrainsMono-Regular.ttf", "DejaVuSansMono.ttf"])
    boldf = find_font(["JetBrainsMonoNerdFontMono-Bold.ttf", "JetBrainsMono-Bold.ttf", "DejaVuSansMono-Bold.ttf"])
    fallback = find_font(["DejaVuSansMono.ttf"])
    if not regular:
        sys.exit("Font monospace tidak ditemukan")
    size = args.size
    f_reg = ImageFont.truetype(regular, size)
    f_bold = ImageFont.truetype(boldf or regular, size)
    f_fb = ImageFont.truetype(fallback, size) if fallback else f_reg

    with open(args.input, encoding="utf-8") as fh:
        text = fh.read()
    lines = parse(text)
    if args.cmd:
        prompt = [("❯ ", (45, 212, 191), True, False), (args.cmd, FG, True, False)]
        lines = [prompt, []] + lines

    cw = round(f_reg.getlength("M"))
    lh = round(size * 1.42)
    cols = args.cols or max(sum(char_width(c) for s in ln for c in s[0]) for ln in lines) + 2
    pad_x, pad_y, title_h = 44, 34, 62
    term_w = cols * cw + pad_x * 2
    term_h = len(lines) * lh + pad_y * 2 + title_h
    margin = 70
    W, H = term_w + margin * 2, term_h + margin * 2

    # Latar halaman bergradasi
    page = Image.new("RGB", (W, H), PAGE_BOTTOM)
    pd = ImageDraw.Draw(page)
    for y in range(H):
        t = y / max(1, H - 1)
        pd.line([(0, y), (W, y)], fill=tuple(int(PAGE_TOP[i] * (1 - t) + PAGE_BOTTOM[i] * t) for i in range(3)))

    # Bayangan
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([margin, margin + 18, margin + term_w, margin + term_h + 18], 22, fill=(0, 0, 0, 170))
    shadow = shadow.filter(ImageFilter.GaussianBlur(26))
    page = Image.alpha_composite(page.convert("RGBA"), shadow)

    # Jendela
    win = Image.new("RGBA", (term_w, term_h), (0, 0, 0, 0))
    wd = ImageDraw.Draw(win)
    wd.rounded_rectangle([0, 0, term_w - 1, term_h - 1], 18, fill=BG, outline=BORDER, width=2)
    wd.rounded_rectangle([1, 1, term_w - 2, title_h], 17, fill=TITLE_BG)
    wd.rectangle([1, title_h - 18, term_w - 2, title_h], fill=TITLE_BG)
    wd.line([(1, title_h), (term_w - 2, title_h)], fill=BORDER, width=2)
    for i, col in enumerate([(248, 113, 113), (251, 191, 36), (52, 211, 153)]):
        cx, cy = 34 + i * 30, title_h // 2
        wd.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], fill=col)
    tf = ImageFont.truetype(regular, int(size * 0.78))
    tw = wd.textlength(args.title, font=tf)
    wd.text(((term_w - tw) / 2, title_h / 2), args.title, font=tf, fill=(148, 163, 184), anchor="lm")

    y = title_h + pad_y
    for ln in lines:
        x = pad_x
        is_bar = "░" in "".join(t[0] for t in ln)
        for seg_text, fg, bold, dim in ln:
            color = fg or FG
            if dim:
                color = tuple(int(c * 0.55 + BG[i] * 0.45) for i, c in enumerate(color))
            font = f_bold if bold else f_reg
            for ch in seg_text:
                w = char_width(ch)
                if ch != " ":
                    use = font
                    if font.getmask(ch).getbbox() is None and f_fb is not font:
                        use = f_fb
                    # Elemen blok digambar sebagai persegi agar menyambung rapi
                    if ch in "█░" and is_bar:
                        if ch == "█":
                            wd.rectangle([x, y + 5, x + cw - 1, y + lh - 7], fill=color)
                        else:
                            wd.rectangle([x + 1, y + 7, x + cw - 2, y + lh - 9], fill=tuple(int(c * 0.45 + BG[i] * 0.55) for i, c in enumerate(color)))
                    elif ch in QUADS:
                        hx, hy = cw / 2, lh / 2
                        for q in QUADS[ch]:
                            qx = x + (hx if q in "BD" else 0)
                            qy = y + (hy if q in "CD" else 0)
                            wd.rectangle([qx, qy, qx + hx - 0.5, qy + hy - 0.5], fill=color)
                    else:
                        wd.text((x, y + lh / 2), ch, font=use, fill=color, anchor="lm")
                x += cw * w
        y += lh

    page.alpha_composite(win, (margin, margin))
    page.convert("RGB").save(args.output, optimize=True)


if __name__ == "__main__":
    main()
