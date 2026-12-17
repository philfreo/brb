# Draws docs/demo.gif (the cartoon at the top of the README) with Pillow.
# Usage: python3 scripts/make-demo-gif.py docs/screenshots/alarm-screen.png /tmp/demo_raw.gif
#   then: ffmpeg -i /tmp/demo_raw.gif -vf "scale=560:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" docs/demo.gif
# Needs DejaVu fonts (paths below; adjust on macOS).
import math, sys
from PIL import Image, ImageDraw, ImageFont

ALARM_PNG, OUT = sys.argv[1], sys.argv[2]
S = 2
W, H = 640, 360
BW, BH = W*S, H*S
FPS = 12
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
REG = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
def font(sz, bold=True): return ImageFont.truetype(BOLD if bold else REG, sz*S)

alarm_src = Image.open(ALARM_PNG).convert("RGB")
SCR = (436, 176, 844, 424)  # inner screen box (2x coords)
sw, sh = SCR[2]-SCR[0], SCR[3]-SCR[1]
alarm_img = alarm_src.resize((sw, sh), Image.LANCZOS)
alarm_dark = Image.blend(alarm_img, Image.new("RGB", alarm_img.size, (120, 0, 0)), 0.45)

def desktop(locked_icon=True, check=False):
    im = Image.new("RGB", (sw, sh))
    d = ImageDraw.Draw(im)
    for y in range(sh):
        t = y / sh
        d.line([(0, y), (sw, y)], fill=(int(40+60*t), int(90+70*t), int(170+50*t)))
    # gentle hills
    d.ellipse((-80, sh*0.62, sw*0.7, sh*1.6), fill=(70, 140, 120))
    d.ellipse((sw*0.35, sh*0.7, sw*1.3, sh*1.7), fill=(55, 120, 105))
    d.rectangle((0, 0, sw, 18), fill=(235, 238, 242))
    if locked_icon:
        x, y = sw-40, 3
        d.rounded_rectangle((x, y+6, x+12, y+15), 2, fill=(30, 30, 35))
        d.arc((x+2, y, x+10, y+12), 180, 360, fill=(30, 30, 35), width=2)
    if check:
        cx, cy, r = sw//2, sh//2-6, 46
        d.ellipse((cx-r, cy-r, cx+r, cy+r), fill=(52, 199, 89))
        d.line([(cx-22, cy+2), (cx-6, cy+18), (cx+24, cy-16)], fill="white", width=10, joint="curve")
        f = font(11)
        txt = "Disarmed"
        tw = d.textlength(txt, font=f)
        d.text((cx-tw/2, cy+r+10), txt, font=f, fill="white")
    return im

DESK = desktop()
DESK_OK = desktop(check=True)

OUTLET = (1130, 330, 1182, 404)
PLUG_HOME = (1156, 367)
CABLE_START = (905, 458)

def bezier(p0, p1, p2, p3, n=40):
    pts = []
    for i in range(n+1):
        t = i/n
        a = (1-t)**3; b = 3*(1-t)**2*t; c = 3*(1-t)*t**2; e = t**3
        pts.append((a*p0[0]+b*p1[0]+c*p2[0]+e*p3[0], a*p0[1]+b*p1[1]+c*p2[1]+e*p3[1]))
    return pts

def draw_scene(d, img, f, state):
    # wall + wainscot
    d.rectangle((0, 0, BW, BH), fill=(246, 230, 204))
    if state.get("flash"):
        d.rectangle((0, 0, BW, BH), fill=(255, 196, 190))
    d.rectangle((0, 520, BW, BH), fill=(120, 78, 52))
    # window
    d.rounded_rectangle((70, 60, 330, 300), 10, fill=(255, 255, 255))
    d.rectangle((84, 74, 316, 286), fill=(180, 220, 245))
    d.ellipse((230, 100, 290, 160), fill=(255, 226, 120))
    d.line([(200, 74), (200, 286)], fill="white", width=8)
    d.line([(84, 180), (316, 180)], fill="white", width=8)
    # pendant lamp
    d.line([(640, 0), (640, 40)], fill=(60, 60, 60), width=4)
    d.pieslice((590, 20, 690, 100), 180, 360, fill=(52, 120, 110))
    # outlet on wall
    d.rounded_rectangle(OUTLET, 8, fill=(252, 252, 250), outline=(200, 195, 185), width=3)
    d.rounded_rectangle((1146, 352, 1152, 366), 2, fill=(60, 60, 60))
    d.rounded_rectangle((1160, 352, 1166, 366), 2, fill=(60, 60, 60))
    # table
    d.rectangle((0, 470, BW, 500), fill=(166, 112, 72))
    d.rectangle((0, 500, BW, 520), fill=(140, 92, 58))
    # mug + steam
    d.rounded_rectangle((200, 392, 280, 470), 10, fill=(255, 255, 255), outline=(220, 220, 220), width=2)
    d.arc((260, 410, 305, 452), 270, 90, fill=(255, 255, 255), width=10)
    d.rectangle((200, 405, 280, 418), fill=(52, 120, 110))
    for k in range(3):
        x0 = 215 + k*22
        pts = [(x0 + 8*math.sin((y + f*14 + k*30)/14.0), y) for y in range(300, 380, 4)]
        d.line(pts, fill=(205, 200, 195), width=5)
    # laptop
    dx = state.get("shake", 0)
    d.polygon([(380+dx, 440), (900+dx, 440), (935+dx, 470), (345+dx, 470)], fill=(200, 203, 209))
    d.rectangle((590+dx, 462, 690+dx, 468), fill=(170, 173, 180))
    d.rounded_rectangle((420+dx, 160, 860+dx, 442), 14, fill=(38, 38, 42))
    screen = state["screen"]
    img.paste(screen, (SCR[0]+dx, SCR[1]))
    # cable
    plug = state.get("plug", PLUG_HOME)
    end = (plug[0]-26, plug[1])
    pts = bezier((CABLE_START[0]+dx, CABLE_START[1]), (1000, 520), (end[0]-80, end[1]+140), end)
    d.line(pts, fill=(245, 245, 245), width=9, joint="curve")
    d.line(pts, fill=(210, 210, 210), width=3)
    px, py = plug
    d.rounded_rectangle((px-28, py-16, px+4, py+16), 6, fill=(250, 250, 250), outline=(190, 190, 190), width=2)
    if state.get("spark"):
        cx, cy = PLUG_HOME
        for a in range(0, 360, 45):
            r1, r2 = 18, 46
            d.line([(cx+r1*math.cos(math.radians(a)), cy+r1*math.sin(math.radians(a))),
                    (cx+r2*math.cos(math.radians(a)), cy+r2*math.sin(math.radians(a)))], fill=(255, 200, 0), width=6)
    # hand
    if "hand" in state:
        hx, hy = state["hand"]
        k = 1.7
        x = hx + 40*k
        i = 0
        while x < BW + 60:
            d.rectangle((x, hy-30*k, x+26*k, hy+30*k), fill=(25, 25, 30) if i % 2 == 0 else (240, 240, 240))
            x += 26*k; i += 1
        d.ellipse((hx-30*k, hy-34*k, hx+50*k, hy+34*k), fill=(40, 40, 48))
        for off in (-24, -8, 8, 22):
            d.rounded_rectangle((hx-58*k, hy+(off-7)*k, hx-10*k, hy+(off+7)*k), 7*k, fill=(40, 40, 48))
        d.rounded_rectangle((hx-10*k, hy-52*k, hx+16*k, hy-20*k), 10*k, fill=(40, 40, 48))
        if state.get("sweat"):
            d.ellipse((hx+30*k, hy-90*k, hx+46*k, hy-66*k), fill=(120, 190, 255))
    # sound waves
    if state.get("waves") is not None:
        w = state["waves"]
        for k in range(3):
            r = 60 + ((w*18 + k*50) % 150)
            alpha = max(0, 255 - int(r*1.4))
            col = (230, 40, 40) if alpha > 80 else (240, 140, 140)
            d.arc((420+dx-r, 300-r, 420+dx+r, 300+r), 120, 240, fill=col, width=7)
            d.arc((860+dx-r, 300-r, 860+dx+r, 300+r), -60, 60, fill=col, width=7)
    if state.get("weeoo"):
        txt, sz, pos = state["weeoo"]
        fnt = font(sz)
        d.text(pos, txt, font=fnt, fill=(220, 20, 20), stroke_width=4*S, stroke_fill="white")
    # caption
    cap = state.get("caption")
    if cap:
        fnt = font(17)
        tw = d.textlength(cap, font=fnt)
        x0 = (BW - tw)/2
        d.rounded_rectangle((x0-30, 600, x0+tw+30, 680), 30, fill=(28, 28, 32))
        d.text((x0, 618), cap, font=fnt, fill="white")

def title_card(f):
    img = Image.new("RGB", (BW, BH), (24, 24, 28))
    d = ImageDraw.Draw(img)
    # padlock
    cx, cy = BW//2, 230
    d.arc((cx-60, cy-110, cx+60, cy+20), 180, 360, fill=(255, 90, 80), width=26)
    d.rounded_rectangle((cx-90, cy-40, cx+90, cy+90), 22, fill=(255, 90, 80))
    d.ellipse((cx-14, cy+4, cx+14, cy+32), fill=(24, 24, 28))
    d.rectangle((cx-6, cy+24, cx+6, cy+58), fill=(24, 24, 28))
    for txt, sz, y, col, b in (("PlugGuard", 46, 360, "white", True),
                               ("A free anti-theft alarm for your Mac's menu bar", 17, 470, (200, 200, 205), False)):
        fnt = font(sz, b)
        tw = d.textlength(txt, font=fnt)
        d.text(((BW-tw)/2, y), txt, font=fnt, fill=col)
    return img

frames = []
def add(img, n=1):
    small = img.resize((W, H), Image.LANCZOS)
    frames.extend([small]*n)

def lerp(a, b, t): return a + (b-a)*t
def ease(t): return t*t*(3-2*t)

f = 0
# A: calm cafe
for i in range(20):
    img = Image.new("RGB", (BW, BH)); d = ImageDraw.Draw(img)
    draw_scene(d, img, f, {"screen": DESK, "caption": "PlugGuard is armed. Time for a refill."}); add(img); f += 1
# B: hand sneaks in
for i in range(18):
    t = ease(i/17)
    hand = (lerp(BW+80, PLUG_HOME[0]+70, t), lerp(250, PLUG_HOME[1], t))
    img = Image.new("RGB", (BW, BH)); d = ImageDraw.Draw(img)
    draw_scene(d, img, f, {"screen": DESK, "hand": hand, "caption": "Ooh, nice laptop..."}); add(img); f += 1
for i in range(5):
    img = Image.new("RGB", (BW, BH)); d = ImageDraw.Draw(img)
    draw_scene(d, img, f, {"screen": DESK, "hand": (PLUG_HOME[0]+70, PLUG_HOME[1]), "caption": "Ooh, nice laptop..."}); add(img); f += 1
# C: yank
for i in range(6):
    t = ease(i/5)
    plug = (lerp(PLUG_HOME[0], PLUG_HOME[0]+70, t), lerp(PLUG_HOME[1], PLUG_HOME[1]+30, t))
    hand = (plug[0]+70, plug[1])
    img = Image.new("RGB", (BW, BH)); d = ImageDraw.Draw(img)
    draw_scene(d, img, f, {"screen": DESK, "plug": plug, "hand": hand, "spark": i >= 3, "caption": "*yoink*"}); add(img); f += 1
# D: ALARM
pulled = (PLUG_HOME[0]+70, PLUG_HOME[1]+30)
weeoo_spots = [((470, 60), 34), ((560, 40), 40)]
for i in range(40):
    flash = i % 4 < 2
    screen = alarm_img if flash else alarm_dark
    if i < 10:
        hand = (pulled[0]+70, pulled[1] - (30 if i % 2 else 0)); plug = pulled
    else:
        t = ease(min(1, (i-10)/10))
        hand = (lerp(pulled[0]+70, BW+200, t), lerp(pulled[1], pulled[1]-60, t))
        plug = (pulled[0], min(560, pulled[1] + (i-10)*18))
    st = {"screen": screen, "plug": plug, "flash": flash, "shake": (4 if i % 2 else -4),
          "waves": i, "caption": "WEE-OOO! Full volume, even on mute."}
    if hand[0] < BW + 150:
        st["hand"] = hand; st["sweat"] = True
    pos, sz = weeoo_spots[(i//3) % 2]
    st["weeoo"] = ("WEE-OOO!" if (i//3) % 2 == 0 else "WEE-OOO!!", sz, pos)
    img = Image.new("RGB", (BW, BH)); d = ImageDraw.Draw(img)
    draw_scene(d, img, f, st); add(img); f += 1
# E: owner back, disarmed
for i in range(22):
    plug = (pulled[0], 560)
    img = Image.new("RGB", (BW, BH)); d = ImageDraw.Draw(img)
    draw_scene(d, img, f, {"screen": DESK_OK, "plug": plug, "caption": "Back with your latte? Touch ID turns it off."}); add(img); f += 1
# F: title
add(title_card(f), 26)

frames[0].save(OUT, save_all=True, append_images=frames[1:], duration=int(1000/FPS), loop=0, optimize=False)
print(len(frames), "frames")
