"""Generate blocky-avatar reaction stickers (winner / correct / wrong) as SVG.

Proportions (bust shot, 1 unit = 100 px):
  torso 2 x 2, arms 1 x 2, head ~1.25 x 1.18.
All three characters share the same body dimensions so they read as one set.
"""
import math
import os
import sys

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

_uid = [0]


def uid(p):
    _uid[0] += 1
    return f"{p}{_uid[0]}"


Y_STROKE = "#8f560c"
B_STROKE = "#0a3a8a"
SW = 7

DEFS = f"""
<defs>
  <linearGradient id="gY" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#ffe874"/><stop offset=".55" stop-color="#ffd02a"/><stop offset="1" stop-color="#f2b114"/>
  </linearGradient>
  <linearGradient id="gYside" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#fff2a8"/><stop offset="1" stop-color="#ffd94a"/>
  </linearGradient>
  <linearGradient id="gB" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#3a96ff"/><stop offset=".6" stop-color="#0d6cf0"/><stop offset="1" stop-color="#0656cc"/>
  </linearGradient>
  <linearGradient id="gGold" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#ffe05a"/><stop offset=".6" stop-color="#ffbf1f"/><stop offset="1" stop-color="#f09a0c"/>
  </linearGradient>
  <linearGradient id="gGoldIn" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#c84f06"/><stop offset="1" stop-color="#ef7c12"/>
  </linearGradient>
  <linearGradient id="gSpeed" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#5b7fbf" stop-opacity=".95"/><stop offset="1" stop-color="#9fb4dd" stop-opacity=".15"/>
  </linearGradient>
  <radialGradient id="gDust" cx=".4" cy=".35" r=".7">
    <stop offset="0" stop-color="#f4f4f7"/><stop offset="1" stop-color="#cfd0d8"/>
  </radialGradient>
</defs>
"""


def arm(angle, px, py):
    """Arm hanging = 0deg, positive = clockwise (screen). Pivot is the shoulder."""
    cid = uid("c")
    w, h, r = 100, 200, 18
    x, y = -w / 2, -20
    return f"""
<g transform="translate({px} {py}) rotate({angle})">
  <clipPath id="{cid}"><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/></clipPath>
  <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="url(#gY)"/>
  <g clip-path="url(#{cid})">
    <rect x="{x}" y="{y}" width="{w*0.34}" height="{h}" fill="url(#gYside)"/>
    <line x1="{x + w*0.34}" y1="{y}" x2="{x + w*0.34}" y2="{y+h}" stroke="#e0a21a" stroke-width="3" opacity=".7"/>
    <rect x="{x}" y="{y+h-26}" width="{w}" height="26" fill="#e39a10" opacity=".55"/>
  </g>
  <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="none" stroke="{Y_STROKE}" stroke-width="{SW}"/>
</g>"""


def torso():
    cid = uid("c")
    x, y, w, h, r = -100, 0, 200, 220, 16
    return f"""
<g>
  <clipPath id="{cid}"><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/></clipPath>
  <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="url(#gB)"/>
  <g clip-path="url(#{cid})">
    <rect x="{x+w-40}" y="{y}" width="40" height="{h}" fill="#0547b0" opacity=".55"/>
    <rect x="{x}" y="{y}" width="{w}" height="14" fill="#6ab4ff" opacity=".55"/>
  </g>
  <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="none" stroke="{B_STROKE}" stroke-width="{SW}"/>
</g>"""


def face(kind, cx, cy):
    k = 'stroke="#141414" stroke-linecap="round" fill="none"'
    if kind == "happy":
        return f"""
  <ellipse cx="{cx-22}" cy="{cy-12}" rx="8.5" ry="15" fill="#141414"/>
  <ellipse cx="{cx+22}" cy="{cy-12}" rx="8.5" ry="15" fill="#141414"/>
  <path d="M{cx-30} {cy+14} Q{cx} {cy+46} {cx+30} {cy+14}" {k} stroke-width="8"/>"""
    if kind == "ko":
        s = 11
        out = ""
        for ex in (cx - 24, cx + 24):
            ey = cy - 12
            out += f'<path d="M{ex-s} {ey-s} L{ex+s} {ey+s} M{ex+s} {ey-s} L{ex-s} {ey+s}" {k} stroke-width="8"/>'
        out += f'<path d="M{cx-24} {cy+32} Q{cx} {cy+10} {cx+24} {cy+32}" {k} stroke-width="8"/>'
        return out
    raise ValueError(kind)


def head(kind, tilt=0):
    cid = uid("c")
    w, h, r = 136, 126, 30
    x, y = -w / 2, -h + 4
    cy = y + h / 2 + 2
    return f"""
<g transform="translate(0 0) rotate({tilt} 0 4)">
  <clipPath id="{cid}"><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/></clipPath>
  <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="url(#gY)"/>
  <g clip-path="url(#{cid})">
    <rect x="{x}" y="{y}" width="{w}" height="16" fill="#fff3a6" opacity=".8"/>
    <rect x="{x}" y="{y+h-20}" width="{w}" height="20" fill="#e39a10" opacity=".5"/>
  </g>
  <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="none" stroke="{Y_STROKE}" stroke-width="{SW}"/>
  {face(kind, 0, cy)}
</g>"""


def crown(cx, by):
    """Crown sitting with its band bottom at y=by."""
    pts = [(-70, 0), (-82, -78), (-38, -40), (0, -98), (38, -40), (82, -78), (70, 0)]
    d = "M" + " L".join(f"{cx+x} {by+y}" for x, y in pts) + " Z"
    balls = "".join(
        f'<circle cx="{cx+x}" cy="{by+y-8}" r="13" fill="url(#gGold)" stroke="{Y_STROKE}" stroke-width="5"/>'
        for x, y in [(-82, -78), (0, -98), (82, -78)])
    return f"""
<g>
  <path d="{d}" fill="url(#gGold)" stroke="{Y_STROKE}" stroke-width="6" stroke-linejoin="round"/>
  <path d="M{cx-58} {by-14} L{cx-62} {by-52} M{cx+58} {by-14} L{cx+62} {by-52}" stroke="#fff3a6" stroke-width="5" stroke-linecap="round" opacity=".7"/>
  <ellipse cx="{cx}" cy="{by}" rx="72" ry="16" fill="url(#gGoldIn)" stroke="{Y_STROKE}" stroke-width="6"/>
  {balls}
</g>"""


def confetti(items):
    out = ""
    for x, y, w, h, rot, col in items:
        out += (f'<rect x="{x-w/2}" y="{y-h/2}" width="{w}" height="{h}" rx="5" fill="{col}" '
                f'stroke="#00000033" stroke-width="3" transform="rotate({rot} {x} {y})"/>')
    return out


BLUE, RED, GREEN, YEL, PURP = "#1565f0", "#e5233a", "#22b52e", "#ffc81e", "#7a3df0"


def character(face_kind, l_arm, r_arm, head_tilt=0, extra_head=""):
    # Arms drawn behind the torso so shoulders read cleanly.
    return (arm(l_arm, -136, 20) + arm(r_arm, 136, 20) + torso()
            + f'<g>{head(face_kind, head_tilt)}{extra_head}</g>')


# ---------- panels (each returns (viewBox, body)) ----------

def panel_winner():
    conf = confetti([
        (-215, -215, 46, 26, -50, BLUE), (-305, -150, 58, 30, 20, GREEN), (-160, -160, 34, 22, 45, YEL),
        (-300, -40, 46, 24, 55, RED), (-280, 60, 52, 28, -50, BLUE), (-215, 120, 50, 24, 50, YEL),
        (-118, -200, 22, 22, 45, BLUE),
        (215, -215, 50, 28, -50, RED), (150, -150, 46, 26, -45, BLUE), (275, -150, 50, 26, 60, YEL),
        (300, -40, 40, 26, -55, GREEN), (290, 60, 40, 22, 8, PURP), (225, 120, 46, 24, -35, GREEN),
    ])
    body = (conf + character("happy", 150, -150,
                             extra_head=crown(0, -124)))
    return "-340 -260 680 440", body


def panel_correct():
    burst = ""
    for x1, y1, x2, y2, w in [(-295, -150, -258, -138, 24), (-280, -215, -248, -190, 24),
                              (-205, -250, -198, -214, 24)]:
        burst += (f'<path d="M{x1} {y1} L{x2} {y2}" stroke="{Y_STROKE}" stroke-width="{w+10}" stroke-linecap="round"/>'
                  f'<path d="M{x1} {y1} L{x2} {y2}" stroke="#ffcb22" stroke-width="{w}" stroke-linecap="round"/>')
    body = burst + character("happy", 168, -10, head_tilt=-7)
    return "-340 -270 680 450", body


def panel_wrong():
    speed = "".join(
        f'<rect x="{x}" y="{y}" width="34" height="{h}" rx="17" fill="url(#gSpeed)" stroke="#8ea4cf" stroke-width="3"/>'
        for x, y, h in [(70, -250, 100), (125, -280, 150), (185, -300, 220), (245, -255, 130)])

    def cloud(cx, cy, s):
        parts = [(-40, 10, 34), (-5, -12, 40), (35, 4, 34), (8, 22, 30), (-30, 28, 26)]
        c = "".join(f'<circle cx="{cx+dx*s}" cy="{cy+dy*s}" r="{r*s}" fill="url(#gDust)" stroke="#a7a8b6" stroke-width="5"/>'
                    for dx, dy, r in parts)
        return c

    dust = (cloud(-235, 150, 1.2) + cloud(250, 140, 1.25)
            + '<circle cx="-215" cy="40" r="22" fill="url(#gDust)" stroke="#a7a8b6" stroke-width="5"/>'
            + '<circle cx="245" cy="15" r="26" fill="url(#gDust)" stroke="#a7a8b6" stroke-width="5"/>')
    fig = (f'<g transform="rotate(16 0 200)">'
           + character("ko", 110, -60, head_tilt=14) + "</g>")
    return "-360 -310 720 470", speed + dust + fig


PANELS = {"winner": panel_winner, "correct": panel_correct, "wrong": panel_wrong}


def svg_doc(vb, body, w=None, h=None):
    vx, vy, vw, vh = map(float, vb.split())
    w = w or vw
    h = h or vh
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w:g}" height="{h:g}" viewBox="{vb}">'
            f"{DEFS}{body}</svg>")


for name, fn in PANELS.items():
    vb, body = fn()
    with open(os.path.join(OUT, f"{name}.svg"), "w", encoding="utf-8") as f:
        f.write(svg_doc(vb, body))

# Composite sheet in the original layout (1536 x 1024).
parts = []
layout = {"winner": (368, 0, 800), "correct": (20, 500, 740), "wrong": (770, 480, 750)}
for name, (x, y, w) in layout.items():
    vb, body = PANELS[name]()
    vx, vy, vw, vh = map(float, vb.split())
    h = w * vh / vw
    parts.append(f'<svg x="{x}" y="{y}" width="{w}" height="{h:.1f}" viewBox="{vb}">{body}</svg>')
with open(os.path.join(OUT, "sheet.svg"), "w", encoding="utf-8") as f:
    f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="1536" height="1024" viewBox="0 0 1536 1024">'
            f'{DEFS}{"".join(parts)}</svg>')
print("ok")
