#!/usr/bin/env python3
"""Generate Neko Storage app icon + preview mockups (original art, PIL only)."""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
REG = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

def font(size, bold=False):
    return ImageFont.truetype(BOLD if bold else REG, size)

def gradient(w, h, top=(13, 15, 31), mid=(26, 18, 51), bot=(8, 26, 36)):
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        t = y / max(1, h - 1)
        if t < 0.55:
            s = t / 0.55
            c = tuple(int(top[i] + (mid[i] - top[i]) * s) for i in range(3))
        else:
            s = (t - 0.55) / 0.45
            c = tuple(int(mid[i] + (bot[i] - mid[i]) * s) for i in range(3))
        for x in range(0, w, 4):
            for dx in range(4):
                if x + dx < w:
                    px[x + dx, y] = c
    return img

def card(draw, box, radius=36, fill=(30, 34, 58, 255), outline=(95, 105, 145, 255)):
    draw.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=2)

def bar(draw, x, y, w, frac, h=22, color=(115, 217, 255)):
    draw.rounded_rectangle([x, y, x + w, y + h], radius=h // 2, fill=(54, 60, 88, 255))
    draw.rounded_rectangle([x, y, x + max(h, int(w * frac)), y + h], radius=h // 2, fill=color + (255,))

def text(draw, xy, s, size=34, bold=False, color=(255, 255, 255), anchor=None):
    draw.text(xy, s, font=font(size, bold), fill=color, anchor=anchor)

def wrap(draw, s, size, max_w, bold=False):
    words, lines, cur = s.split(), [], ""
    f = font(size, bold)
    for word in words:
        trial = (cur + " " + word).strip()
        if draw.textlength(trial, font=f) <= max_w:
            cur = trial
        else:
            lines.append(cur); cur = word
    if cur:
        lines.append(cur)
    return lines

def cat_head(draw, cx, cy, r, color=(115, 217, 255, 255)):
    # ears
    draw.polygon([(cx - r * 0.78, cy - r * 0.45), (cx - r * 0.95, cy - r * 1.15),
                  (cx - r * 0.25, cy - r * 0.82)], fill=color)
    draw.polygon([(cx + r * 0.78, cy - r * 0.45), (cx + r * 0.95, cy - r * 1.15),
                  (cx + r * 0.25, cy - r * 0.82)], fill=color)
    draw.ellipse([cx - r, cy - r * 0.85, cx + r, cy + r * 0.85], fill=color)
    # eyes (dark)
    er = r * 0.13
    for ex in (cx - r * 0.38, cx + r * 0.38):
        draw.ellipse([ex - er, cy - r * 0.18 - er, ex + er, cy - r * 0.18 + er],
                     fill=(10, 14, 28, 255))
    # nose
    draw.polygon([(cx - r * 0.12, cy + r * 0.22), (cx + r * 0.12, cy + r * 0.22),
                  (cx, cy + r * 0.38)], fill=(10, 14, 28, 255))

def make_icon():
    img = gradient(1024, 1024)
    overlay = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    card(d, [92, 92, 932, 932], radius=210, fill=(255, 255, 255, 26),
         outline=(255, 255, 255, 90))
    cat_head(d, 512, 430, 215)
    # storage bars under cat
    for i, frac in enumerate([0.82, 0.55, 0.30]):
        y = 720 + i * 62
        bar(d, 252, y, 520, frac, h=34,
            color=[(115, 217, 255), (191, 140, 255), (120, 255, 190)][i])
    img = Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")
    out = os.path.join(ROOT, "NekoStorage/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png")
    img.save(out)
    print("icon", out, img.size)

W, H = 1080, 1440

def screen(title, subtitle):
    img = gradient(W, H).convert("RGBA")
    d = ImageDraw.Draw(img)
    text(d, (56, 48), title, 58, True)
    text(d, (56, 122), subtitle, 30, color=(200, 210, 230))
    # tab bar
    d.rounded_rectangle([36, H - 118, W - 36, H - 30], radius=40,
                        fill=(20, 24, 44, 220), outline=(95, 105, 145, 255), width=2)
    tabs = ["Dashboard", "Sandbox", "Folder", "Photos", "Report"]
    for i, tab in enumerate(tabs):
        cx = 140 + i * 200
        active = tab.lower() in title.lower() or (title == "Force Delete" and tab == "Sandbox")
        text(d, (cx, H - 74), tab, 27, active,
             (115, 217, 255) if active else (170, 180, 200), anchor="mm")
    text(d, (W - 56, 48), "PREVIEW", 26, True, (255, 200, 90), anchor="ra")
    return img, d

def stat(d, x, y, label, value, w=880):
    text(d, (x, y), label, 31, color=(205, 214, 235))
    text(d, (x + w, y), value, 31, True, anchor="ra")
    return y + 52

def save(img, name):
    path = os.path.join(ROOT, "previews", name)
    img.convert("RGB").save(path)
    print("preview", path, img.size)

def preview_dashboard():
    img, d = screen("Dashboard", "Neko Storage - what is eating your storage?")
    card(d, [48, 196, W - 48, 560])
    text(d, (88, 232), "Device Storage", 38, True)
    text(d, (88, 292), "38.4 GB free", 66, True)
    text(d, (W - 88, 316), "84.9% used", 36, True, (115, 217, 255), anchor="ra")
    bar(d, 88, 392, W - 176, 0.849, h=26)
    y = 448
    y = stat(d, 88, y, "Total capacity", "256 GB", W - 176)
    stat(d, 88, y, "Used", "217.6 GB", W - 176)
    card(d, [48, 596, W - 48, 1092])
    text(d, (88, 632), "All Apps - The Honest Truth", 38, True)
    y = 692
    for line in wrap(d, "iOS does not let any sideloaded app list other apps. "
                        "The complete per-app list is built into iOS:", 31, W - 176):
        text(d, (88, y), line, 31, color=(225, 232, 245)); y += 42
    y += 10
    for i, step in enumerate(["Open Settings", "Tap General", "Tap iPad Storage",
                              "Every app: App Size + Documents & Data"]):
        d.ellipse([88, y, 132, y + 44], fill=(115, 217, 255, 255))
        text(d, (110, y + 22), str(i + 1), 28, True, (0, 0, 0), anchor="mm")
        text(d, (152, y + 4), step, 32)
        y += 54
    d.rounded_rectangle([88, y + 4, W - 88, y + 70], radius=22, fill=(48, 54, 82, 255))
    text(d, (W // 2, y + 37), "Open This App's Settings", 32, True, anchor="mm")
    card(d, [48, 1116, W - 48, 1296])
    text(d, (88, 1144), "My App Sandbox", 36, True)
    stat(d, 88, 1196, "Sandbox total", "1.24 GB", W - 176)
    stat(d, 88, 1246, "Photos (estimated)", "48.2 GB", W - 176)
    save(img, "NekoStorage_Preview_01_Dashboard.png")

def file_rows(d, y, rows, select=False):
    for name, meta, size, checked in rows:
        x = 88
        if select:
            if checked:
                d.ellipse([x, y + 8, x + 44, y + 52], fill=(255, 77, 82, 255))
                text(d, (x + 22, y + 30), "✓", 30, True, anchor="mm")
            else:
                d.ellipse([x, y + 8, x + 44, y + 52], outline=(200, 208, 228, 255), width=3)
            x += 68
        text(d, (x, y), name, 32, True)
        text(d, (x, y + 44), meta, 26, color=(175, 186, 210))
        text(d, (W - 88, y + 6), size, 32, True, anchor="ra")
        y += 104
        d.line([88, y - 14, W - 88, y - 14], fill=(70, 76, 105, 255), width=2)
    return y

def preview_sandbox():
    img, d = screen("Sandbox", "This app only - Documents, Library, Caches, tmp, bundle")
    card(d, [48, 196, W - 48, 684])
    text(d, (88, 232), "Areas", 38, True)
    y = 300
    for name, size, frac in [("Documents", "842 MB", 0.68), ("Library", "318 MB", 0.26),
                             ("Library / Caches", "204 MB", 0.17), ("Temporary (tmp)", "96 MB", 0.08),
                             ("App Bundle (read-only)", "18 MB", 0.02)]:
        text(d, (88, y), name, 31)
        text(d, (W - 88, y), size, 31, True, anchor="ra")
        bar(d, 88, y + 44, W - 176, frac, h=14)
        y += 76
    card(d, [48, 712, W - 48, 1296])
    text(d, (88, 744), "Largest files (100)", 38, True)
    text(d, (W - 88, 748), "Select", 32, True, (115, 217, 255), anchor="ra")
    file_rows(d, 814, [
        ("guest-app-data.zip", "[Documents] backups/guest-app-data.zip", "412 MB", False),
        ("video-cache-003.mp4", "[Caches] media/video-cache-003.mp4", "188 MB", False),
        ("export-2026.mov", "[Documents] exports/export-2026.mov", "156 MB", False),
        ("tmp-download.part", "[Temporary] tmp-download.part", "92 MB", False),
    ])
    save(img, "NekoStorage_Preview_02_Sandbox.png")

def preview_folder():
    img, d = screen("Folder", "Any folder you pick in Files - progress + cancel")
    card(d, [48, 196, W - 48, 520])
    text(d, (88, 232), "Downloads", 40, True)
    y = 300
    y = stat(d, 88, y, "Total size", "12.8 GB", W - 176)
    y = stat(d, 88, y, "Files / Folders", "1,284 / 96", W - 176)
    stat(d, 88, y, "Duplicate candidate groups", "14", W - 176)
    card(d, [48, 556, W - 48, 964])
    text(d, (88, 592), "By category", 38, True)
    y = 660
    for name, size, frac in [("Video", "7.9 GB", 0.62), ("Apps / IPA", "3.1 GB", 0.24),
                             ("Archives", "1.2 GB", 0.10), ("Images", "412 MB", 0.03)]:
        text(d, (88, y), name, 31)
        text(d, (W - 88, y), size, 31, True, anchor="ra")
        bar(d, 88, y + 44, W - 176, frac, h=14)
        y += 76
    card(d, [48, 992, W - 48, 1296])
    text(d, (88, 1024), "Duplicate Candidates", 38, True)
    text(d, (88, 1084), "movie-backup.mp4 - 3 copies - 1.4 GB each", 31)
    text(d, (88, 1136), "Candidates only (same name + size).", 28, color=(255, 200, 90))
    d.rounded_rectangle([88, 1192, 420, 1264], radius=36, fill=(48, 54, 82, 255))
    text(d, (254, 1228), "Verify SHA-256", 30, True, (115, 217, 255), anchor="mm")
    save(img, "NekoStorage_Preview_03_Folder.png")

def preview_photos():
    img, d = screen("Photos", "Estimated sizes - largest items, totals by year")
    card(d, [48, 196, W - 48, 540])
    text(d, (88, 232), "Library Totals", 38, True)
    y = 300
    y = stat(d, 88, y, "Photos", "8,412", W - 176)
    y = stat(d, 88, y, "Videos", "936", W - 176)
    stat(d, 88, y, "Estimated total", "48.2 GB", W - 176)
    card(d, [48, 576, W - 48, 1276])
    text(d, (88, 612), "Largest items (50)", 38, True)
    text(d, (W - 88, 616), "Select", 32, True, (115, 217, 255), anchor="ra")
    file_rows(d, 682, [
        ("Video - 4K 60fps", "21 Dec 2026 - 3840x2160 - 12:48", "est. 3.8 GB", False),
        ("Video", "18 Dec 2026 - 3840x2160 - 6:12", "est. 1.9 GB", False),
        ("Live Photo", "02 Dec 2026 - 4032x3024", "est. 84 MB", False),
        ("Screenshot", "30 Nov 2026 - 2048x2732", "est. 12 MB", False),
    ])
    text(d, (88, 1130), "Force Delete goes to Recently Deleted (30 days).", 28,
         color=(255, 200, 90))
    text(d, (88, 1178), "Empty it in Photos to fully reclaim storage.", 28,
         color=(255, 200, 90))
    save(img, "NekoStorage_Preview_04_Photos.png")

def preview_force_delete():
    img, d = screen("Force Delete", "Multi-select - one confirmation - batch delete")
    card(d, [48, 196, W - 48, 1010])
    text(d, (88, 232), "Largest files (100)", 38, True)
    text(d, (W - 88, 236), "Done", 32, True, (115, 217, 255), anchor="ra")
    for i, label in enumerate(["Select All", "Deselect"]):
        x = 88 + i * 240
        d.rounded_rectangle([x, 300, x + 220, 364], radius=32, fill=(48, 54, 82, 255))
        text(d, (x + 110, 332), label, 29, True, anchor="mm")
    text(d, (W - 88, 316), "3 selected - 756 MB", 30, True, anchor="ra")
    file_rows(d, 404, [
        ("guest-app-data.zip", "[Documents] backups/", "412 MB", True),
        ("video-cache-003.mp4", "[Caches] media/", "188 MB", True),
        ("export-2026.mov", "[Documents] exports/", "156 MB", True),
        ("NekoStorage (bundle)", "Locked - app bundle cannot be deleted", "18 MB", False),
    ], select=True)
    d.rounded_rectangle([48, 1046, W - 48, 1150], radius=28, fill=(255, 77, 82, 255))
    text(d, (W // 2, 1098), "Force Delete 3 Items - 756 MB", 38, True, anchor="mm")
    card(d, [48, 1186, W - 48, 1276])
    text(d, (88, 1216), "Force Clear All (Caches + Temporary) also in Sandbox tab.", 28,
         color=(225, 232, 245))
    save(img, "NekoStorage_Preview_05_ForceDelete.png")

if __name__ == "__main__":
    os.makedirs(os.path.join(ROOT, "previews"), exist_ok=True)
    make_icon()
    preview_dashboard()
    preview_sandbox()
    preview_folder()
    preview_photos()
    preview_force_delete()
