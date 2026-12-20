import math, sys
from PIL import Image, ImageDraw, ImageFilter
S=4096  # 4x supersample of 1024
def sc(v): return int(v*S/1024)
img=Image.new("RGBA",(S,S),(0,0,0,0))
# macOS Big Sur template: 824x824 body at (100,100), radius ~185
x0,y0,x1,y1=sc(100),sc(100),sc(924),sc(924)
# shadow
sh=Image.new("RGBA",(S,S),(0,0,0,0)); d=ImageDraw.Draw(sh)
d.rounded_rectangle((x0,y0+sc(12),x1,y1+sc(12)),radius=sc(185),fill=(0,0,0,90))
sh=sh.filter(ImageFilter.GaussianBlur(sc(14)))
img.alpha_composite(sh)
# gradient body
top=(255,138,76); bot=(236,72,99)
grad=Image.new("RGBA",(S,S))
gd=ImageDraw.Draw(grad)
for y in range(S):
    t=min(max((y-y0)/(y1-y0),0),1)
    gd.line([(0,y),(S,y)],fill=tuple(int(top[i]+(bot[i]-top[i])*t) for i in range(3))+(255,))
mask=Image.new("L",(S,S),0); ImageDraw.Draw(mask).rounded_rectangle((x0,y0,x1,y1),radius=sc(185),fill=255)
img.paste(grad,(0,0),mask)
d=ImageDraw.Draw(img)
W=(255,255,255,255)
cx,cy,r=sc(512),sc(548),sc(255)
lw=sc(62)
# stopwatch ring
d.ellipse((cx-r,cy-r,cx+r,cy+r),outline=W,width=lw)
# crown
d.rounded_rectangle((cx-sc(70),cy-r-sc(118),cx+sc(70),cy-r-sc(58)),radius=sc(30),fill=W)
d.rectangle((cx-sc(24),cy-r-sc(70),cx+sc(24),cy-r+sc(10)),fill=W)
# side button
ang=math.radians(-45)
bx,by=cx+math.cos(ang)*(r+sc(40)),cy+math.sin(ang)*(r+sc(40))
d.line((cx+math.cos(ang)*(r+sc(5)),cy+math.sin(ang)*(r+sc(5)),bx,by),fill=W,width=sc(48))
sx,sy=cx+math.cos(ang)*(r+sc(5)),cy+math.sin(ang)*(r+sc(5))
for (qx,qy) in ((sx,sy),(bx,by)): d.ellipse((qx-sc(24),qy-sc(24),qx+sc(24),qy+sc(24)),fill=W)
# play triangle inside (menu bar start) - rounded
p=[(cx-sc(70),cy-sc(105)),(cx-sc(70),cy+sc(105)),(cx+sc(110),cy)]
d.polygon(p,fill=W)
for (px,py) in p: d.ellipse((px-sc(18),py-sc(18),px+sc(18),py+sc(18)),fill=W)
d.line(p+[p[0]],fill=W,width=sc(36),joint="curve")
out=img.resize((1024,1024),Image.LANCZOS)
out.save(sys.argv[1])
