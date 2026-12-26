#!/usr/bin/env python3
"""Graphics, track and physics tables for slotracer.s  (needs Pillow + numpy)
usage: mkdata.py SCOTS.jpg LUNAR.jpg OUTDIR"""
import sys, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

SCOTS, LUNAR, OUT = sys.argv[1:4]
W, H, S = 320, 256, 4                    # screen, supersampling
LANE, HALF = 8, 17                       # lane offset / half track width
# the circuit: corners (x, y, radius) joined by straights
CORNERS = [(110,232,36),(296,232,34),(296,140,34),(24,140,36),(24,48,36),
           (296,48,23),(296,94,23),(110,94,26)]
START = (170, 232)
BRIDGE = (110, 140)
GRIP, VMAX = .23, 5.0                    # px/frame^2, px/frame
DARK, CREAM, ORANGE = (22,24,28), (232,216,172), (253,128,28)
YELLOW, TEAL, RED = (250,184,44), (111,192,176), (252,72,48)
SPRPAL = [(0,0,0),(16,16,20),(58,60,64),(138,138,144),(122,52,8),(196,89,15),
          ORANGE,(255,176,96),(35,74,68),(63,128,118),TEAL,(176,232,220),
          CREAM,YELLOW,RED,(255,255,255)]
LIGHTS = [(1,0,0),(2,0,0),(3,0,0)]       # marker colours -> palette 29..31

# ---------------------------------------------------------------- track
def centre():
    n, pts = len(CORNERS), []
    for i, (x, y, r) in enumerate(CORNERS):
        p, q = np.array(CORNERS[i-1][:2], float), np.array(CORNERS[(i+1) % n][:2], float)
        c = np.array([x, y], float)
        u, v = (c-p)/np.linalg.norm(c-p), (q-c)/np.linalg.norm(q-c)
        o = c-u*r+v*r                    # all corners are 90 degrees
        for t in np.linspace(0, math.pi/2, 200):
            pts.append(o-v*r*math.cos(t)+u*r*math.sin(t))
    pts = np.array(pts)
    return resample(pts, 12000)

def resample(p, n):
    q = np.vstack([p, p[:1]]); d = np.r_[0, np.hypot(*np.diff(q, axis=0).T).cumsum()]
    s = np.arange(n)*d[-1]/n
    return np.stack([np.interp(s, d, q[:, k]) for k in (0, 1)], 1)

def tangent(p):
    t = np.roll(p, -3, 0)-np.roll(p, 3, 0)
    return t/np.hypot(*t.T)[:, None]

def length(p): return np.hypot(*(np.roll(p, -1, 0)-p).T).sum()

mid = centre()
k = np.argmin(((mid-START)**2).sum(1)); mid = np.roll(mid, -k, 0)
t = tangent(mid); nrm = np.stack([-t[:, 1], t[:, 0]], 1)
lanes = [mid+nrm*o for o in (-LANE, LANE)]
N = round(length(mid))
print("lane lengths", [round(length(l), 1) for l in lanes], "points", N)

be = bytearray()
def w16(v): be.extend((int(v) & 0xffff).to_bytes(2, "big"))
prof = []
for l in lanes:
    p = resample(l, N); t = tangent(p)
    a = np.unwrap(np.arctan2(t[:, 1], t[:, 0]))
    wrap = round((a[-1]-a[0])/(2*math.pi))*2*math.pi
    e = np.r_[a[-8:]-wrap, a, a[:8]+wrap]
    curv = (e[16:]-e[:-16])[:N]/16
    curv[np.abs(curv) < .002] = 0
    load = np.abs(curv)/GRIP
    safe = np.minimum(VMAX, 1/np.sqrt(np.maximum(load, 1e-6)))
    for i in range(2*N-1, -1, -1):       # brake early enough for what is ahead
        nx = safe[(i+1) % N]
        safe[i % N] = min(safe[i % N], nx+1/32+.0156/nx)
    prof.append((load, safe))
    for i in range(N):
        x, y = p[i]
        under = abs(x-BRIDGE[0]) < 20 and abs(y-BRIDGE[1]) < 45 and abs(t[i, 1]) > .8
        w16(round(x)); w16(round(y))
        be.append(round(a[i]/(2*math.pi)*64) & 63)
        be.append(int(np.sign(curv[i])) & 255)
        w16(min(65535, load[i]*65536)); w16(safe[i]*256); w16(under)
open(f"{OUT}/track.bin", "wb").write(be)

# the same integer physics as the Amiga, to check lap times and balance
def sim(lane, skill, laps=4):
    load, safe = prof[lane]; pos = v = sl = 0; lap = f0 = 0; out = []; worst = 0
    for f in range(6000):
        i = pos >> 8
        if v < int(safe[i]*256)*skill >> 8: v += ((1280-v) >> 5)+1
        else: v = max(0, v-(v >> 5)-4)
        pos += v
        if pos >= N << 8:
            pos -= N << 8; out.append((f-f0)/50); f0 = f
            if len(out) == laps: break
        ld = (v*v >> 8)*int(min(65535, load[pos >> 8]*65536)) >> 16
        sl = max(0, sl+((ld-256) >> 4)) if ld > 256 else max(0, sl-10)
        worst = max(worst, sl)
        if sl >= 256: return f"skill {skill}: CRASH after {len(out)} laps"
    return f"skill {skill}: laps {out[1:]} worst slide {worst}/256"
for sk in (200, 220, 240, 256, 275, 290): print(sk and [sim(L, sk) for L in (0, 1)])

# ---------------------------------------------------------------- cars
def car(L, body, stripe):
    """Top view facing right, L pixels long, RGBA."""
    u = L/24; im = Image.new("RGBA", (int(L*1.4),)*2); d = ImageDraw.Draw(im)
    c = im.width/2
    def box(x0, y0, x1, y1, f, r=0):
        d.rounded_rectangle([c+x0*u, c+y0*u, c+x1*u, c+y1*u], r*u, fill=f)
    dk, md, lt, hi = body
    for x in (-9, 4):
        box(x, -6.3, x+5, 6.3, SPRPAL[1], 1)                  # wheels
    box(-11.5, -5, 11.5, 5, dk, 3.2)
    box(-11, -4.4, 11.2, 4.2, md, 3)
    box(-10.2, -3.6, 10.8, 3.4, lt, 2.6)
    box(-9, -3.6, 9, -2.8, hi, .4)
    box(-10.5, -1.1, 11.2, 1.1, stripe)
    box(-3.8, -3.4, 3.8, 3.4, SPRPAL[1], 1.6)                 # glass
    box(-2.6, -2.6, 1.4, 2.6, lt, 1); box(-2.6, -1.1, 1.4, 1.1, stripe)
    box(-12, -5.4, -10, 5.4, SPRPAL[2], .5)                   # wing
    box(-9.8, -4, -9, -2.4, RED); box(-9.8, 2.4, -9, 4, RED)
    box(9.6, -3.8, 10.8, -2.2, SPRPAL[15], .5); box(9.6, 2.2, 10.8, 3.8, SPRPAL[15], .5)
    return im
TEAMS = [(SPRPAL[4:8], CREAM), (SPRPAL[8:12], YELLOW)]

def planar(idx, planes):                 # -> rows, planes, bytes
    return np.stack([np.packbits(idx >> p & 1, axis=-1) for p in range(planes)], -2)

sp = np.array(SPRPAL, float); sprites = bytearray(); strip = Image.new("RGB", (32*16, 64), (90,120,60))
for team, (b, s) in enumerate(TEAMS):
    big = car(24*8, b, s); full = Image.new("RGBA", (256, 256))
    full.paste(big, ((256-big.width)//2,)*2)
    for a in range(64):
        r = full.rotate(-a*360/64, Image.BICUBIC).resize((32, 32), Image.BOX)
        q = np.asarray(r).astype(float); al = q[..., 3] > 120
        idx = ((q[..., None, :3]-sp[None, None, 1:])**2).sum(3).argmin(2)+1
        shadow = np.roll(al, (2, 2), (0, 1))
        idx = np.where(al, idx, np.where(shadow, 1, 0)).astype(np.uint8)
        sprites += planar(idx, 4).tobytes()
        if a % 4 == 0:
            m = Image.fromarray(((idx > 0)*255).astype("uint8"))
            strip.paste(Image.fromarray(sp[idx].astype("uint8")), (a//4*32, team*32), m)
open(f"{OUT}/cars.bin", "wb").write(sprites)
strip.save(f"{OUT}/cars.png")

# ---------------------------------------------------------------- pictures
def logo(path, h):
    im = Image.open(path).convert("RGB"); a = np.asarray(im).astype(int)
    m = np.abs(a-[0x27,0x28,0x27]).max(2) > 60
    y, x = np.where(m.sum(1) > 3)[0], np.where(m.sum(0) > 3)[0]
    im = im.crop((x[0], y[0], x[-1]+1, y[-1]+1))
    return im.resize((round(im.width*h/im.height), h), Image.LANCZOS)

def text(im, xy, s, size, fill, edge=None, slant=0, anchor="mm", bold=.05):
    f = ImageFont.load_default(size*S); w = round(size*S*bold)
    m = Image.new("L", im.size); e = Image.new("L", im.size)
    p = (xy[0]*S, xy[1]*S)
    ImageDraw.Draw(m).text(p, s, 255, f, anchor, stroke_width=w)
    ImageDraw.Draw(e).text(p, s, 255, f, anchor, stroke_width=w+round(size*S*.07))
    if slant:
        t = (1, slant, -slant*p[1], 0, 1, 0)
        m, e = (q.transform(q.size, Image.AFFINE, t, Image.BICUBIC) for q in (m, e))
    if edge: im.paste(edge, (0, 0), e)
    im.paste(fill, (0, 0), m)

def quantise(im, pins):
    """32 colours; pins = {index: colour} are fixed.  Lights stay exact."""
    a = np.asarray(im.resize((W, H), Image.BOX)).reshape(-1, 3).astype(float)
    pal = np.zeros((32, 3)); free = [i for i in range(29) if i not in pins]
    for i, c in pins.items(): pal[i] = c
    rng = np.random.default_rng(2)
    q = a[rng.choice(len(a), 12000)]; pal[free] = q[rng.choice(len(q), len(free), replace=False)]
    for _ in range(30):
        kk = ((q[:, None]-pal[None, :29])**2).sum(2).argmin(1)
        for i in free:
            if (kk == i).any(): pal[i] = q[kk == i].mean(0)
            else: pal[i] = q[rng.integers(len(q))]
    idx = np.concatenate([((c[:, None]-pal[None, :29])**2).sum(2).argmin(1) for c in np.array_split(a, 16)])
    return idx.reshape(H, W).astype(np.uint8), pal
def pal24(pal):
    o = bytearray(); pal = np.clip(np.rint(pal), 0, 255).astype(int)
    for sh in (4, 0):
        for r, g, b in pal: o += int((r >> sh & 15) << 8 | (g >> sh & 15) << 4 | (b >> sh & 15)).to_bytes(2, "big")
    return o
def save(name, idx, pal):
    open(f"{OUT}/{name}.raw", "wb").write(planar(idx, 5).tobytes())
    open(f"{OUT}/{name}.pal", "wb").write(pal24(pal))
    Image.fromarray(pal[idx].astype("uint8")).resize((W*3, H*3), 0).save(f"{OUT}/{name}.png")
PINS = {0: DARK, 1: CREAM, 2: ORANGE, 3: TEAL, 4: YELLOW}

# --- race scene
im = Image.new("RGB", (W*S, H*S), (92,122,58)); d = ImageDraw.Draw(im)
for i in range(-H, W, 32):
    d.polygon([(x*S, y*S) for x, y in ((i,H),(i+16,H),(i+16+H,0),(i+H,0))], fill=(84,113,53))
def line(p, w, c, closed=True):
    q = [tuple(v) for v in np.asarray(p)*S]
    if closed: q += q[:2]
    d.line(q, fill=c, width=round(w*S), joint="curve")
def tarmac(p, l, closed=True):
    line(p, HALF*2+2, (20,20,24), closed)
    line(p, HALF*2, (62,64,70), closed); line(p, 1, (84,86,92), closed)
    for q in l:
        line(q, 4, (120,122,128), closed); line(q, 2, (62,64,70), closed); line(q, 1.1, (14,14,16), closed)
def tree(x, y, r):
    d.ellipse([(x-r+3)*S, (y-r+4)*S, (x+r+3)*S, (y+r+4)*S], fill=(56,78,38))
    for f, c, o in ((1,(44,84,48),0),(.72,(62,110,58),-.12),(.36,(96,144,72),-.3)):
        d.ellipse([(x+o*r-r*f)*S, (y+o*r-r*f)*S, (x+o*r+r*f)*S, (y+o*r+r*f)*S], fill=c)
m2 = resample(mid, N); line(m2+np.array([2, 3]), HALF*2+6, (56,78,38))
# red/cream kerbs round the bends
tt = tangent(m2); ang = np.unwrap(np.arctan2(tt[:, 1], tt[:, 0]))
bend = np.abs(np.roll(ang, -6)-np.roll(ang, 6)); bend = np.minimum(bend, np.abs(bend-2*math.pi)) > .05
nn = np.stack([-tt[:, 1], tt[:, 0]], 1)
for i in np.where(bend)[0]:
    c = RED if i//5 % 2 else CREAM
    for o in (-HALF-1, HALF+1):
        x, y = (m2[i]+nn[i]*o)*S; d.ellipse([x-2*S, y-2*S, x+2*S, y+2*S], fill=c)
tarmac(mid, lanes)
for r in range(8):                       # chequered line
    for c in range(2):
        y0 = START[1]-16+r*4
        d.rectangle([(START[0]+c*4)*S, y0*S, (START[0]+c*4+4)*S-1, (y0+4)*S-1],
                    fill=CREAM if (r+c) & 1 else (20,20,24))
bx, by = BRIDGE; deck = (bx-26, by-20, bx+26, by+20)
d.rectangle([v*S for v in (deck[0]+3, deck[1]+4, deck[2]+3, deck[3]+5)], fill=(30,32,36))
d.rectangle([v*S for v in deck], fill=(196,178,136))
seg = [np.array([[bx-26, by+o], [bx+26, by+o]], float) for o in (0, -LANE, LANE)]
tarmac(seg[0], seg[1:], False)
for y in (deck[1], deck[3]-2): d.rectangle([deck[0]*S, y*S, deck[2]*S, (y+2)*S], fill=CREAM)
mask = np.zeros((H, W), np.uint8); mask[deck[1]:deck[3]+1, deck[0]:deck[2]+1] = 1
open(f"{OUT}/bridge.bin", "wb").write(np.packbits(mask, axis=1).tobytes())
def board(path, x, y, h):
    lg = logo(path, h*S); w = lg.width//S
    d.rectangle([(x-4)*S, (y-2)*S, (x+w+8)*S, (y+h+8)*S], fill=(56,78,38))
    d.rectangle([(x-6)*S, (y-5)*S, (x+w+5)*S, (y+h+5)*S], fill=CREAM)
    d.rectangle([(x-5)*S, (y-4)*S, (x+w+4)*S, (y+h+4)*S], fill=(0x27,0x28,0x27))
    im.paste(lg, (x*S, y*S))
board(SCOTS, 14, 172, 66); board(LUNAR, 236, 166, 38)
for x, y, r in ((60,82,8),(78,98,6),(58,106,7),(142,172,8),(158,200,7),(143,196,5),
                (84,178,5),(312,118,5),(6,162,4)): tree(x, y, r)
d.rounded_rectangle([174*S, 173*S, 224*S, 193*S], 4*S, fill=(56,78,38))
d.rounded_rectangle([172*S, 170*S, 222*S, 190*S], 4*S, fill=(20,20,24))
d.rectangle([0, 0, W*S, 22*S], fill=DARK); d.rectangle([0, 22*S, W*S, 23*S], fill=ORANGE)
idx, pal = quantise(im, PINS)
yy, xx = np.mgrid[:H, :W]
for i in range(3): idx[(xx-181.5-i*15)**2+(yy-179.5)**2 < 32] = 29+i
pal[29:] = (60,16,14)
idx[:22] = 0; save("race", idx, pal)

# --- title
im = Image.new("RGB", (W*S, H*S), (0x27,0x28,0x27)); d = ImageDraw.Draw(im)
for i, c in enumerate((RED, ORANGE, YELLOW, CREAM, TEAL)):   # seventies stripes
    r = (150-i*12)*S; cx, cy = 276*S, 236*S
    d.arc([cx-r, cy-r, cx+r, cy+r], 180, 270, fill=c, width=10*S)
    d.rectangle([cx, cy-r, W*S, cy-r+10*S], fill=c)
    d.rectangle([cx-r, cy, cx-r+10*S, H*S], fill=c)
d = ImageDraw.Draw(im)
for (b, s), (x, y, a) in zip(TEAMS, ((238,146,16),(262,206,16))):
    c = car(100*S, b, s).rotate(a, Image.BICUBIC, expand=True)
    sh = Image.new("RGB", c.size, (14,14,16)); p = (x*S-c.width//2, y*S-c.height//2)
    im.paste(sh, (p[0]+5*S, p[1]+6*S), c); im.paste(c.convert("RGB"), p, c)
def title(s, x, y, step, fill, edge):         # letter by letter, or bold strokes collide
    for ch in s: text(im, (x, y), ch, 46, fill, edge, .2, bold=.06); x += step
title("SLOT", 34, 36, 37, CREAM, ORANGE); title("RACER", 62, 82, 40, YELLOW, RED)
for i, (a, b, c) in enumerate((("1","PLAYER v CPU",CREAM),("2","PLAYERS",CREAM),("ESC","QUIT",CREAM))):
    y = 176+i*17; w = 26 if a == "ESC" else 13
    d.rounded_rectangle([10*S, (y-7)*S, (10+w)*S, (y+7)*S], 3*S, fill=ORANGE)
    text(im, (10+w/2, y), a, 10, DARK, bold=.05); text(im, (15+w, y), b, 10, c, (0x27,0x28,0x27), anchor="lm", bold=.04)
text(im, (10,232), "P1: SPACE / JOY FIRE", 8, TEAL, anchor="lm", bold=.02)
text(im, (10,244), "P2: ENTER / MOUSE", 8, TEAL, anchor="lm", bold=.02)
idx, pal = quantise(im, PINS); save("title", idx, pal)

open(f"{OUT}/spr.pal", "wb").write(pal24(np.array(SPRPAL, float)))
sc = bytearray()
for a in range(64): sc += int(round(math.cos(a*math.pi/32)*256)).to_bytes(2, "big", signed=True)+int(round(math.sin(a*math.pi/32)*256)).to_bytes(2, "big", signed=True)
open(f"{OUT}/sincos.bin", "wb").write(sc)
rng = np.random.default_rng(3); n = rng.integers(-110, 110, 4096)
open(f"{OUT}/noise.bin", "wb").write(np.clip((n+np.roll(n, 1))/1.4, -127, 127).astype(np.int8).tobytes())
x = np.arange(32)/32*2*math.pi
e = sum(np.sin(x*h+h)/h**.8 for h in range(1, 8)); open(f"{OUT}/engine.bin", "wb").write((e/np.abs(e).max()*120).astype(np.int8).tobytes())
open(f"{OUT}/const.i", "w").write(f"NPOINTS\tequ\t{N}\n")
