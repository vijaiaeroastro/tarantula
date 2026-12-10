# Tarantula's icon: generates spider.svg and renders spider.png (512 px).  usage: uv run --with cairosvg python3 icon.py
# Lomiri's launcher caches icons by path (the click's path doesn't change between versions): give a redrawn icon a
# new file name (was icon.png until 2026-12-07) or the launcher keeps showing the old one.
# Made to read at launcher size (~50 px): one bold amber spider on deep purple, its body a globe (a browser), a few
# quiet web strands. No small details (joint dots, eyes, shadows): they turned to mush
# at small sizes.
import math
C = 256
BODY_Y = 300        # globe centre
R = 92              # globe radius


def web():
    out = []
    spokes = 8
    for k in range(spokes):
        a = 2 * math.pi * (k + 0.5) / spokes
        out.append(f'<line x1="{C}" y1="{C}" x2="{C + 400*math.cos(a):.1f}" y2="{C + 400*math.sin(a):.1f}"/>')
    for r in (150, 250, 350):
        pts = []
        for k in range(spokes + 1):
            a = 2 * math.pi * (k + 0.5) / spokes
            pts.append(f'{C + r*math.cos(a):.1f},{C + r*math.sin(a):.1f}')
        out.append(f'<polyline points="{" ".join(pts)}" fill="none"/>')
    return '\n    '.join(out)


# right-side legs (x offset from the centre line, y absolute): hip, knee, tip. Two segments, bold, wide stance.
LEGS = [
    [(22, 196), (112, 118), (150, 52)],
    [(28, 214), (150, 168), (214, 128)],
    [(28, 236), (150, 262), (214, 330)],
    [(22, 254), (118, 330), (150, 430)],
]


def legs():
    out = []
    for s in (1, -1):
        for leg in LEGS:
            p = [(C + s*x, y) for x, y in leg]
            out.append(f'<polyline points="{" ".join(f"{x},{y}" for x, y in p)}"/>')
    return '\n    '.join(out)


svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#5A2A96"/><stop offset="1" stop-color="#2A1052"/>
    </linearGradient>
    <radialGradient id="globe" cx="36%" cy="30%" r="80%">
      <stop offset="0" stop-color="#FFD98A"/><stop offset=".5" stop-color="#FFA133"/><stop offset="1" stop-color="#E0600F"/>
    </radialGradient>
    <linearGradient id="leg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FFD27A"/><stop offset="1" stop-color="#FFA640"/>
    </linearGradient>
    <clipPath id="sq"><rect width="512" height="512" rx="112"/></clipPath>
    <clipPath id="ball"><circle cx="{C}" cy="{BODY_Y}" r="{R}"/></clipPath>
  </defs>
  <g clip-path="url(#sq)">
    <rect width="512" height="512" fill="url(#bg)"/>
    <g stroke="#FFFFFF" stroke-opacity=".12" stroke-width="6">
    {web()}
    </g>
    <!-- thread -->
    <line x1="{C}" y1="0" x2="{C}" y2="180" stroke="#FFD27A" stroke-opacity=".7" stroke-width="7"/>
  </g>
  <g stroke="url(#leg)" stroke-width="30" stroke-linecap="round" stroke-linejoin="round" fill="none">
    {legs()}
  </g>
  <!-- head -->
  <circle cx="{C}" cy="200" r="44" fill="#F07A1A"/>
  <!-- abdomen: a globe -->
  <circle cx="{C}" cy="{BODY_Y}" r="{R}" fill="url(#globe)"/>
  <g clip-path="url(#ball)" fill="none" stroke="#8A2E08" stroke-opacity=".7" stroke-width="8">
    <ellipse cx="{C}" cy="{BODY_Y}" rx="{R*0.45:.0f}" ry="{R}"/>
    <line x1="{C - R}" y1="{BODY_Y}" x2="{C + R}" y2="{BODY_Y}"/>
    <path d="M {C - R} {BODY_Y - 42} Q {C} {BODY_Y - 26} {C + R} {BODY_Y - 42}"/>
    <path d="M {C - R} {BODY_Y + 42} Q {C} {BODY_Y + 26} {C + R} {BODY_Y + 42}"/>
  </g>
  <circle cx="{C}" cy="{BODY_Y}" r="{R}" fill="none" stroke="#8A2E08" stroke-opacity=".5" stroke-width="6"/>
</svg>
'''
open('spider.svg', 'w').write(svg)
import cairosvg
cairosvg.svg2png(bytestring=svg.encode(), write_to='spider.png', output_width=512, output_height=512)
print('ok')
