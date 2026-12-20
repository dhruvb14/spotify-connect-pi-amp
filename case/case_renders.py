from case_model import *  # run from this folder
import vtk
from PIL import Image, ImageDraw, ImageFont
Z=PTK+H   # board underside (flat frame, outer face on z=0)
def scr(x,y,z,L,d=2.5,hd=4.7): # z = underside of head
    return cyl(x,y,z-L,d,L).union(cyl(x,y,z,hd,2).cut(cq.Workplane("XY",origin=(x,y,z+1)).polygon(6,2.3).extrude(2)))
def hole(p,u,v,d): return p.cut(cyl(SU-u,SV-v,Z-5,d,12))
pcb=pb(0,30,0,19.95,Z,Z+1.6)
for a in ((2.03,2.1,3.1),(2.03,17.85,3.1),(21.05,-.4,5),(21.05,20.35,5)): pcb=hole(pcb,*a)
body=pb(3.9,17.8,3.5,15.9,Z-6.5,Z).union(cyl(0,0,PTK-2,9.8,3))
shaft=cyl(0,0,-13,6,13)
knob=cyl(0,0,-19,19,17)
hdr=pb(26,28.5,3.6,16.4,Z-2.5,Z); pins=None
for i in range(5):
    p=pb(27,34,4.6+2.54*i,5.2+2.54*i,Z-2,Z-1.4); pins=p if pins is None else pins.union(p)
sol=None
for u,vs in ((27.2,[4.9+2.54*i for i in range(5)]),(2.4,(7.4,9.9,12.4)),(17.9,(7.4,12.4))):
    for v in vs:
        q=cyl(SU-u,SV-v,Z+1.6,1.8,.8); sol=q if sol is None else sol.union(q)
R=[(2.03,2.1),(2.03,17.85)]; Lf=[(21.05,-1.5),(21.05,21.45)]
P=lambda u,v:(SU-u,SV-v)
sR=[scr(*P(*a),Z+1.6,8) for a in R]; sL=[scr(*P(*a),Z+3.2,8) for a in Lf]
wash=[cyl(*P(*a),Z+1.6,8,1.6).cut(cyl(*P(*a),Z,2.9,9)) for a in Lf]
ov=lambda a,b: round(sum(s.Volume() for s in a.intersect(b).solids().vals()),2)
print("washer contact w/ board (mm2):",[round(ov(w.translate((0,0,-.1)),pcb)/.1,1) for w in wash],"washer vs solder",[ov(w,sol) for w in wash],"washer vs panel",[ov(w,panel) for w in wash],"head vs solder",[ov(s,sol) for s in sR+sL],"body",ov(body,panel))
BK,BL,ME,GO,OR,WH=(.2,.2,.22),(.1,.3,.75),(.78,.78,.8),(.85,.72,.35),(.95,.5,.1),(.75,.75,.75)
def render(items,cam,up,size,zoom,out,labels=()):
    r=vtk.vtkRenderer(); r.SetBackground(1,1,1)
    for i,(p,c,dz) in enumerate(items):
        f=f"/tmp/m{i}.stl"; cq.exporters.export(p,f,tolerance=.03,angularTolerance=.15)
        s=vtk.vtkSTLReader(); s.SetFileName(f); n=vtk.vtkPolyDataNormals(); n.SetInputConnection(s.GetOutputPort()); n.SetFeatureAngle(30)
        m=vtk.vtkPolyDataMapper(); m.SetInputConnection(n.GetOutputPort()); a=vtk.vtkActor(); a.SetMapper(m); a.SetPosition(0,0,dz)
        q=a.GetProperty(); q.SetColor(*c); q.SetAmbient(.3); q.SetDiffuse(.75); q.SetSpecular(.15); r.AddActor(a)
        e=vtk.vtkFeatureEdges(); e.SetInputConnection(s.GetOutputPort()); e.SetFeatureAngle(35); e.BoundaryEdgesOff()
        em=vtk.vtkPolyDataMapper(); em.SetInputConnection(e.GetOutputPort()); em.ScalarVisibilityOff(); ea=vtk.vtkActor(); ea.SetMapper(em); ea.SetPosition(0,0,dz); ea.GetProperty().SetColor(.05,.05,.05) if c!=BK else ea.GetProperty().SetColor(.5,.5,.5); r.AddActor(ea)
    w=vtk.vtkRenderWindow(); w.SetOffScreenRendering(1); w.SetMultiSamples(8); w.SetSize(*size); w.AddRenderer(r)
    k=r.GetActiveCamera(); k.SetFocalPoint(0,0,0); k.SetPosition(*cam); k.SetViewUp(*up); k.SetViewAngle(18); r.ResetCamera(); k.Zoom(zoom); r.ResetCameraClippingRange(); w.Render()
    g=vtk.vtkWindowToImageFilter(); g.SetInput(w); pw=vtk.vtkPNGWriter(); pw.SetFileName(out); pw.SetInputConnection(g.GetOutputPort()); pw.Write()
    im=Image.open(out).convert("RGB"); d=ImageDraw.Draw(im); F=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",27)
    for t,(tx,ty),pt in labels:
        co=vtk.vtkCoordinate(); co.SetCoordinateSystemToWorld(); co.SetValue(*pt); X,Y=co.GetComputedDisplayValue(r); Y=size[1]-Y
        b=d.multiline_textbbox((tx,ty),t,font=F); sx=b[2]+8 if X>b[2] else (b[0]-8 if X<b[0] else (b[0]+b[2])/2); sy=(b[1]+b[3])/2 if not b[0]<=X<=b[2] else (b[3]+6 if Y>b[3] else b[1]-6)
        d.line([(sx,sy),(X,Y)],fill=(200,30,30),width=4); d.ellipse([X-7,Y-7,X+7,Y+7],fill=(200,30,30)); d.multiline_text((tx,ty),t,font=F,fill=(20,20,20))
    im.save(out)
if __name__=="__main__":
    enc=[(pcb,BL),(body,ME),(shaft,ME),(hdr,BK),(pins,GO),(sol,ME)]
    E=26
    it=[(panel,BK,0)]+[(a,c,E) for a,c in enc]+[(w,OR,E+14) for w in wash]+[(s,ME,E+14) for s in sR]+[(s,ME,E+26) for s in sL]
    tp=lambda a,z:(*P(*a),z)
    render(it,(-.45,-1.5,1.0),(0,0,1),(1080,1200),1.0,"pi_amp_rotary_exploded.png",[
      ("Screw\nM2.5 x 8",(30,60),tp(Lf[1],Z+E+26+4)),("Printed washer",(30,400),(P(*Lf[1])[0]-3,P(*Lf[1])[1],Z+E+16)),
      ("Screw\nM2.5 x 8,\nno washer",(860,200),tp(R[1],Z+E+17)),("Encoder\nboard",(890,560),(8,-9,Z+E+1)),("Front panel",(820,1120),(24,-12,PTK))])
    it=[(panel,BK,0)]+[(a,c,0) for a,c in enc]+[(w,OR,0) for w in wash]+[(s,ME,0) for s in sR+sL]
    render(it,(-.25,-.9,1.8),(0,1,0),(1080,900),1.15,"pi_amp_rotary_assembled.png",[
      ("Washer overlaps\nthe board edge",(30,30),(P(*Lf[0])[0]-3,P(*Lf[0])[1],Z+3.2)),("Screws go through\nthe board",(730,30),tp(R[0],Z+4)),
      ("Pins",(40,820),(SU-33,SV-12.8,Z-1.5))])
    # board stack
    def bd(x1,y0,y1,z,hs):
        b=box(0,x1,y0,y1,z,z+1.5)
        for h in hs: b=b.cut(cyl(*h,z-1,2.75,4))
        return b
    pi=bd(85,0,56,PZ,HOLES); ports=box(65.5,87,2.25,18.25,PT,PT+13.5).union(box(69.5,87,21.6,36.4,PT,PT+16)).union(box(69.5,87,39.6,54.4,PT,PT+16))
    hat=bd(65,-1,56,HB,HOLES); jk=box(9.3,18.3,-2.5,12,HT,HT+11); sp=box(25.1,35.3,-1,7,HT,HT+10).union(box(44.4,54.6,-1,7,HT,HT+10)); gp=box(7.1,57.9,50,55,HT,HT+2.5)
    st=None; ss=None; ft=None
    for x,y in HOLES:
        q=cyl(x,y,PT,6,GAP).cut(cyl(x,y,PT-1,2.9,20)); st=q if st is None else st.union(q)
        q=scr(x,y,HT,20); ss=q if ss is None else ss.union(q)
    for x,y in FEET:
        q=cyl(x,y,-4,12,4).union(cyl(x,y,-.1,4.9,2.3)); ft=q if ft is None else ft.union(q)
    tray=base.intersect(box(-20,120,-20,100,-1,9))
    GR=(.15,.55,.25)
    render([(ft,OR,-22),(tray,BK,0),(pi,GR,28),(ports,ME,28),(st,OR,48),(hat,(.1,.45,.5),68),(jk,BK,68),(sp,BL,68),(gp,BK,68),(ss,ME,96)],(-.7,-2.2,.75),(0,0,1),(1080,1500),1.0,"pi_amp_board_stack.png",[
      ("4 screws\nM2.5 x 20",(30,40),(3.5,3.5,HT+98)),("DigiAMP+",(880,330),(64,0,HB+69)),("4 round\nstandoffs",(30,560),(.6,3.5,PT+54)),
      ("Pi 3",(960,700),(84,0,PZ+29)),("Base (lower part\nonly shown)",(30,1010),(0,YI0-W,6)),("4 feet, pegs\npush into base",(400,1420),(75,-3.4,-24))])
