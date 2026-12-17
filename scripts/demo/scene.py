"""Draws the PlugGuard demo video frames. Usage: scene.py ALARM_PNG MENU_PNG OUT_RAW_DIR? -> writes raw RGB frames to stdout."""
import math, sys, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ALARM_PNG, MENU_PNG = sys.argv[1], sys.argv[2]
BW, BH = 1920, 1080          # drawing canvas
OW, OH = 1280, 720           # output size
FPS = 24
DUR = 28.0
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
REG = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
_fc = {}
def font(sz, bold=True):
    k = (sz, bold)
    if k not in _fc: _fc[k] = ImageFont.truetype(BOLD if bold else REG, sz)
    return _fc[k]

def lerp(a, b, t): return a + (b - a) * t
def clamp(t): return max(0.0, min(1.0, t))
def ease(t): t = clamp(t); return t * t * (3 - 2 * t)
def seg(t, a, b): return clamp((t - a) / (b - a))

COUNTER_Y = 780
LAPTOP = (760, 470, 1160, 760)        # lid outer box
SCREEN = (776, 486, 1144, 744)
OUTLET = (1690, 560, 1760, 660)
PLUG_HOME = (1725, 612)
DOOR = (90, 250, 330, 780)
GUY_SEAT = (470, COUNTER_Y)
THIEF_X = 1530

# ---------- static assets ----------
alarm_full = Image.open(ALARM_PNG).convert("RGB").resize((BW, BH), Image.LANCZOS)
alarm_dark_full = Image.blend(alarm_full, Image.new("RGB", (BW, BH), (110, 0, 0)), 0.45)
sw, sh = SCREEN[2] - SCREEN[0], SCREEN[3] - SCREEN[1]
alarm_small = alarm_full.resize((sw, sh), Image.LANCZOS)
alarm_small_dark = alarm_dark_full.resize((sw, sh), Image.LANCZOS)

menu_src = Image.open(MENU_PNG).convert("RGBA")
MENU_SCALE = 0.62
menu_img = menu_src.resize((int(menu_src.width * MENU_SCALE), int(menu_src.height * MENU_SCALE)), Image.LANCZOS)
ARM_ROW_Y = int(303 * MENU_SCALE)       # "Arm" row in the screenshot
ARM_ROW_X = int(240 * MENU_SCALE)
MENU_TOP_PAD = int(150 * MENU_SCALE)     # transparent/shadow margin above the menu

def make_desktop(w, h):
    im = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / h
        d.line([(0, y), (w, y)], fill=(int(40 + 70 * t), int(80 + 80 * t), int(165 + 60 * t)))
    d.ellipse((-w * 0.15, h * 0.6, w * 0.75, h * 1.7), fill=(72, 142, 122))
    d.ellipse((w * 0.35, h * 0.68, w * 1.3, h * 1.75), fill=(56, 120, 104))
    return im

DESKTOP_FULL = make_desktop(BW, BH)

def menubar(im, lock_filled):
    d = ImageDraw.Draw(im, "RGBA")
    d.rectangle((0, 0, BW, 44), fill=(240, 242, 246, 235))
    d.text((24, 9), "Pages    File    Edit    View    Window", font=font(22, False), fill=(30, 30, 35))
    d.text((BW - 140, 9), "10:42", font=font(22, False), fill=(30, 30, 35))
    # wifi + battery glyphs
    d.rounded_rectangle((BW - 260, 14, BW - 218, 32), 4, outline=(30, 30, 35), width=2)
    d.rectangle((BW - 256, 18, BW - 228, 28), fill=(30, 30, 35))
    for r in (8, 14, 20):
        d.arc((BW - 330 - r, 34 - r, BW - 330 + r, 34 + r), 225, 315, fill=(30, 30, 35), width=3)
    lock_padlock(d, BW - 640, 12, 1.0, filled=lock_filled)
    return d

def lock_padlock(d, x, y, s, filled=True, color=(30, 30, 35)):
    d.arc((x + 3 * s, y, x + 17 * s, y + 18 * s), 180, 360, fill=color, width=int(3 * s))
    if not filled:
        d.arc((x + 3 * s, y - 6 * s, x + 17 * s, y + 12 * s), 180, 300, fill=color, width=int(3 * s))
    d.rounded_rectangle((x, y + 9 * s, x + 20 * s, y + 22 * s), int(3 * s), fill=color)

def lock_screen_full():
    im = DESKTOP_FULL.filter(ImageFilter.GaussianBlur(30))
    im = Image.blend(im, Image.new("RGB", (BW, BH), (10, 15, 30)), 0.35)
    d = ImageDraw.Draw(im)
    for txt, f, y in (("Thursday, December 17", font(40, False), 150), ("10:42", font(190), 200)):
        tw = d.textlength(txt, font=f); d.text(((BW - tw) / 2, y), txt, font=f, fill=(255, 255, 255))
    d.ellipse((BW / 2 - 60, 640, BW / 2 + 60, 760), fill=(235, 235, 240))
    d.text((BW / 2 - 28, 668), "😀" if False else "", font=font(40))
    txt = "Touch ID or Enter Password"
    tw = d.textlength(txt, font=font(30, False)); d.text(((BW - tw) / 2, 790), txt, font=font(30, False), fill=(230, 230, 235))
    return im

LOCK_FULL = lock_screen_full()
LOCK_SMALL = LOCK_FULL.resize((sw, sh), Image.LANCZOS)
DESK_SMALL = make_desktop(sw, sh)
ImageDraw.Draw(DESK_SMALL).rectangle((0, 0, sw, 12), fill=(240, 242, 246))
def disarmed_small():
    im = DESK_SMALL.copy(); d = ImageDraw.Draw(im)
    cx, cy, r = sw // 2, sh // 2 - 10, 60
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(52, 199, 89))
    d.line([(cx - 28, cy + 2), (cx - 8, cy + 24), (cx + 30, cy - 20)], fill="white", width=14, joint="curve")
    tw = d.textlength("Disarmed", font=font(26)); d.text((cx - tw / 2, cy + r + 12), "Disarmed", font=font(26), fill="white")
    return im
DISARMED_SMALL = disarmed_small()
# typing doc on small screen
DOC_SMALL = Image.new("RGB", (sw, sh), (250, 250, 252))
_dd = ImageDraw.Draw(DOC_SMALL)
_dd.rectangle((0, 0, sw, 12), fill=(232, 234, 238))
for i in range(9):
    _dd.rounded_rectangle((30, 40 + i * 22, 30 + [300, 280, 310, 220, 290, 300, 260, 180, 240][i], 50 + i * 22), 4, fill=(190, 194, 204))

def make_background():
    im = Image.new("RGB", (BW, BH), (245, 228, 200))
    d = ImageDraw.Draw(im)
    # wainscot stripe
    d.rectangle((0, 640, BW, 780), fill=(214, 186, 150))
    for x in range(0, BW, 80):
        d.line([(x, 640), (x, 780)], fill=(200, 170, 134), width=3)
    # window
    d.rounded_rectangle((420, 90, 720, 380), 12, fill="white")
    d.rectangle((436, 106, 704, 364), fill=(176, 218, 245))
    d.ellipse((610, 130, 680, 200), fill=(255, 224, 110))
    d.line([(570, 106), (570, 364)], fill="white", width=10)
    d.line([(436, 235), (704, 235)], fill="white", width=10)
    # menu board
    d.rounded_rectangle((1250, 90, 1620, 380), 14, fill=(46, 52, 48))
    d.text((1300, 112), "CAFÉ", font=font(46), fill=(250, 240, 220))
    for i, (a, b) in enumerate((("Latte", "4.50"), ("Cold brew", "4.00"), ("Croissant", "3.25"))):
        d.text((1290, 190 + i * 56), a, font=font(30, False), fill=(235, 225, 205))
        d.text((1510, 190 + i * 56), b, font=font(30, False), fill=(235, 225, 205))
    # lamps
    for x in (960, 1450):
        d.line([(x, 0), (x, 50)], fill=(60, 60, 60), width=5)
        d.pieslice((x - 60, 20, x + 60, 120), 180, 360, fill=(52, 120, 110))
    # outlet
    d.rounded_rectangle(OUTLET, 10, fill=(252, 252, 250), outline=(196, 190, 180), width=3)
    d.rounded_rectangle((1708, 590, 1716, 610), 3, fill=(60, 60, 60))
    d.rounded_rectangle((1734, 590, 1742, 610), 3, fill=(60, 60, 60))
    return im

BG = make_background()

def draw_door(d, open_amt):
    x0, y0, x1, y1 = DOOR
    d.rectangle((x0 - 14, y0 - 14, x1 + 14, y1), fill=(150, 110, 75))
    d.rectangle((x0, y0, x1, y1), fill=(40, 36, 34))
    w = (x1 - x0) * (1 - 0.85 * open_amt)
    d.rectangle((x0, y0, x0 + w, y1), fill=(196, 146, 98))
    if open_amt < 0.5:
        d.rounded_rectangle((x0 + w * 0.5 - 50, y0 + 40, x0 + w * 0.5 + 50, y0 + 100), 10, fill=(255, 255, 255))
        d.text((x0 + w * 0.5 - 34, y0 + 46), "WC", font=font(40), fill=(40, 40, 40))
        d.ellipse((x0 + w - 40, y0 + 270, x0 + w - 20, y0 + 290), fill=(230, 200, 80))

def draw_counter(d):
    d.rectangle((0, COUNTER_Y, BW, COUNTER_Y + 36), fill=(170, 114, 72))
    d.rectangle((0, COUNTER_Y + 36, BW, BH), fill=(124, 80, 52))
    for x in range(60, BW, 240):
        d.rectangle((x, COUNTER_Y + 70, x + 180, BH - 40), outline=(108, 68, 44), width=5)

def draw_mug(d, f, steam=True):
    x, y = 1250, 690
    d.rounded_rectangle((x, y, x + 90, y + 90), 12, fill="white", outline=(215, 215, 215), width=3)
    d.arc((x + 66, y + 18, x + 118, y + 66), 270, 90, fill="white", width=12)
    d.rectangle((x, y + 16, x + 90, y + 30), fill=(52, 120, 110))
    if steam:
        for k in range(3):
            x0 = x + 20 + k * 25
            pts = [(x0 + 9 * math.sin((yy + f * 9 + k * 30) / 16.0), yy) for yy in range(600, 680, 5)]
            d.line(pts, fill=(205, 198, 190), width=6)

def bezier(p0, p1, p2, p3, n=40):
    out = []
    for i in range(n + 1):
        t = i / n
        a, b, c, e = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t ** 2, t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + e * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + e * p3[1]))
    return out

def draw_laptop(img, d, screen, dx=0, plug=PLUG_HOME):
    x0, y0, x1, y1 = LAPTOP
    d.polygon([(x0 - 30 + dx, y1), (x1 + 30 + dx, y1), (x1 + 70 + dx, COUNTER_Y + 4), (x0 - 70 + dx, COUNTER_Y + 4)], fill=(200, 203, 209))
    d.rectangle((900 + dx, COUNTER_Y - 6, 1020 + dx, COUNTER_Y), fill=(170, 173, 180))
    d.rounded_rectangle((x0 + dx, y0, x1 + dx, y1), 16, fill=(38, 38, 42))
    img.paste(screen, (SCREEN[0] + dx, SCREEN[1]))
    # cable from laptop side to plug
    end = (plug[0] - 34, plug[1])
    pts = bezier((x1 + 60 + dx, COUNTER_Y - 4), (1350, COUNTER_Y + 10), (end[0] - 160, end[1] + 220), end)
    d.line(pts, fill=(248, 248, 248), width=12, joint="curve")
    d.line(pts, fill=(212, 212, 212), width=4)
    px, py = plug
    d.rounded_rectangle((px - 38, py - 22, px + 4, py + 22), 8, fill=(250, 250, 250), outline=(186, 186, 186), width=3)

def draw_person(d, x, base, mood="ok", kind="guy", bob=0, lean=0, arms="down", tint=0.0, sweat=0, face_dir=1, hair_up=False, reach_to=None):
    """Bean-style person seen behind the counter. base = counter top y."""
    y = int(base + bob)
    x = int(x)
    if kind == "guy":
        body, skin, hair = (235, 120, 60), (244, 200, 165), (70, 45, 30)
    else:
        body, skin, hair = None, (230, 190, 160), (30, 30, 30)
    if tint:
        skin = tuple(int(lerp(c, g, tint)) for c, g in zip(skin, (160, 200, 120)))
    hx, hy = x + lean, y - 330
    # torso
    tor = (x - 95, y - 250, x + 95, y + 40)
    if kind == "guy":
        d.rounded_rectangle(tor, 70, fill=body)
        d.line([(x - 30, y - 245), (x - 20, y - 180)], fill=(250, 245, 240), width=6)
        d.line([(x + 30, y - 245), (x + 20, y - 180)], fill=(250, 245, 240), width=6)
    else:
        d.rounded_rectangle(tor, 70, fill=(25, 25, 30))
        for i, yy in enumerate(range(y - 220, y + 40, 44)):
            d.rectangle((x - 93, yy, x + 93, yy + 22), fill=(240, 240, 240))
    # arms
    sl = (x - 85, y - 200); sr = (x + 85, y - 200)
    col = body if kind == "guy" else (25, 25, 30)
    if arms == "type":
        ph = math.sin(bob * 3.1 + x) * 8
        for s, tgt in ((sl, (790, y - 40 + ph)), (sr, (840, y - 30 - ph))):
            d.line([s, (lerp(s[0], tgt[0], 0.55), y - 120), tgt], fill=col, width=40, joint="curve")
            d.ellipse((tgt[0] - 22, tgt[1] - 22, tgt[0] + 22, tgt[1] + 22), fill=skin)
    elif arms == "reach":
        tgt = reach_to or (x + 200 * face_dir, y - 165)
        s0 = sr if face_dir > 0 else sl
        d.line([s0, tgt], fill=col, width=40)
        d.ellipse((tgt[0] - 26, tgt[1] - 26, tgt[0] + 26, tgt[1] + 26), fill=(40, 40, 46) if kind == "thief" else skin)
        s1 = sl if face_dir > 0 else sr
        d.line([s1, (s1[0] - 25 * face_dir, y - 40)], fill=col, width=40)
    elif arms == "up":
        for s, tgt in ((sl, (x - 170, y - 430)), (sr, (x + 170, y - 430))):
            d.line([s, tgt], fill=col, width=40)
            d.ellipse((tgt[0] - 26, tgt[1] - 26, tgt[0] + 26, tgt[1] + 26), fill=(40, 40, 46) if kind == "thief" else skin)
    elif arms == "run":
        sw_ = math.sin(bob * 0.9) * 60
        for s, dd in ((sl, sw_), (sr, -sw_)):
            tgt = (s[0] + dd, y - 90)
            d.line([s, tgt], fill=col, width=40)
            d.ellipse((tgt[0] - 24, tgt[1] - 24, tgt[0] + 24, tgt[1] + 24), fill=skin if kind == "guy" else (40, 40, 46))
    elif arms == "rub":
        k = math.sin(bob * 2.0) * 14
        for s in (sl, sr):
            d.line([s, (x + k, y - 120)], fill=col, width=40)
        d.ellipse((x - 30 + k, y - 150, x + 30 + k, y - 95), fill=(40, 40, 46))
    elif arms == "mug":
        d.line([sl, (x - 110, y - 90)], fill=col, width=40)
        tgt = (x + 120, y - 330)
        d.line([sr, (x + 150, y - 210), tgt], fill=col, width=40, joint="curve")
        d.rounded_rectangle((tgt[0] - 30, tgt[1] - 50, tgt[0] + 40, tgt[1] + 20), 10, fill="white")
        d.rectangle((tgt[0] - 30, tgt[1] - 38, tgt[0] + 40, tgt[1] - 28), fill=(52, 120, 110))
    else:
        for s, tgt in ((sl, (x - 110, y - 40)), (sr, (x + 110, y - 40))):
            d.line([s, tgt], fill=col, width=40)
    # head
    d.ellipse((hx - 80, hy - 85, hx + 80, hy + 85), fill=skin)
    if kind == "guy":
        if hair_up:
            for k in range(-3, 4):
                d.line([(hx + k * 18, hy - 70), (hx + k * 26, hy - 140)], fill=hair, width=12)
        d.chord((hx - 82, hy - 90, hx + 82, hy + 40), 180, 360, fill=hair)
    else:
        d.chord((hx - 84, hy - 96, hx + 84, hy + 30), 180, 360, fill=(170, 30, 40))  # beanie
        d.rectangle((hx - 84, hy - 36, hx + 84, hy - 20), fill=(140, 20, 30))
        d.rounded_rectangle((hx - 82, hy - 8, hx + 82, hy + 26), 14, fill=(20, 20, 24))  # mask
    ex = 26 * face_dir
    eyes_y = hy + 8
    if kind == "thief":
        for sx in (-1, 1):
            d.ellipse((hx + ex + sx * 28 - 11, eyes_y - 9, hx + ex + sx * 28 + 11, eyes_y + 13), fill="white")
            d.ellipse((hx + ex + sx * 28 - 4 + 4 * face_dir, eyes_y - 1, hx + ex + sx * 28 + 6 + 4 * face_dir, eyes_y + 9), fill="black")
    elif mood == "shock":
        for sx in (-1, 1):
            d.ellipse((hx + ex + sx * 28 - 14, eyes_y - 14, hx + ex + sx * 28 + 14, eyes_y + 14), fill="white", outline="black", width=3)
            d.ellipse((hx + ex + sx * 28 - 5, eyes_y - 5, hx + ex + sx * 28 + 5, eyes_y + 5), fill="black")
    elif mood == "relieved":
        for sx in (-1, 1):
            d.arc((hx + ex + sx * 28 - 14, eyes_y - 10, hx + ex + sx * 28 + 14, eyes_y + 12), 200, 340, fill="black", width=5)
    else:
        for sx in (-1, 1):
            d.ellipse((hx + ex + sx * 28 - 8, eyes_y - 8, hx + ex + sx * 28 + 8, eyes_y + 8), fill="black")
        if mood == "worried":
            for sx in (-1, 1):
                d.line([(hx + ex + sx * 28 - 16, eyes_y - 28 + (8 if sx < 0 else -2)), (hx + ex + sx * 28 + 16, eyes_y - 28 + (-2 if sx < 0 else 8))], fill="black", width=5)
    my = hy + 46
    mx = hx + ex
    if kind == "thief":
        if mood == "shock":
            d.ellipse((mx - 18, my - 6, mx + 18, my + 34), fill=(60, 10, 10))
        else:
            d.arc((mx - 26, my - 10, mx + 26, my + 18), 20, 160, fill="black", width=5)
    elif mood == "ok":
        d.arc((mx - 22, my - 14, mx + 22, my + 12), 20, 160, fill="black", width=5)
    elif mood == "worried":
        pts = [(mx - 26 + i * 6, my + 6 * math.sin(i * 1.6)) for i in range(10)]
        d.line(pts, fill="black", width=5)
    elif mood == "shock":
        d.ellipse((mx - 16, my - 10, mx + 16, my + 26), fill=(60, 10, 10))
    elif mood == "relieved":
        d.arc((mx - 30, my - 22, mx + 30, my + 22), 15, 165, fill="black", width=6)
    if sweat:
        for k in range(sweat):
            sx = hx + (-90 if k % 2 else 90) + (k // 2) * 14
            sy = hy - 40 + (k // 2) * 30
            d.polygon([(sx, sy - 22), (sx - 11, sy + 4), (sx + 11, sy + 4)], fill=(120, 190, 255))
            d.ellipse((sx - 11, sy - 6, sx + 11, sy + 14), fill=(120, 190, 255))

def thought_bubble(d, x, y, kind, t):
    s = ease(t)
    if s <= 0: return
    r = 140 * s
    for k, (ox, oy, rr) in enumerate(((-120, 150, 14), (-80, 110, 22))):
        d.ellipse((x + ox - rr * s, y + oy - rr * s, x + ox + rr * s, y + oy + rr * s), fill="white", outline=(60, 60, 60), width=4)
    d.ellipse((x - r * 1.25, y - r, x + r * 1.25, y + r * 0.8), fill="white", outline=(60, 60, 60), width=4)
    if s < 0.95: return
    if kind == "wc":
        # toilet
        d.rounded_rectangle((x - 60, y - 70, x - 10, y + 20), 8, fill=(230, 235, 240), outline=(80, 80, 80), width=4)
        d.ellipse((x - 20, y - 10, x + 90, y + 30), fill=(240, 244, 248), outline=(80, 80, 80), width=4)
        d.polygon([(x, y + 20), (x + 60, y + 20), (x + 45, y + 70), (x + 15, y + 70)], fill=(230, 235, 240), outline=(80, 80, 80))
        d.text((x + 70, y - 100), "!!", font=font(60), fill=(220, 40, 40))
    else:
        # backpack + laptop + charger, crossed out
        d.rounded_rectangle((x - 120, y - 60, x - 30, y + 60), 20, fill=(70, 110, 170))
        d.rounded_rectangle((x - 10, y - 40, x + 80, y + 20), 6, fill=(60, 60, 64))
        d.line([(x + 90, y + 50), (x + 130, y + 10), (x + 110, y - 30)], fill=(120, 120, 120), width=6)
        d.line([(x - 140, y - 80), (x + 140, y + 80)], fill=(220, 40, 40), width=14)
        d.line([(x - 140, y + 80), (x + 140, y - 80)], fill=(220, 40, 40), width=14)

def caption(d, text):
    if not text: return
    f = font(40)
    tw = d.textlength(text, font=f)
    x0 = (BW - tw) / 2
    d.rounded_rectangle((x0 - 40, 930, x0 + tw + 40, 1020), 45, fill=(24, 24, 28))
    d.text((x0, 948), text, font=f, fill="white")

def sound_label(d, text, x, y, size, color=(220, 20, 20), rot=0):
    f = font(size)
    d.text((x, y), text, font=f, fill=color, stroke_width=6, stroke_fill="white")

def waves(d, w, cx, cy, side):
    for k in range(3):
        r = 90 + ((w * 26 + k * 70) % 230)
        col = (230, 40, 40) if r < 220 else (240, 150, 150)
        if side <= 0: d.arc((cx - r, cy - r, cx + r, cy + r), 120, 240, fill=col, width=10)
        if side >= 0: d.arc((cx - r, cy - r, cx + r, cy + r), -60, 60, fill=col, width=10)

def dust(d, x, y, t):
    for k in range(5):
        r = 20 + 50 * t + k * 6
        d.ellipse((x + k * 30 - r, y - r * 0.6 - k * 8, x + k * 30 + r, y + r * 0.6 - k * 8), fill=(225, 215, 200))

# ---------- shots ----------
def wide(t, f):
    img = BG.copy()
    d = ImageDraw.Draw(img)
    st = {}
    # door
    door_open = 0.0
    if 10.9 <= t < 11.6: door_open = 1 - seg(t, 11.3, 11.6)
    if 20.4 <= t < 21.6: door_open = seg(t, 20.4, 20.6) * (1 - seg(t, 21.3, 21.6))
    draw_door(d, door_open)
    flash = 16.2 <= t < 22.0 and int(t * 6) % 2 == 0
    if flash:
        ov = Image.new("RGB", (BW, BH), (255, 70, 60))
        img = Image.blend(img, ov, 0.28); d = ImageDraw.Draw(img)
    # screen content
    if t < 10.0: screen = DOC_SMALL
    elif t < 15.6: screen = LOCK_SMALL
    elif t < 22.0: screen = alarm_small if int(t * 6) % 2 == 0 else alarm_small_dark
    else: screen = DISARMED_SMALL
    shake = int(math.sin(t * 90) * 7) if 16.2 <= t < 22.0 else 0
    # plug position
    plug = PLUG_HOME
    if 15.5 <= t:
        k = ease(seg(t, 15.5, 15.75))
        plug = (lerp(PLUG_HOME[0], PLUG_HOME[0] + 60, k), lerp(PLUG_HOME[1], PLUG_HOME[1] + 40, k))
        if t > 18.6:
            plug = (plug[0], min(COUNTER_Y - 20, plug[1] + (t - 18.6) * 900))
    # guy
    if t < 10.2 or t >= 21.0:
        if t < 3.5: g = dict(mood="ok", arms="type", bob=math.sin(t * 9) * 3)
        elif t < 6.2: g = dict(mood="worried", arms="type" if t < 4.2 else "down", tint=ease(seg(t, 3.6, 4.6)) * 0.7, sweat=1 + int(seg(t, 3.6, 6) * 4), bob=math.sin(t * 30) * 4)
        elif t < 10.2: g = dict(mood="worried", arms="down", tint=0.7, sweat=4, bob=math.sin(t * 40) * 6)
        elif t < 22.0:
            k = ease(seg(t, 21.0, 21.6))
            g = dict(mood="worried", arms="run" if k < 1 else "reach", bob=math.sin(t * 40) * 10 * (1 - k))
            x = lerp(DOOR[2] + 60, GUY_SEAT[0], k)
            if k >= 1: g = dict(mood="ok", arms="reach", reach_to=(930, COUNTER_Y - 14))
            draw_person(d, x, COUNTER_Y, face_dir=1, **g)
            g = None
        elif t < 24.5: g = dict(mood="relieved", arms="mug" if t > 23.0 else "down")
        else: g = dict(mood="relieved", arms="mug")
        if g is not None:
            x = GUY_SEAT[0]
            if 6.2 <= t < 10.2 and t >= 9.0: x += math.sin(t * 60) * 6
            draw_person(d, x, COUNTER_Y, face_dir=1, **g)
    elif t < 11.0:
        k = ease(seg(t, 10.2, 10.9))
        x = lerp(GUY_SEAT[0], DOOR[0] + 100, k)
        draw_person(d, x, COUNTER_Y, mood="worried", arms="run", bob=math.sin(t * 50) * 12, face_dir=-1, tint=0.7, sweat=2)
        dust(d, x + 160, COUNTER_Y - 40, k)
    elif t < 12.0:
        dust(d, DOOR[2] + 120, COUNTER_Y - 40, 1 + seg(t, 11.0, 12.0))
    draw_counter(d)
    draw_mug(d, f, steam=True)
    draw_laptop(img, d, screen, dx=shake, plug=plug)
    if 15.5 <= t < 15.9:
        cx, cy = PLUG_HOME
        for a in range(0, 360, 40):
            d.line([(cx + 24 * math.cos(math.radians(a)), cy + 24 * math.sin(math.radians(a))), (cx + 64 * math.cos(math.radians(a)), cy + 64 * math.sin(math.radians(a)))], fill=(255, 200, 0), width=8)
    # thief
    if 12.0 <= t < 15.5:
        k = ease(seg(t, 12.0, 14.6))
        x = lerp(BW + 160, THIEF_X, k)
        tip = abs(math.sin(t * 6)) * -30
        arms = "rub" if 14.6 <= t < 15.3 else ("reach" if t >= 15.3 else "down")
        draw_person(d, x, COUNTER_Y, kind="thief", mood="ok", arms=arms, bob=tip if t < 14.6 else 0, face_dir=-1 if t < 14.6 else 1, reach_to=(PLUG_HOME[0] - 10, PLUG_HOME[1]))
    elif 15.5 <= t < 18.2:
        draw_person(d, THIEF_X, COUNTER_Y, kind="thief", mood="ok", arms="reach", face_dir=1, reach_to=(plug[0] - 10, plug[1]))
    elif 18.2 <= t < 19.6:
        jump = -260 * math.sin(math.pi * seg(t, 18.2, 18.8)) if t < 18.8 else 0
        k = ease(seg(t, 18.8, 19.6))
        x = lerp(THIEF_X, BW + 300, k)
        draw_person(d, x, COUNTER_Y, kind="thief", mood="shock", arms="up" if t < 18.8 else "run", bob=jump + (math.sin(t * 50) * 10 if t >= 18.8 else 0), face_dir=1)
        if t < 18.8:
            sound_label(d, "!!!", THIEF_X - 60, 60, 110)
    if 16.2 <= t < 22.0:
        waves(d, t * 6, 760 + shake, 615, -1)
        waves(d, t * 6, 1160 + shake, 615, 1)
        if int(t * 3) % 2 == 0: sound_label(d, "WEE-OOO!", 700, 250, 110)
        else: sound_label(d, "WEE-OOO!!", 760, 230, 124)
    # thought bubbles
    if 4.6 <= t < 6.2: thought_bubble(d, 720, 230, "wc", seg(t, 4.6, 4.9))
    if 6.2 <= t < 7.8: thought_bubble(d, 720, 230, "pack", seg(t, 6.2, 6.5))
    if 3.8 <= t < 4.6: sound_label(d, "*grrrumble*", 230, 300, 64, color=(120, 80, 40))
    if 20.4 <= t < 21.2: sound_label(d, "*FLUSH*", 70, 150, 72, color=(40, 110, 200))
    # captions
    cap = None
    if t < 3.5: cap = "Big deadline. Fourth latte."
    elif t < 6.2: cap = "...uh oh."
    elif t < 7.8: cap = "Pack up everything? No time."
    elif 10.0 <= t < 12.0: cap = "RUN."
    elif 12.0 <= t < 15.5: cap = "Meanwhile..."
    elif 15.5 <= t < 16.2: cap = "*yoink*"
    elif 18.2 <= t < 20.4: cap = "Full volume. Even on mute."
    elif 20.4 <= t < 22.5: cap = "Touch ID. Silence."
    elif t >= 22.5: cap = "Relieved. Twice."
    caption(d, cap)
    return img

def closeup_arm(t):
    """7.8s .. 10.0s: open the menu, click Arm, lock the screen."""
    lt = t - 7.8
    if lt >= 1.75:
        img = LOCK_FULL.copy(); d = ImageDraw.Draw(img)
        caption(d, "Arm PlugGuard. Lock screen.")
        return img
    img = DESKTOP_FULL.copy()
    # a document window
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((260, 150, 1300, 900), 18, fill=(250, 250, 252))
    d.rectangle((260, 150, 1300, 200), fill=(230, 232, 236))
    for i in range(14):
        d.rounded_rectangle((320, 240 + i * 42, 320 + [820, 760, 800, 600, 780, 820, 700, 520, 760, 800, 660, 740, 500, 300][i], 258 + i * 42), 6, fill=(196, 200, 210))
    armed = lt >= 1.05
    menubar(img, lock_filled=armed)
    d = ImageDraw.Draw(img, "RGBA")
    lock_x = BW - 630
    menu_x = lock_x - MENU_TOP_PAD - 20
    menu_y = 44 - MENU_TOP_PAD + 4
    # cursor path: start mid-screen -> lock icon -> Arm row
    if lt < 0.45:
        k = ease(lt / 0.45); cx, cy = lerp(1100, lock_x, k), lerp(600, 22, k)
    elif lt < 0.9:
        k = ease((lt - 0.45) / 0.45); cx, cy = lerp(lock_x, menu_x + ARM_ROW_X + 40, k), lerp(22, menu_y + ARM_ROW_Y + 10, k)
    else:
        cx, cy = menu_x + ARM_ROW_X + 40, menu_y + ARM_ROW_Y + 10
    if 0.45 <= lt < 1.05:
        if lt >= 0.85:
            # highlight Arm row
            hl = Image.new("RGBA", menu_img.size, (0, 0, 0, 0))
            hd = ImageDraw.Draw(hl)
            hd.rounded_rectangle((int(105 * MENU_SCALE), ARM_ROW_Y - int(28 * MENU_SCALE), int(840 * MENU_SCALE), ARM_ROW_Y + int(28 * MENU_SCALE)), 8, fill=(10, 100, 230, 200))
            m = Image.alpha_composite(menu_img, hl)
        else:
            m = menu_img
        img.paste(m, (int(menu_x), int(menu_y)), m)
        d = ImageDraw.Draw(img, "RGBA")
    if 1.05 <= lt < 1.75:
        f = font(160)
        txt = "⌃⌘Q"
        tw = d.textlength(txt, font=f)
        s = ease((lt - 1.05) / 0.2)
        d.rounded_rectangle((BW / 2 - tw / 2 - 60, 420, BW / 2 + tw / 2 + 60, 640), 40, fill=(20, 20, 24, int(220 * s)))
        d.text((BW / 2 - tw / 2, 435), txt, font=f, fill=(255, 255, 255, int(255 * s)))
    # cursor arrow
    pts = [(cx, cy), (cx, cy + 44), (cx + 12, cy + 33), (cx + 22, cy + 54), (cx + 30, cy + 50), (cx + 20, cy + 30), (cx + 36, cy + 30)]
    d.polygon(pts, fill="black", outline="white")
    caption(d, "Arm PlugGuard. Lock screen.")
    return img

def closeup_alarm(t):
    lt = t - 16.2
    img = (alarm_full if int(t * 6) % 2 == 0 else alarm_dark_full).copy()
    # shake via crop offset
    ox = int(math.sin(t * 90) * 14)
    img = img.transform(img.size, Image.AFFINE, (1, 0, ox, 0, 1, 0), fillcolor=(200, 40, 40))
    d = ImageDraw.Draw(img)
    sound_label(d, "WEE-OOO!" if int(t * 3) % 2 == 0 else "WEE-OOO!!", 120 + (int(t * 3) % 2) * 900, 60, 120)
    caption(d, "The charger was unplugged.")
    return img

def title(t):
    img = Image.new("RGB", (BW, BH), (24, 24, 28))
    d = ImageDraw.Draw(img)
    s = ease(seg(t, 24.5, 25.0))
    cx, cy = BW // 2, 330
    sc = 1.6 * (0.6 + 0.4 * s)
    d.arc((cx - 60 * sc, cy - 110 * sc, cx + 60 * sc, cy + 20 * sc), 180, 360, fill=(255, 90, 80), width=int(26 * sc))
    d.rounded_rectangle((cx - 90 * sc, cy - 40 * sc, cx + 90 * sc, cy + 90 * sc), int(22 * sc), fill=(255, 90, 80))
    d.ellipse((cx - 14 * sc, cy + 4 * sc, cx + 14 * sc, cy + 32 * sc), fill=(24, 24, 28))
    d.rectangle((cx - 6 * sc, cy + 24 * sc, cx + 6 * sc, cy + 58 * sc), fill=(24, 24, 28))
    for txt, f, y, col in (("PlugGuard", font(120), 560, "white"),
                           ("A free anti-theft alarm for your Mac's menu bar", font(44, False), 730, (200, 200, 205)),
                           ("github.com/philfreo/plugguard", font(40, False), 820, (255, 120, 110))):
        tw = d.textlength(txt, font=f)
        d.text(((BW - tw) / 2, y), txt, font=f, fill=col)
    return img

def frame(t, f):
    if t >= 24.5: return title(t)
    if 7.8 <= t < 10.0: return closeup_arm(t)
    if 16.2 <= t < 18.2: return closeup_alarm(t)
    return wide(t, f)

if __name__ == "__main__":
    out = sys.stdout.buffer
    only = sys.argv[3] if len(sys.argv) > 3 else None
    if only:  # preview mode: comma-separated times -> PNG contact sheet
        ts = [float(x) for x in only.split(",")]
        ims = [frame(tt, int(tt * FPS)).resize((640, 360), Image.LANCZOS) for tt in ts]
        cols = 3; rows = (len(ims) + cols - 1) // cols
        sheet = Image.new("RGB", (640 * cols, 360 * rows), "white")
        for i, im in enumerate(ims): sheet.paste(im, ((i % cols) * 640, (i // cols) * 360))
        sheet.save(sys.argv[4]); sys.exit()
    n = int(DUR * FPS)
    for f in range(n):
        out.write(frame(f / FPS, f).resize((OW, OH), Image.LANCZOS).tobytes())
