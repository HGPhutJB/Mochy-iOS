#!/usr/bin/env python3
"""Tạo 10 icon Giáng sinh của Mochy (nguồn SVG vẽ bằng code) -> app/Resources/Xmas*.png (@2x 120px, @3x 180px)
và bảng xem trước tools/xmas_preview.png. Chạy: python3 tools/make_xmas_icons.py (cần playwright + chromium)."""
import math, os, random, sys
from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "app", "Resources")
K = 1024 / 300.0

def P(x, y): return f"{x*K:.1f},{y*K:.1f}"

def rounded_tri(r=36):
    pts = [(62, 62), (240, 150), (62, 238)]
    d = ""
    n = len(pts)
    for i in range(n):
        a, b, c = pts[i - 1], pts[i], pts[(i + 1) % n]
        def toward(p, q, dist):
            dx, dy = q[0] - p[0], q[1] - p[1]; l = math.hypot(dx, dy)
            return (p[0] + dx / l * dist, p[1] + dy / l * dist)
        s = toward(b, a, r); e = toward(b, c, r)
        d += ("M" if i == 0 else "L") + P(*s) + " Q" + P(*b) + " " + P(*e) + " "
    return d + "Z"

S = 1024 / 180.0 * (99 / 240.0)      # tỉ lệ: logo gốc (300px) -> icon 1024px, đúng như trong AppIcon gốc
OX, OY = 46 * 1024 / 180.0 - 32 * S, 38 * 1024 / 180.0 - 25 * S

def L(x, y):
    """Toạ độ trong ảnh MochyLogo@3x.png (300x300) -> khung 1024 của icon."""
    return (round(OX + x * S), round(OY + y * S))

def edge_points(n_per_edge):
    v = [(50, 46), (250, 152), (50, 260)]
    pts = []
    for i in range(3):
        a, b = v[i], v[(i + 1) % 3]
        for k in range(n_per_edge):
            t = k / n_per_edge
            pts.append(L(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return pts

_LOGO_B64 = None
def logo(color, extra="", opacity=1, **_):
    """Logo GỐC của Mochy (MochyLogo@3x.png, đúng vị trí/tỉ lệ như trong icon hiện tại), chỉ đổi màu; không vẽ lại."""
    global _LOGO_B64
    if _LOGO_B64 is None:
        import base64
        _LOGO_B64 = base64.b64encode(open(os.path.join(RES, "MochyLogo@3x.png"), "rb").read()).decode()
    size = 300 * S
    return f'''<g {extra} opacity="{opacity}"><mask id="lm" style="mask-type:alpha" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024">
<image href="data:image/png;base64,{_LOGO_B64}" x="{OX:.1f}" y="{OY:.1f}" width="{size:.1f}" height="{size:.1f}"/></mask>
<rect width="1024" height="1024" fill="{color}" mask="url(#lm)"/></g>'''

def star4(cx, cy, r, fill="#fff", op=1):
    pts = []
    for i in range(8):
        a = math.pi / 4 * i - math.pi / 2
        rr = r if i % 2 == 0 else r * 0.32
        pts.append(f"{cx+rr*math.cos(a):.1f},{cy+rr*math.sin(a):.1f}")
    return f'<polygon points="{" ".join(pts)}" fill="{fill}" opacity="{op}"/>'

def star5(cx, cy, r, fill):
    pts = []
    for i in range(10):
        a = math.pi / 5 * i - math.pi / 2
        rr = r if i % 2 == 0 else r * 0.45
        pts.append(f"{cx+rr*math.cos(a):.1f},{cy+rr*math.sin(a):.1f}")
    return f'<polygon points="{" ".join(pts)}" fill="{fill}" stroke="{fill}" stroke-width="{r*0.12:.1f}" stroke-linejoin="round"/>'

def flake(cx, cy, r, color="#fff", w=9, op=1):
    s = ""
    for i in range(6):
        a = math.pi / 3 * i
        x, y = cx + r * math.cos(a), cy + r * math.sin(a)
        s += f'<line x1="{cx}" y1="{cy}" x2="{x:.1f}" y2="{y:.1f}"/>'
        bx, by = cx + r * 0.62 * math.cos(a), cy + r * 0.62 * math.sin(a)
        for sg in (-1, 1):
            ax = a + sg * math.pi / 5
            s += f'<line x1="{bx:.1f}" y1="{by:.1f}" x2="{bx + r*0.3*math.cos(ax):.1f}" y2="{by + r*0.3*math.sin(ax):.1f}"/>'
    return f'<g stroke="{color}" stroke-width="{w}" stroke-linecap="round" opacity="{op}">{s}</g>'

def snow(n, color="#fff", seed=1, rmin=4, rmax=11, op=.85, avoid=None):
    rnd = random.Random(seed); s = ""
    for _ in range(n):
        s += f'<circle cx="{rnd.uniform(20,1004):.0f}" cy="{rnd.uniform(20,1004):.0f}" r="{rnd.uniform(rmin,rmax):.1f}" fill="{color}" opacity="{rnd.uniform(.35,op):.2f}"/>'
    return s

def bulb(x, y, color, r=26):
    return f'''<g><circle cx="{x}" cy="{y}" r="{r*2.4:.0f}" fill="{color}" opacity=".28" filter="url(#blur)"/>
<circle cx="{x}" cy="{y}" r="{r}" fill="{color}"/><circle cx="{x-r*.3:.0f}" cy="{y-r*.3:.0f}" r="{r*.32:.0f}" fill="#fff" opacity=".75"/>
<rect x="{x-r*.45:.0f}" y="{y-r*1.55:.0f}" width="{r*.9:.0f}" height="{r*.7:.0f}" rx="4" fill="#caa24a"/></g>'''

def wire_lights(path, pts, colors):
    s = f'<path d="{path}" fill="none" stroke="#1d2a24" stroke-width="7" stroke-linecap="round"/>'
    for i, (x, y) in enumerate(pts): s += bulb(x, y, colors[i % len(colors)], 24)
    return s

def hat(x, y, rot=-18, sc=1.0):
    return f'''<g transform="translate({x} {y}) rotate({rot}) scale({sc})">
<path d="M-150 0 C-150 -150 -40 -250 110 -210 C 170 -190 215 -140 230 -80 C 175 -105 120 -95 90 -60 L 150 0 Z" fill="#d8232a"/>
<path d="M-150 0 C-150 -150 -40 -250 110 -210" fill="none" stroke="#ff6a63" stroke-width="12" stroke-linecap="round" opacity=".6"/>
<rect x="-185" y="-6" width="345" height="70" rx="35" fill="#fff"/>
<circle cx="232" cy="-80" r="46" fill="#fff"/></g>'''

def tree(x, y, h, color="#1f8a52", trunk="#7a4a2a"):
    w = h * .6
    s = f'<rect x="{x-h*.06:.0f}" y="{y-h*.12:.0f}" width="{h*.12:.0f}" height="{h*.14:.0f}" fill="{trunk}"/>'
    for i, f in enumerate((1.0, .78, .56)):
        top = y - h * .12 - h * (.34 * (i + 1)) - h * .1
        bot = y - h * .12 - h * .30 * i
        ww = w * f
        s += f'<polygon points="{x},{top:.0f} {x+ww/2:.0f},{bot:.0f} {x-ww/2:.0f},{bot:.0f}" fill="{color}" stroke="{color}" stroke-width="{h*.04:.0f}" stroke-linejoin="round"/>'
    return s

DEFS = '''<defs><filter id="blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="14"/></filter>
<filter id="glow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="22" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<linearGradient id="red" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ff4b44"/><stop offset="1" stop-color="#a50f1f"/></linearGradient>
<linearGradient id="pine" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#1f8a52"/><stop offset="1" stop-color="#0a3d2a"/></linearGradient>
<linearGradient id="gold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffe9a0"/><stop offset=".5" stop-color="#f1bd45"/><stop offset="1" stop-color="#b9801c"/></linearGradient>
<linearGradient id="night" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0d1b3d"/><stop offset="1" stop-color="#1c2f5e"/></linearGradient>
<linearGradient id="ice" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#e9f8ff"/><stop offset="1" stop-color="#8fc9ee"/></linearGradient>
<linearGradient id="wine" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#7a1022"/><stop offset="1" stop-color="#3a0710"/></linearGradient>
<linearGradient id="accent" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ff8fb3"/><stop offset="1" stop-color="#7a5cff"/></linearGradient>
<pattern id="candy" width="150" height="150" patternUnits="userSpaceOnUse" patternTransform="rotate(-35)"><rect width="150" height="150" fill="#fff"/><rect width="75" height="150" fill="#d8232a"/></pattern>
<radialGradient id="vig" cx=".5" cy=".5" r=".7"><stop offset=".6" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".35"/></radialGradient></defs>'''

def bg(fill): return f'<rect width="1024" height="1024" fill="{fill}"/>'

ICONS = []
def icon(name, title):
    def deco(fn): ICONS.append((name, title, fn)); return fn
    return deco

@icon("Red", "Đỏ truyền thống")
def _():
    return bg("url(#red)") + snow(26, seed=3) + logo("#fff") + hat(*L(48, 40), -22, .8) + flake(850, 190, 62, "#fff", 9, .9) + flake(190, 840, 44, "#fff", 8, .7)

@icon("Pine", "Xanh thông")
def _():
    return (bg("url(#pine)") + snow(22, seed=5) + logo("url(#gold)") + star4(842, 190, 70, "#ffe9a0") + star4(160, 220, 34, "#ffe9a0", .8)
            + tree(150, 960, 170, "#2aa866") + tree(880, 975, 200, "#2aa866") + tree(300, 985, 110, "#1f8a52"))

@icon("Gold", "Vàng kim")
def _():
    path = "M60 150 Q 512 330 964 150"
    pts = [(120, 170), (230, 214), (350, 246), (480, 262), (610, 252), (730, 224), (840, 190), (930, 156)]
    return (bg("url(#wine)") + snow(18, "#ffe9a0", seed=8, op=.5) + logo("url(#gold)", extra='filter="url(#glow)"') +
            wire_lights(path, pts, ["#ffd34e", "#ff5a5a", "#7de8a2", "#7cc4ff"]) + star4(512, 905, 46, "#ffe9a0"))

@icon("Night", "Đêm sao")
def _():
    sky = "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#fff" opacity="{o}"/>' for x, y, r, o in
                  [(120,120,5,.9),(300,70,4,.7),(520,110,6,.9),(760,80,4,.8),(910,170,5,.7),(80,420,4,.6),(960,520,4,.6),(130,780,5,.7),(900,860,4,.7),(640,950,4,.5)])
    return (bg("url(#night)") + sky + snow(30, seed=11, rmin=3, rmax=8, op=.7) +
            f'<circle cx="512" cy="512" r="330" fill="#ffcf6b" opacity=".16" filter="url(#blur)"/>' +
            logo("#ffe29a", extra='filter="url(#glow)"') + star4(512, 150, 68, "#fff1b8") +
            f'<path d="M0 1024 Q 260 920 512 975 T 1024 930 V1024 Z" fill="#eef6ff"/>')

@icon("Lights", "Đèn đêm")
def _():
    # Nền tối đúng như icon hiện tại (#1d1d1d), logo gốc xám sáng, viền tam giác là chuỗi đèn màu.
    cols = ["#ff5a5a", "#ffd34e", "#7de8a2", "#7cc4ff"]
    s = bg("#1d1d1d") + logo("#cbcbca")
    for i, (x, y) in enumerate(edge_points(6)): s += bulb(x, y, cols[i % 4], 17)
    return s

@icon("Ice", "Băng giá")
def _():
    return bg("url(#ice)") + flake(180, 190, 110, "#fff", 12, .95) + flake(860, 820, 130, "#fff", 12, .9) + flake(850, 170, 60, "#fff", 9, .8) + snow(24, "#fff", seed=14) + logo("#2b79b8") 

@icon("Snow", "Tuyết trắng")
def _():
    return (bg("#f4f8ff") + snow(34, "#b9d6f2", seed=21, op=.9) + logo("#d8232a") +
            hat(*L(48, 40), -22, .8) + flake(850, 210, 56, "#9bc4ea", 9) + flake(180, 830, 46, "#9bc4ea", 8))

@icon("Candy", "Kẹo gậy")
def _():
    return (bg("url(#candy)") + f'<rect width="1024" height="1024" fill="url(#vig)"/>' +
            f'<circle cx="512" cy="512" r="330" fill="#fff" opacity=".9"/>' + logo("#d8232a", width=34) +
            '<path d="M780 220 q 0 -90 -70 -90 q -70 0 -70 70" fill="none" stroke="url(#candy)" stroke-width="40" stroke-linecap="round" opacity="0"/>')

@icon("Accent", "Màu nhấn")
def _():
    return (bg("url(#accent)") + snow(26, seed=33, op=.7) + logo("#fff") + star5(840, 200, 80, "#fff3c0") + star4(190, 830, 36, "#fff", .85))

@icon("Tree", "Cây thông")
def _():
    s = bg("url(#pine)") + snow(24, seed=40) + logo("url(#gold)")
    for (x, y), c in zip([L(50, 46), L(250, 152), L(50, 260)], ["#ff5a5a", "#7cc4ff", "#ffd34e"]): s += bulb(x, y, c, 30)
    return s + star5(512, 120, 74, "#ffe9a0") + '<path d="M512 120 L512 190" stroke="#ffe9a0" stroke-width="10"/>'

def b64(path):
    import base64
    return base64.b64encode(open(path, 'rb').read()).decode()

def svg(inner): return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{DEFS}{inner}</svg>'

def main():
    out = os.path.join(ROOT, "build_xmas"); os.makedirs(out, exist_ok=True)
    with sync_playwright() as p:
        b = p.chromium.launch(); pg = b.new_page(viewport={"width": 1024, "height": 1024})
        for name, title, fn in ICONS:
            pg.set_content(f'<body style="margin:0">{svg(fn())}</body>')
            pg.screenshot(path=f"{out}/{name}.png")
        # xem trước: lưới 5x2, bo góc kiểu iOS
        cells = "".join(f'<div style="text-align:center;font:600 22px -apple-system,Helvetica;color:#222"><img src="data:image/png;base64,{b64(out + '/' + n + '.png')}" style="width:230px;height:230px;border-radius:52px;box-shadow:0 6px 18px #0003"><div style="margin-top:10px">{t}</div></div>' for n, t, _ in ICONS)
        pg2 = b.new_page(viewport={"width": 1400, "height": 620})
        pg2.set_content(f'<body style="margin:0;background:#eef0f4"><div style="display:grid;grid-template-columns:repeat(5,230px);gap:40px 50px;padding:40px 60px">{cells}</div></body>')
        pg2.screenshot(path=os.path.join(ROOT, "tools", "xmas_preview.png"))
        b.close()
    from PIL import Image
    for n, _, _ in ICONS:
        im = Image.open(f"{out}/{n}.png").convert("RGB")
        for sc, px in ((2, 120), (3, 180)):
            im.resize((px, px), Image.LANCZOS).save(os.path.join(RES, f"Xmas{n}@{sc}x.png"))
    print("xong", len(ICONS))

if __name__ == "__main__":
    main()
