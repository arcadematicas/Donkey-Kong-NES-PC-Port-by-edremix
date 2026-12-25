#!/usr/bin/env python3
"""Generate a palette-aware 4x Mesen HD pack for Donkey Kong (World Rev 1).
Usage: gen_dk_hdpack.py <dk-worldrev1.nes> <out-dir>
Keys are the real PaletteColors the game writes; RGB comes from the engine's
NTSC 2C02 palette formula (hw_palette.c) so colours match the native renderer."""
import math, os, struct, sys, zlib
from pathlib import Path

ROM = Path(sys.argv[1] if len(sys.argv) > 1 else 'dk-worldrev1.nes')
OUT = Path(sys.argv[2] if len(sys.argv) > 2 else 'hdpack-src')
SCALE = 4

# --- exact engine NTSC palette (hw_palette.c) ---
_low=[0.350,0.518,0.962,1.550]; _high=[1.094,1.506,1.962,1.962]
_black=0.518; _white=1.962; _att=0.746
def _inphase(h,p): return (h+p)%12<6
def _tb(c): return 0 if c<=0 else (255 if c>=1 else int(c*255.0+0.5))
def nes_rgb(index):
    hue=index&0xF; level=(index>>4)&3
    if hue>13: level=1
    low=_low[level]; high=_high[level]
    if hue==0: low=high
    if hue>12: high=low
    y=u=v=0.0
    for p in range(12):
        s=high if _inphase(hue,p) else low
        s=(s-_black)/(_white-_black)
        ang=math.pi*(p-0.5)/6.0
        y+=s; u+=s*math.cos(ang); v-=s*math.sin(ang)
    y/=12.0; u*=2.0/12.0; v*=2.0/12.0
    r=y+1.140*v; g=y-0.395*u-0.581*v; b=y+2.032*u
    return (_tb(r),_tb(g),_tb(b))

# --- palettes parsed from World Rev 1 PRG ---
d=ROM.read_bytes(); prg=d[16:16+16384]; chr_=d[16+16384:16+16384+8192]
palettes=[]  # (key:int, layer:'bg'/'sp', c1,c2,c3 NES indices)
def add_table(off, sprites=False):
    pal=prg[off+2: off+2+(32 if sprites else 16)]  # skip 3f 00
    bg=pal[0]
    for k in range(4):
        c1,c2,c3=pal[4*k+1],pal[4*k+2],pal[4*k+3]
        key=(bg<<24)|(c1<<16)|(c2<<8)|c3
        palettes.append((key,'bg',c1,c2,c3))
    if sprites:
        for s in range(4):
            c1,c2,c3=pal[16+4*s+1],pal[16+4*s+2],pal[16+4*s+3]
            key=0xFF000000|(c1<<16)|(c2<<8)|c3
            palettes.append((key,'sp',c1,c2,c3))
for off,sp in ((0x355b,True),(0x371c,False),(0x37cd,False),(0x38d9,False)):
    add_table(off,sp)
# dedupe by key+layer
seen=set(); uniq=[]
for p in palettes:
    if (p[0],p[1]) in seen: continue
    seen.add((p[0],p[1])); uniq.append(p)
palettes=uniq
print('palettes:',len(palettes),'BG',sum(1 for p in palettes if p[1]=='bg'),'SP',sum(1 for p in palettes if p[1]=='sp'))

# --- scale2x on colour-index tiles ---
def scale2x(g,w,h):
    out=[[0]*(w*2) for _ in range(h*2)]
    for y in range(h):
        for x in range(w):
            E=g[y][x]
            B=g[max(0,y-1)][x]; D=g[min(h-1,y+1)][x]
            F=g[y][max(0,x-1)]; H=g[y][min(w-1,x+1)]
            e0=e1=e2=e3=E
            if B!=H and D!=F:
                e0 = D if D==B else E
                e1 = F if B==F else E
                e2 = H if D==H else E
                e3 = F if H==F else E
            out[2*y][2*x]=e0; out[2*y][2*x+1]=e1
            out[2*y+1][2*x]=e2; out[2*y+1][2*x+1]=e3
    return out

def decode_tile(t):
    g=[[0]*8 for _ in range(8)]
    for r in range(8):
        lo=t[r]; hi=t[r+8]
        for c in range(8):
            g[r][c]=((lo>>(7-c))&1)|(((hi>>(7-c))&1)<<1)
    return g

def write_png(path,w,h,rgba):
    def chunk(t,b):
        body=t+b
        return struct.pack('>I',len(b))+body+struct.pack('>I',zlib.crc32(body)&0xffffffff)
    sig=b'\x89PNG\r\n\x1a\n'
    ihdr=struct.pack('>IIBBBBB',w,h,8,6,0,0,0)
    stride=w*4; raw=bytearray()
    for y in range(h):
        raw.append(0); raw+=rgba[y*stride:(y+1)*stride]
    idat=zlib.compress(bytes(raw),9)
    with open(path,'wb') as f:
        f.write(sig); f.write(chunk(b'IHDR',ihdr)); f.write(chunk(b'IDAT',idat)); f.write(chunk(b'IEND',b''))

os.makedirs(OUT,exist_ok=True)
T=8*SCALE; COLS=16; N=len(chr_)//16  # 512 tiles
ROWS=math.ceil(N/COLS)
SW,SH=COLS*T,ROWS*T
tiles=[decode_tile(chr_[i*16:i*16+16]) for i in range(N)]
hires=[]
hires.append('<ver>103')
hires.append('<scale>%d'%SCALE)
lines=[]
for pi,(key,layer,c1,c2,c3) in enumerate(palettes):
    rgb=[None,nes_rgb(c1),nes_rgb(c2),nes_rgb(c3)]
    rgba=bytearray(SW*SH*4)
    for ti,g in enumerate(tiles):
        gg=g
        n=1
        while n<SCALE:            # scale2x iterations to reach SCALE
            gg=scale2x(gg,len(gg[0]),len(gg)); n*=2
        tx,ty=(ti%COLS)*T,(ti//COLS)*T
        for y in range(T):
            for x in range(T):
                idx=gg[y][x]
                if idx==0: continue          # transparent -> native backdrop shows
                r,gg_,b=rgb[idx]
                o=((ty+y)*SW+(tx+x))*4
                rgba[o]=r; rgba[o+1]=gg_; rgba[o+2]=b; rgba[o+3]=255
    png='sheet_%02d.png'%pi
    write_png(os.path.join(OUT,png),SW,SH,rgba)
    hires.append('<img>%s'%png)
    for ti in range(N):
        x,y=(ti%COLS)*T,(ti//COLS)*T
        lines.append('<tile>%d,%X,%08X,%d,%d,1,N'%(pi,ti,key,x,y))
    print('sheet',pi,'key %08X'%key,layer,'ok')
hires+=lines
with open(os.path.join(OUT,'hires.txt'),'w',newline='\n') as f:
    f.write('\n'.join(hires)+'\n')
print('hires.txt lines:',len(hires),'sheets:',len(palettes),'sheet %dx%d'%(SW,SH))
