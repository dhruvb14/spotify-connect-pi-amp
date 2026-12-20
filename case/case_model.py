import cadquery as cq, math
# Pi frame: x 0..85 (SD -> USB), y 0..56 (HDMI edge -> GPIO edge), z=0 underside of floor
W=2.4; FL=2.4; POST=5.0; PCB=1.4; GAP=11.0
XI0,XI1,YI0,YI1=-3.0,88.3,-3.5,76.0      # inner cavity
TOP=46.0; LID=2.4
PZ=FL+POST; PT=PZ+PCB; HB=PT+GAP; HT=HB+1.6
KX,KZ,KD=(XI0+XI1)/2,24.0,7.4            # knob hole
HOLES=[(3.5,3.5),(61.5,3.5),(3.5,52.5),(61.5,52.5)]
LS=[(XI0+4,YI1-4),(XI1-4,YI1-4)]         # lid screws
FEET=[(13,2.5),(75,2.5),(13,69),(73,69)]
def box(x0,x1,y0,y1,z0,z1): return cq.Workplane("XY").box(x1-x0,y1-y0,z1-z0,centered=False).translate((x0,y0,z0))
def cyl(x,y,z0,d,h): return cq.Workplane("XY",origin=(x,y,z0)).circle(d/2).extrude(h)

base=box(XI0-W,XI1+W,YI0-W,YI1+W,0,TOP).edges("|Z").fillet(4).faces("<Z").edges().chamfer(0.6)
base=base.cut(box(XI0,XI1,YI0,YI1,FL,TOP+1).edges("|Z").fillet(1.6))
for x,y in HOLES: base=base.union(cyl(x,y,FL-.2,6.4,POST+.2))
for x,y in LS: base=base.union(box(*((XI0-.5,x+4) if x<40 else (x-4,XI1+.5)),y-4,YI1+.5,FL-.2,TOP-.0))
for x,y in HOLES: base=base.cut(cyl(x,y,1.0,2.1,20))
for x,y in LS: base=base.cut(cyl(x,y,TOP-14,2.6,20))
for x,y in FEET: base=base.cut(cyl(x,y,-1,5.2,10))
# ports side (+x): outer relief then windows
base=base.cut(box(XI1+1.4,XI1+W+1,0.2,56.5,5.5,29.5))
def wx(y0,y1,z0,z1): return box(XI1-.5,XI1+W+1,y0,y1,z0,z1)
base=base.cut(wx(10.25-8.6,10.25+8.6,PT-.5,PT+14.4))
for y in (29,47): base=base.cut(wx(y-7.8,y+7.8,PT-.5,PT+17))
# SD access (-x): side window plus floor notch to pinch the card
base=base.cut(box(XI0-W-1,XI0+.5,19,37,-1,PT+7)).cut(box(XI0-W-1,5,19,37,-1,FL+1))
# back (-y)
def wy(xc,w,z0,z1): return box(xc-w/2,xc+w/2,YI0-W-1,YI0+.5,z0,z1)
base=base.cut(wy(13.8,13.4,HT-.8,HT+14.4))
for x in (30.2,49.5): base=base.cut(wy(x,12.4,HT-.6,HT+12.4))
def txt(s,x,z,sz): return cq.Workplane("XZ",origin=(x,YI0-W+.5,z)).text(s,sz,2,combine=False,kind="bold")
base=base.cut(txt("12-24V DC",13.8,15.5,3.6))
for x in (30.2,49.5):
    base=base.cut(txt("-",x-2.6,16.2,6)).cut(txt("+",x+2.6,16,6))
# knob hole
OH=26; SILL=8.0; YO=YI1+W; PTK=2.0; GY1=YO-1.2; GY0=GY1-2.25   # opening half width, groove
base=base.union(box(KX-OH-5,KX+OH+5,GY0-1.6,YI1+.5,FL-.2,TOP))
base=base.cut(box(KX-OH,KX+OH,GY0-5,YO+1,SILL,TOP+1)).cut(box(KX-OH-3,KX+OH+3,GY0,GY1,SILL-2,TOP+1))
# vents: floor, both sides high up, behind-the-bay sides
for i in range(8):
    x=12+i*6
    if x<58: base=base.cut(box(x,x+3,12,44,-1,FL+1))
for y0 in (6,14,22,30,38,46,54,62):
    base=base.cut(box(XI0-W-1,XI0+.5,y0,y0+3,24,39))
    base=base.cut(box(XI1-.5,XI1+W+1,y0,y0+3,32,40))
# lid hook slots in back wall, finger notch at front
HK=[(6,22),(63,79)]
for a,b in HK: base=base.cut(box(a,b,YI0-1.4,YI0+.5,TOP-4.2,TOP-1.5))

c=.3; L0=TOP-4.2
lid=box(XI0-W,XI1+W,YI0-W,YI1+W,TOP,TOP+LID).edges("|Z").fillet(4).faces(">Z").edges().chamfer(.6)
lip=box(XI0+c,XI1-c,YI0+c,YI1-c,L0,TOP+.1).edges("|Z").fillet(1.3).cut(box(XI0+c+1.8,XI1-c-1.8,YI0+c+1.8,YI1-c-1.8,L0-1,TOP+.1))
for x,y in LS: lip=lip.cut(box(x-4.6-(5 if x<40 else 0),x+4.6+(5 if x>40 else 0),y-4.6,YI1+1,L0-1,TOP))
lip=lip.cut(box(XI0+6,XI1-6,YI1-8,YI1+1,L0-1,TOP))
lid=lid.union(lip)
for a,b in HK:  # 1.1 mm hooks, sloped on the lower side for support-free printing upside down
    p=(cq.Workplane("YZ",origin=(a+.6,0,0)).polyline([(YI0+c+.2,L0+.2),(YI0+c-.1,L0+.2),(YI0-.9,L0+.8),(YI0-.9,L0+1.5),(YI0+c+.2,L0+2.6)]).close().extrude(b-a-1.2))
    lid=lid.union(p)
for x,y in LS: lid=lid.cut(cyl(x,y,TOP-1,3.5,10)).cut(cyl(x,y,TOP+1.4,6.4,5))
for j,(y0,y1) in enumerate([(2,25),(29,52)]):
    for i in range(12):
        x=6.5+i*6.2; lid=lid.cut(box(x,x+3,y0,y1,TOP-.1,TOP+5))

# small parts plate
parts=None
def add(p):
    global parts; parts=p if parts is None else parts.union(p)
for i in range(4):
    add(cyl(i*10,0,0,6,11).cut(cyl(i*10,0,-1,2.9,20)))                                   # 11 mm round
    add(cq.Workplane("XY",origin=(i*10,10,0)).polygon(6,6.9).extrude(12).cut(cyl(i*10,10,-1,2.9,20))) # 12 mm hex
    add(cyl(i*15-2,23,0,12,4).faces("<Z").edges().chamfer(.5).union(cyl(i*15-2,23,3.9,4.9,2.3)))     # feet
# front panel, modelled flat: outer face on bed. px = u (photo left->right), py = -v (photo top->down), shaft at origin
SU,SV=10.8,9.7; H=7.0
def pb(u0,u1,v0,v1,z0,z1): return box(SU-u1,SU-u0,SV-v1,SV-v0,z0,z1)  # seen from the inside, so u runs right to left
PB=SILL-2+.2; PTOP=TOP-.15
panel=box(-OH-2.75,OH+2.75,PB-KZ,PTOP-KZ,0,PTK).cut(cyl(0,0,-1,11,9))
for m in (0,1):
    f=(lambda v0,v1:(v0,v1)) if m==0 else (lambda v0,v1:(19.95-v1,19.95-v0))
    for u0,u1,v0,v1,h in ((-2,3.4,-2,4.8,H),(-2,5,-2,2.95,H),(18.6,23.5,-4,3.2,H),(18.6,23.5,-4,-.3,H+1.5)):
        panel=panel.union(pb(u0,u1,*f(v0,v1),PTK-.1,PTK+h))
    for u,v in ((2.03,2.1),(21.05,-1.5)):
        v=v if m==0 else 19.95-v
        panel=panel.cut(cyl(SU-u,SV-v,1.2,2.1,20))
def place(p): return p.rotate((0,0,0),(1,0,0),90).translate((KX,GY1-.1,KZ))  # true rotation, cannot mirror
panel_in=place(panel)
for i in range(2): add(cyl(44,i*11,0,8,1.6).cut(cyl(44,i*11,-1,2.9,9)))
if __name__=="__main__":
    ex=cq.exporters.export
    lidp=lid.rotate((0,0,0),(1,0,0),180); bb=lidp.val().BoundingBox(); lidp=lidp.translate((-bb.xmin,-bb.ymin,-bb.zmin))
    out={"v2_1_front_panel":panel.translate((30,25,0)),"v2_2_base":base.translate((-XI0+W,-YI0+W,0)),"v2_3_lid":lidp,"v2_4_small_parts":parts.translate((10,5,0))}
    import trimesh
    for n,p in out.items():
        f=f"pi_amp_{n}.stl"; ex(p,f,tolerance=.02,angularTolerance=.15)
        m=trimesh.load(f); print(n,"watertight",m.is_watertight,"bodies",m.body_count,"size",m.extents.round(1),"g(solid PETG)",round(m.volume*1.27/1000,1),"valid",p.val().isValid())
    # mock-up of the boards
    mk=dict(
     pi=box(0,85,0,56,PZ,PT), eth=box(65.5,87.1,10.25-8,10.25+8,PT,PT+13.5),
     usb1=box(69.5,87.1,29-7.4,29+7.4,PT,PT+16), usb2=box(69.5,87.1,47-7.4,47+7.4,PT,PT+16),
     hdmi=box(24.5,39.5,-1.3,10,PT,PT+6.5), audio=box(50.2,56.8,-2.6,12,PT,PT+6), musb=box(6.8,14.4,-1.2,5,PT,PT+3),
     sd=box(-2.6,12,22.5,33.5,PZ-1.6,PZ), hat=box(0,65,-1,56,HB,HT),
     jack=box(9.3,18.3,-2.5,12,HT,HT+11), spk1=box(25.1,35.3,-1,7,HT,HT+10), spk2=box(44.4,54.6,-1,7,HT,HT+10),
     gpio=box(7.1,57.9,50,55,HT,HT+8.5), wires=box(22,38,50,55,HT+2.5,HT+23),
     encpcb=place(pb(0,30,0,19.95,PTK+H,PTK+H+1.6).cut(cyl(SU-21.05,SV+.4,0,5,20)).cut(cyl(SU-21.05,SV-20.35,0,5,20))),
     enc=place(pb(3.9,17.8,3.5,15.9,PTK+H-6.5,PTK+H).union(pb(1.0,18.9,6.6,13.7,PTK+H-4,PTK+H)).union(cyl(0,0,PTK-.2,9.8,1.8)).union(cyl(0,0,0,6,0.1).translate((0,0,-15)).union(cyl(0,0,-15,6,20)))),
     dup=place(pb(26,42,3.4,16.6,PTK+H-4.5,PTK+H)),
     screws=cyl(3.5,3.5,HT+1.6-.0,4.8,2).union(cyl(61.5,3.5,HT,4.8,2)))
    for nm,case in(("base",base),("lid",lid),("panel",panel_in)):
        for k,v in mk.items():
            vol=sum(s.Volume() for s in case.intersect(v).solids().vals())
            if vol>.01: print("COLLISION",nm,k,round(vol,2))
    print("base/lid overlap",sum(s.Volume() for s in base.intersect(lid).solids().vals()))
    ov=lambda a,b: round(sum(q.Volume() for q in a.intersect(b).solids().vals()),3)
    print("panel/base",ov(panel_in,base),"panel/lid",ov(panel_in,lid))
    for k in ("enc","encpcb","dup"): print("panel vs",k,ov(panel_in,mk[k]))
    print("control, panel pushed 3 mm sideways must collide:",ov(panel_in.translate((3,0,0)),base),"encoder 3 mm:",ov(panel_in.translate((3,0,0)),mk["enc"]))
    print("world x of notch posts < knob x (header to viewer's right from the front):",panel_in.intersect(box(-99,99,-99,GY1-5,-99,99)).val().BoundingBox().xmin,KX)
    # slide test: panel + encoder lifted straight up must never hit the base
    for dz in (5,15,25,40):
        print("lift",dz,[ov(base,q.translate((0,0,dz))) for q in (panel_in,mk["enc"],mk["encpcb"],mk["dup"])])
    for n,p in dict(panel=panel_in,base=base,lid=lid,**mk).items(): ex(p,f"/tmp/v_{n}.stl",tolerance=.05,angularTolerance=.2)
