"""Makes source/screens/CoopClockPictures.inc: the pictures of the co-op speed switch (p10-clock).

A plate that carries the main panel's left part on at its height, and one key in four states
(raised, under the mouse, sunk, sunk in a pause), 32-bit ARGB. Colours are the panel's own.
Run from coop/: python tools/coop/speed_switch.py
"""
import math
W,H,N=110,26,5
def hx(s): return tuple(int(s[i:i+2],16) for i in (0,2,4))
def grad(stops,t):
    t=min(1,max(0,t))
    for (a,ca),(b,cb) in zip(stops,stops[1:]):
        if t<=b: u=(t-a)/(b-a); return tuple(ca[i]+(cb[i]-ca[i])*u for i in range(3))
    return stops[-1][1]
def G(*s): return [(p,hx(c)) for p,c in s]
def key(px,py,x,y,w,h,sl,r):   # rounded slanted box: signed distance (approximate, unslanted)
    X=px-(x+w/2+sl*((py-y)/h)); Y=py-(y+h/2)
    dx=abs(X)-(w/2-r); dy=abs(Y)-(h/2-r)
    return math.hypot(max(dx,0),max(dy,0))+min(max(dx,dy),0)-r
# The plate goes on at the height of the bar's left part (screen y 693) and falls to the next block:
# its corner is at (876,693) on a 1024x768 screen, the End Turn button's corner minus (23,26).
def left(y): return 1.5+(y*1.0 if y<8 else 8+(y-8)*.62 if y<16 else 13)      # beside the slanted button
def right(y):
    if y<4: return 100-(4-y)**2*.22
    return 100+(y-4)*.62 if y<16 else 107.6
def inside(px,py): return py>=0 and left(py)<=px<=right(py)
shade=G((0,'004068'),(.08,'004870'),(.2,'005080'),(.36,'005080'),(.62,'004068'),(1,'003c60'))
low=G((0,'003c60'),(.6,'003c60'),(1,'003458'))
def plate(px,py):
    d=min(py,(right(py)-px)*.85 if py<17 else 99)      # from the top or the slope
    c=grad(shade,d/11)
    if d>=11: c=grad(low,(py-11)/15)
    return c
def alpha(px,py):      # fades into the bar on both sides
    a=min(1,(px-left(py))/6)
    if py>=16: a=min(a,(right(py)-px)/6)
    return max(0,a)
face=G((0,'1ca0b4'),(.14,'0490a4'),(.5,'007c92'),(.68,'0088a0'),(.86,'14a6b8'),(1,'0c90a4'))
lip=G((0,'3cb4c4'),(.5,'188498'),(1,'0c6078'))
CW,CH=19,17                  # a key's cell; key k's cell is at (KX+(k-1)*KSTEP, KY) on the plate
def plate_at(px,py): return (plate(px,py),alpha(px,py)) if inside(px,py) else None
def key_at(state):
    x,y,w,h,sl=1.2,1.2,12.4,12.6,3.8
    def f(px,py):
        c=None
        if state in ('raised','hover'):
            if key(px,py,x-.9,y+.9,w+.9,h+1.2,sl,3.4)<0: c=hx('000810')
            d=key(px,py,x,y,w,h,sl,3.2)
            if d<0:
                c=grad(lip,(py-y)/h) if d>-.95 else grad(face,(py-y-1)/(h-2))
                if state=='hover': c=tuple(v+(t-v)*.45 for v,t in zip(c,hx('30e0f0')))
        elif key(px,py,x-.3,y,w+.4,h+1.4,sl,3.4)<0:
            c=grad(G((0,'000810'),(.55,'003040'),(1,'2c98ac')),(py-y)/(h+1.4))
            if key(px,py,x+.9,y+2.0,w-1.6,h-1.7,sl*.85,2.6)<0:
                s=G((0,'003c48'),(.5,'145868'),(1,'2c7484')) if state=='paused' else G((0,'006c80'),(.45,'00b0c8'),(1,'14f0ff'))
                c=grad(s,(py-y-2)/(h-1.7))
        return (c,1) if c else None
    return f
def render(f,W,H):
    out=[]
    for y in range(H):
        for x in range(W):
            r=[0,0,0];n=0;al=0
            for j in range(N):
                for i in range(N):
                    s=f(x+(i+.5)/N,y+(j+.5)/N)
                    if s: n+=1; al+=s[1]; r=[a+b for a,b in zip(r,s[0])]
            r,g,b=(round(v/n) for v in r) if n else (0,0,0)
            out.append(round(255*al/N/N)<<24|r<<16|g<<8|b)
    return out
def const(name,px):
    rows=[', '.join('$%08X'%v for v in px[i:i+10]) for i in range(0,len(px),10)]
    return '  %s: array[0..%d] of Cardinal = (\n    %s\n  );\n'%(name,len(px)-1,',\n    '.join(rows))
if __name__=='__main__':
    t='// Made by tools/coop/speed_switch.py; do not edit.\nconst\n  PlateWidth = %d;\n  PlateHeight = %d;\n  KeyWidth = %d;\n  KeyHeight = %d;\n'%(W,H,CW,CH)
    t+=const('PlatePixels',render(plate_at,W,H))
    for n in ('raised','hover','sunk','paused'): t+=const('Key'+n.capitalize()+'Pixels',render(key_at(n),CW,CH))
    open('source/screens/CoopClockPictures.inc','w',newline='\n').write(t)
