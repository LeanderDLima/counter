# Two tiny fonts that hold only U+20C3 UAE DIRHAM SIGN: a smooth one and a pixel one.
import math
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

UPM=1000
def rect(pen,x0,y0,x1,y1):
    pen.moveTo((x0,y0)); pen.lineTo((x0,y1)); pen.lineTo((x1,y1)); pen.lineTo((x1,y0)); pen.closePath()

def smooth(pen):
    # cap height 700, width ~620. Stem + bowl of a D, then two bars across it that
    # stick out to the left and right, like the Central Bank's mark
    stem_l, stem_r = 120, 210
    top, bot = 700, 0
    # D outline: outer contour clockwise (TrueType: outer = clockwise)
    cx, cy = 300, 350
    pts=[(stem_l,bot),(stem_l,top),(cx,top)]
    for i in range(0,31):
        a=math.pi/2 - math.pi*i/30
        pts.append((cx+260*math.cos(a), cy+350*math.sin(a)))
    pts.append((stem_l,bot))
    pen.moveTo(pts[0])
    for p in pts[1:-1]: pen.lineTo(p)
    pen.closePath()
    # inner counter, counter-clockwise
    ipts=[(stem_r,95)]
    for i in range(0,31):
        a=-math.pi/2 + math.pi*i/30
        ipts.append((cx+170*math.cos(a), cy+255*math.sin(a)))
    ipts.append((stem_r,605))
    pen.moveTo(ipts[0])
    for p in ipts[1:]: pen.lineTo(p)
    pen.closePath()
    # two bars across, poking out both sides
    for y in (420, 260):
        rect(pen, 10, y, 660, y+52)

def pixel(pen):
    # 7 x 7 grid in Silkscreen-like proportions (cell 100 units)
    rows=[".#####....",
          ".##...#...",
          "##########",
          ".##....#..",
          ".##....#..",
          "##########",
          ".##...#...",
          ".#####...."]
    c=90
    for r,row in enumerate(rows):
        for x,ch in enumerate(row):
            if ch=='#':
                y=(7-r)*c
                rect(pen, x*c, y, x*c+c, y+c)

def vt(pen):
    # VT323's own grid: 40-unit pixels, 14 rows to cap height 560, vertical
    # strokes 2 pixels wide and horizontal ones 1, so it sits with the digits
    rows=["...######...",
          "...#######..",
          "...##....##.",
          "############",
          "...##....##.",
          "...##....##.",
          "...##....##.",
          "...##....##.",
          "...##....##.",
          "############",
          "...##....##.",
          "...##....##.",
          "...#######..",
          "...######..."]
    c=40
    for r,row in enumerate(rows):
        for x,ch in enumerate(row):
            if ch=='#':
                y=(13-r)*c
                rect(pen, x*c, y, x*c+c, y+c)

def build(name, draw, adv, path, asc=900, desc=-200):
    fb=FontBuilder(UPM, isTTF=True)
    glyphs=['.notdef','dirham']
    fb.setupGlyphOrder(glyphs)
    fb.setupCharacterMap({0x20C3:'dirham'})
    pens={}
    p=TTGlyphPen(None); rect(p,0,0,10,10); pens['.notdef']=p.glyph()
    p=TTGlyphPen(None); draw(p); pens['dirham']=p.glyph()
    fb.setupGlyf(pens)
    fb.setupHorizontalMetrics({'.notdef':(500,0),'dirham':(adv,0)})
    fb.setupHorizontalHeader(ascent=asc, descent=desc)
    fb.setupNameTable({'familyName':name,'styleName':'Regular'})
    fb.setupOS2(sTypoAscender=asc, sTypoDescender=desc, usWinAscent=asc, usWinDescent=-desc)
    fb.setupPost()
    fb.save(path)

build('CounterDirham', smooth, 700, '/home/claude/counter-app/assets/fonts/CounterDirham.ttf')
build('CounterDirhamPixel', pixel, 980, '/home/claude/counter-app/assets/fonts/CounterDirhamPixel.ttf')
build('CounterDirhamVT', vt, 520, '/home/claude/counter-app/assets/fonts/CounterDirhamVT.ttf', asc=800, desc=-200)
print('ok')
