"""Procedural weapon + hand meshes for CS Mini. Pure Python.
Coords (cm): x = forward, y = right, z = up. Origin matches the old box guns."""
import math, os

def sub(a,b): return (a[0]-b[0],a[1]-b[1],a[2]-b[2])
def add(a,b): return (a[0]+b[0],a[1]+b[1],a[2]+b[2])
def mul(a,s): return (a[0]*s,a[1]*s,a[2]*s)
def dot(a,b): return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def norm(a):
    l=math.sqrt(dot(a,a)) or 1.0
    return mul(a,1/l)

class Mesh:
    def __init__(s): s.solids=[]            # (material, faces, smooth)
    def solid(s,mat,faces,smooth=False):
        # force outward winding (positive signed volume)
        vol=0
        for f in faces:
            for i in range(1,len(f)-1): vol+=dot(f[0],cross(f[i],f[i+1]))
        if vol<0: faces=[f[::-1] for f in faces]
        s.solids.append((mat,faces,smooth))

def area2(p): return sum(p[i-1][0]*p[i][1]-p[i][0]*p[i-1][1] for i in range(len(p)))

def earclip(p):
    idx=list(range(len(p))); tris=[]
    def cr(a,b,c): return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
    guard=0
    while len(idx)>3 and guard<1000:
        guard+=1
        for k in range(len(idx)):
            i,j,l=idx[k-1],idx[k],idx[(k+1)%len(idx)]
            if cr(p[i],p[j],p[l])<=1e-9: continue
            if any(cr(p[i],p[j],p[m])>=0 and cr(p[j],p[l],p[m])>=0 and cr(p[l],p[i],p[m])>=0
                   for m in idx if m not in (i,j,l)): continue
            tris.append((i,j,l)); idx.pop(k); break
    tris.append(tuple(idx[:3])); return tris

def prism(m,mat,pts,w,c=0.45,y=0.0):
    """Side silhouette [(x,z)...] extruded to width w with chamfered edges."""
    if area2(pts)<0: pts=pts[::-1]
    n=len(pts); c=min(c,w*0.3); inner=[]
    for i in range(n):
        a,b,d=pts[i-1],pts[i],pts[(i+1)%n]
        def left(u,v):
            dx,dz=v[0]-u[0],v[1]-u[1]; l=math.hypot(dx,dz) or 1
            return (-dz/l,dx/l)
        n1,n2=left(a,b),left(b,d)
        k=c/max(0.5,1+n1[0]*n2[0]+n1[1]*n2[1])
        inner.append((b[0]+(n1[0]+n2[0])*k,b[1]+(n1[1]+n2[1])*k))
    h=w/2
    def ring(poly,yy): return [(x,y+yy,z) for x,z in poly]
    rings=[ring(inner,-h),ring(pts,-h+c),ring(pts,h-c),ring(inner,h)]
    faces=[]
    for r in range(3):
        for i in range(n):
            j=(i+1)%n
            faces.append([rings[r][i],rings[r][j],rings[r+1][j],rings[r+1][i]])
    for t in earclip(inner):
        faces.append([rings[0][i] for i in t][::-1])
        faces.append([rings[3][i] for i in t])
    # wind side walls consistently with caps
    faces=[f[::-1] if len(f)==4 else f for f in faces]
    m.solid(mat,faces)

def box(m,mat,x0,x1,z0,z1,w,c=0.35,y=0.0):
    prism(m,mat,[(x0,z0),(x1,z0),(x1,z1),(x0,z1)],w,c,y)

def loft(m,mat,path,radii,n=20,smooth=True,squash=1.0):
    """Tube along 3D points with a radius at each point, capped."""
    rings=[]
    for i,p in enumerate(path):
        t=norm(sub(path[min(i+1,len(path)-1)],path[max(i-1,0)]))
        if math.dist(path[min(i+1,len(path)-1)],path[max(i-1,0)])<1e-6: t=(1,0,0)
        ref=(0,0,1) if abs(t[2])<0.9 else (1,0,0)
        u=norm(cross(ref,t)); v=cross(t,u)
        rings.append([add(p,add(mul(u,radii[i]*math.cos(2*math.pi*k/n)),
                               mul(v,radii[i]*squash*math.sin(2*math.pi*k/n)))) for k in range(n)])
    faces=[]
    for i in range(len(rings)-1):
        for k in range(n):
            j=(k+1)%n
            faces.append([rings[i][k],rings[i][j],rings[i+1][j],rings[i+1][k]])
    faces.append(rings[0][::-1]); faces.append(rings[-1][:])
    m.solid(mat,faces,smooth)

def tube(m,mat,x0,x1,r,z,y=0.0):
    """Round part along the bore, with small edge chamfers."""
    c=min(0.25,r*0.25,(x1-x0)*0.25)
    loft(m,mat,[(x0,y,z),(x0+c,y,z),(x1-c,y,z),(x1,y,z)],[r-c,r,r,r-c],24)

def guard(m,x,z,l=6.5,d=3.2,mat="dark"):
    t=0.55
    prism(m,mat,[(x,z),(x,z-d+1),(x+1,z-d),(x+l-1,z-d),(x+l,z-d+1),(x+l,z),
        (x+l-t,z),(x+l-t,z-d+1.2),(x+l-1.2,z-d+t),(x+1.2,z-d+t),(x+t,z-d+1.2),(x+t,z)],1.4,0.15)
    prism(m,"steel",[(x+2.6,z),(x+3.5,z),(x+3.0,z-1.4),(x+3.4,z-2.3),(x+2.8,z-2.3),(x+2.3,z-1.2)],0.7,0.1)

def rail(m,x0,x1,z,w=2.2):
    box(m,"dark",x0,x1,z,z+0.6,w*0.7,0.1)
    x=x0
    while x+0.7<=x1: box(m,"dark",x,x+0.7,z+0.5,z+1.1,w,0.12); x+=1.35

def pistol(kind):
    m=Mesh(); s=1.25 if kind=="deagle" else 1.0
    P=lambda pts:[(x*s,z*s) for x,z in pts]
    slide="silver" if kind=="deagle" else "dark"
    if kind=="glock": sl=[(-7,2),(17.8,2),(17.8,5.8),(17,6.4),(-6.4,6.4),(-7,5.8)]
    elif kind=="deagle": sl=[(-7,2),(18,2),(18,4),(16,6.8),(-5.5,6.8),(-7,5.5)]
    else: sl=[(-7,2),(17,2),(17.8,3),(17.8,5),(16,6.4),(-5.8,6.4),(-7,5)]
    prism(m,slide,P(sl),3.2*s,0.6*s)
    for i in range(6):
        x=-6+i*0.75
        for side in (-1.62,1.62): box(m,"poly",x*s,(x+0.35)*s,2.7*s,5.7*s,0.18,0.05,side*s)
    box(m,"poly",2.5*s,8*s,4.2*s,5.9*s,0.2,0.05,1.62*s)     # ejection port
    prism(m,"poly",P([(-6.8,2.1),(16.5,2.1),(16.5,0.6),(15,-0.6),(6.5,-0.6),(5.5,-1.5),(-1,-1.5),(-4,0.2),(-6.8,0.8)]),3.0*s,0.45*s)
    prism(m,"poly",P([(-5.5,0.8),(0.4,0.2),(-1.2,-5),(-3.2,-11.8),(-9,-10.8),(-7.2,-4),(-7.2,-0.5),(-8.2,1.2),(-6.6,1.8)]),3.0*s,0.8*s)
    prism(m,"rubber",P([(-5.6,-1.4),(-1.3,-1.8),(-3.8,-10),(-8,-9.3),(-6.2,-3)]),3.3*s,0.35*s)
    prism(m,"steel",P([(-3.1,-11.6),(-9.2,-10.6),(-9.5,-11.8),(-3.4,-12.9)]),3.2*s,0.35)
    guard(m,0.2*s,-1.2*s,6.3*s,3.3*s,"poly")
    tube(m,"steel",17.3*s,19.2*s,0.75*s,4.2*s)
    tube(m,"rubber",19.0*s,19.3*s,0.4*s,4.2*s)
    box(m,"dark",-6*s,-4.6*s,6.2*s,7.4*s,2.2*s,0.2)
    box(m,"dark",15.2*s,16.2*s,6.2*s,7.3*s,0.7*s,0.15)
    if kind=="usp":
        tube(m,"poly",19,39,1.65,4.2); tube(m,"steel",38.6,39.8,1.75,4.2); tube(m,"rubber",39.6,40,0.6,4.2)
    if kind=="deagle": rail(m,3,21,8.3,1.8)
    return m

def ak47():
    m=Mesh()
    prism(m,"dark",[(-15,-3.8),(17,-3.8),(17,3.2),(-13,3.2),(-15,1.5)],4.6,0.55)
    prism(m,"steel",[(-13,3),(14,3),(14,5),(11,6.4),(-9,6.4),(-13,4.6)],4.0,1.2)
    for x in (-6,-2,2): box(m,"dark",x,x+0.5,4.2,6.55,4.1,0.1)
    prism(m,"wood",[(-15,2),(-15,-3.5),(-26,-7),(-45,-10.5),(-46,-1.5),(-30,0.2),(-18,2)],4.2,1.2)
    prism(m,"dark",[(-45,-10.7),(-46,-1.3),(-47.3,-1.6),(-46.4,-11)],4.4,0.4)
    prism(m,"wood",[(-9,-3.5),(-4.6,-3.5),(-8,-12),(-9.5,-15.5),(-14,-14),(-11.5,-9)],3.0,0.9)
    guard(m,-4.5,-3.6,7,3.6)
    # curved magazine: arc sweeping forward and down
    o=(21.0,-3.2); front=[]; back=[]
    for i in range(10):
        a=math.radians(180+i*4.6)
        back.append((o[0]+17.5*math.cos(a),o[1]+17.5*math.sin(a)*1.15))
        front.append((o[0]+10.5*math.cos(a),o[1]+10.5*math.sin(a)*1.45))
    prism(m,"tan",back+front[::-1],2.8,0.6)
    for r,k in ((15.6,1.2),(12.6,1.35)):
        strip=lambda rr:[(o[0]+rr*math.cos(math.radians(183+i*4.4)),o[1]+rr*k*math.sin(math.radians(183+i*4.4))) for i in range(9)]
        prism(m,"wood_dark",strip(r)+strip(r-0.55)[::-1],3.0,0.1)
    prism(m,"wood",[(17,-3.8),(39,-3),(40,-1.8),(40,1.6),(17,1.6)],4.8,1.3)
    for x in (22,27,32): box(m,"wood_dark",x,x+3,-1.6,-0.4,5.0,0.2)
    prism(m,"wood_dark",[(17,2.6),(36,2.6),(36,5),(33,6),(18,6),(17,5)],3.8,1.3)
    box(m,"dark",16,18.5,1.2,6,4.4,0.4); box(m,"dark",39,41,-2.6,4,4.4,0.4)
    tube(m,"steel",36,49,1.05,4.6); tube(m,"dark",40,66,0.85,1.4)
    box(m,"dark",47,50.5,0.3,5.8,2.4,0.3)
    tube(m,"dark",60,63,1.35,1.4)
    prism(m,"dark",[(60,2.4),(63,2.4),(62.3,8),(61.4,9.4),(60.6,8)],1.0,0.2)
    tube(m,"steel",65.5,71,1.4,1.4); tube(m,"rubber",70.8,71.2,0.7,1.4)
    tube(m,"steel",49,64,0.35,-0.3)
    prism(m,"dark",[(9,6.3),(14.5,6.3),(14.5,7),(11,7.9),(9,7.4)],2.0,0.3)
    loft(m,"steel",[(-2,2.2,2),(-2,4.6,2),(-2,5.4,2)],[0.55,0.55,0.8],14)
    prism(m,"steel",[(-9,3),(3,4),(3,4.7),(-9,3.9)],0.35,0.1,2.45)
    return m

def m4():
    m=Mesh()
    prism(m,"dark",[(-12,0.2),(17,0.2),(17,5.8),(-11,5.8),(-13,4.5),(-13,1)],4.4,0.6)
    prism(m,"steel",[(-13,0.6),(16,0.6),(16,-4.5),(11,-4.5),(10,-6),(2,-6),(1,-3.5),(-6,-4),(-9,-3),(-13,-2.5)],4.2,0.55)
    box(m,"poly",2,9,2,4.6,0.25,0.05,2.25)
    rail(m,-11,17,5.7)
    tube(m,"dark",-28,-12,1.9,1.6)
    prism(m,"poly",[(-24,3.9),(-44,3.9),(-46,2),(-46,-8),(-43,-8.5),(-33,-3.5),(-24,-1)],4.0,1.0)
    prism(m,"rubber",[(-46,3.6),(-47.5,3),(-47.5,-8),(-46,-8.3)],4.4,0.5)
    prism(m,"poly",[(-9,-2.8),(-4.5,-3.5),(-8.5,-13),(-13.5,-11.8),(-10.5,-6)],2.9,0.9)
    guard(m,-4.5,-3.4,6.5,3.4)
    prism(m,"steel",[(3,-5),(9.6,-5),(10.6,-13),(12.6,-21),(6,-22.2),(4,-14)],2.6,0.45)
    prism(m,"dark",[(5.8,-21.9),(12.8,-20.8),(13.2,-22.6),(6.2,-23.8)],3.0,0.4)
    prism(m,"poly",[(17,-1.8),(45,-1.8),(46,-0.8),(46,4.8),(17,4.8)],5.2,1.7)
    for x in range(20,43,5):
        for s in (-2.6,2.6): box(m,"rubber",x,x+3.2,0.5,2.3,0.2,0.05,s)
    rail(m,17,45,4.7)
    tube(m,"dark",45,71,0.95,1.6); tube(m,"poly",52,72,2.5,1.6); tube(m,"dark",71,74.5,2.7,1.6)
    tube(m,"rubber",74.3,74.8,0.8,1.6)
    prism(m,"dark",[(39,5.5),(43,5.5),(42,9),(40.5,9.4)],1.4,0.25)
    prism(m,"dark",[(-10,6),(-5,6),(-6,9.2),(-8.5,9.2)],2.8,0.4)
    return m

def awp():
    m=Mesh()
    prism(m,"olive",[(-44,4),(-45.5,-9),(-40,-9.5),(-24,-6),(-18,-9),(-13,-12.5),(-8,-12),(-9,-5),(-3,-4),(20,-4.5),(34,-2.5),(34,1.2),(-20,1.8),(-28,4.6)],6.0,1.6)
    prism(m,"olive_dark",[(-40,4),(-24,4.3),(-26,6.6),(-38,6.6)],5.0,1.4)
    prism(m,"rubber",[(-44,4),(-47,3.6),(-47,-9),(-45.5,-9)],6.2,0.6)
    guard(m,-7.5,-4,7,3.6)
    box(m,"dark",-2,7,-9.5,-3.5,3.6,0.7)
    tube(m,"dark",-13,18,2.3,2.6); box(m,"steel",-5,5,1.8,4.4,4.8,0.5)
    tube(m,"dark",18,82,1.15,2.4)
    tube(m,"steel",80,89,1.8,2.4); tube(m,"rubber",88.8,89.2,0.9,2.4)
    for x in (82,85): box(m,"rubber",x,x+1.4,1.9,2.9,3.8,0.15)
    loft(m,"dark",[(x,0,12.5) for x in (-18,-13,-9,-6,17,20,26,32)],[3.6,3.6,2.7,2.3,2.3,2.9,4.3,4.3],28,False)
    tube(m,"glass",31.9,32.25,3.7,12.5); tube(m,"glass",-18.25,-17.9,3.0,12.5)
    loft(m,"steel",[(3,0,14.5),(3,0,16.8)],[1.4,1.4],16)
    loft(m,"steel",[(3,2,12.5),(3,4.4,12.5)],[1.4,1.4],16)
    for x in (-5,14):
        box(m,"dark",x,x+2.6,4,10.6,2.4,0.4); tube(m,"steel",x,x+2.6,2.6,12.5)
    loft(m,"silver",[(-5.5,2,3),(-5.5,4.6,2.6),(-6,7,0.6)],[0.7,0.6,0.55],14)
    loft(m,"rubber",[(-6,7,1.5),(-6.1,7.4,0.8),(-6.2,7.8,0),(-6.3,8.1,-0.7)],[0.5,1.25,1.25,0.5],16)
    return m

def mp9():
    m=Mesh()
    prism(m,"poly",[(-10,-4.2),(16,-4.2),(22,-2),(22,3),(19,4.6),(-10,4.6)],5.8,1.1)
    rail(m,-9,19,4.5,2.4)
    for x in (10,13,16):
        for s in (-2.9,2.9): box(m,"rubber",x,x+1.8,-1.2,1.6,0.25,0.06,s)
    tube(m,"steel",21,30,1.2,1.6); tube(m,"dark",29,34.5,1.9,1.6); tube(m,"rubber",34.3,34.7,0.7,1.6)
    prism(m,"poly",[(-7,-4),(-1.5,-4),(-4,-10),(-5.5,-15.5),(-11,-14.5),(-9,-8)],3.6,1.0)
    prism(m,"dark",[(-5.8,-15),(-10.4,-14.3),(-13,-32),(-9,-33)],2.6,0.4)
    box(m,"steel",-13.6,-8.4,-34.5,-32.5,3.0,0.4)
    guard(m,-1.5,-4,6.5,3.4,"poly")
    prism(m,"poly",[(14,-4),(19,-4),(17.8,-10),(15,-10)],2.8,0.9)
    for y in (-3.4,3.4): loft(m,"dark",[(-10,y,2.5),(-24,y,2.5)],[0.55,0.55],12)
    box(m,"rubber",-26,-23.5,-6,4,8,0.6)
    box(m,"dark",-1,4,5.4,7,4,0.4)
    for y in (-1.8,1.8): box(m,"dark",0,2.6,6.8,11,0.6,0.15,y)
    box(m,"dark",0,2.6,10.4,11,4.2,0.15); box(m,"red",1.1,1.4,8.7,9.2,0.5,0.05)
    return m

def knife():
    m=Mesh()
    loft(m,"rubber",[(-15.5,0,-6.4),(-13,0,-6.2),(-9,0,-5.6),(-6,0,-5.4),(-2,0,-4.8),(1,0,-3.8)],[1.5,2.2,1.8,2.2,1.9,2.0],18,True,1.25)
    loft(m,"steel",[(-17,0,-6.6),(-15.4,0,-6.4)],[2.1,2.3],18,True,1.25)
    box(m,"dark",0.8,2.6,-7.5,0.8,3.0,0.5)
    prism(m,"silver",[(2.4,-4.6),(2.4,-0.4),(17,0.6),(19,1.6),(25,1.0),(32,2.4),(28,-1.8),(23,-3.8),(15,-4.4)],0.9,0.4)
    prism(m,"steel",[(4,-2),(20,-1.4),(20,-0.9),(4,-1.3)],1.0,0.1)
    return m

def hand(m,c,side):
    """Glove wrapped around a grip at c; side=+1 right hand, -1 left."""
    cx,cy,cz=c
    loft(m,"glove",[(cx-3.5,cy+side*2.4,cz+2.5),(cx-2.5,cy+side*2.7,cz),(cx-2,cy+side*2.4,cz-3.5)],[2.0,2.5,2.0],18)
    for i in range(4):
        z=cz+2.4-i*1.9
        loft(m,"glove",[(cx-2,cy+side*2.6,z),(cx+1.6,cy+side*2.4,z),(cx+3.2,cy,z),(cx+2.2,cy-side*2.2,z),(cx+0.2,cy-side*2.6,z)],
             [1.05,1.0,0.98,0.92,0.82],14)
    loft(m,"glove",[(cx-3,cy+side*1.8,cz+2.5),(cx-1,cy-side*1.8,cz+3.6),(cx+2.5,cy-side*2.3,cz+3.4)],[1.3,1.15,0.9],14)

def arm(m,c,side,end):
    w=(c[0]-4,c[1]+side*2.6,c[2]-2.5)
    d=sub(end,w)
    at=lambda t:add(w,mul(d,t))
    loft(m,"glove",[at(0),at(0.1)],[2.7,3.2],20)
    loft(m,"rubber",[at(0.095),at(0.14)],[3.5,3.5],20)
    loft(m,"sleeve",[at(t) for t in (0.13,0.3,0.36,0.6,1.0)],[3.3,4.2,3.9,5.0,6.2],20)

def hands(w):
    m=Mesh()
    if w=="knife":
        c=(-8,0,-6); hand(m,c,1); arm(m,c,1,(-36,12,-24)); return m
    grip={"mp9":(-5,0,-9),"ak47":(-9,0,-8),"m4":(-9,0,-8),"awp":(-10,0,-8)}.get(w,(-4,0,-6))
    hand(m,grip,1); arm(m,grip,1,(-36,15,-30))
    if w in ("usp","glock","deagle"):
        c=(grip[0]+0.6,-0.8,grip[2]-2); hand(m,c,-1); arm(m,c,-1,(-34,-18,-30))
    else:
        # support hand cupped under the handguard
        x={"mp9":16.5,"ak47":29,"m4":30,"awp":24}[w]; z={"mp9":-8,"awp":-6}.get(w,-5)
        for i in range(4):
            xx=x-3+i*1.9
            loft(m,"glove",[(xx,-3.2,z+0.5),(xx,0,z-0.6),(xx,3.0,z+0.6),(xx,3.5,z+3.4)],[1.15,1.1,1.05,0.85],14)
        loft(m,"glove",[(x-6,-4.6,z-1.5),(x-2,-3.6,z),(x+2,-3.4,z+2.5)],[2.4,2.1,0.9],18)
        arm(m,(x-2,0,z+1),-1,(x-36,-20,-28))
    return m

WEAPONS={"knife":knife,"usp":lambda:pistol("usp"),"glock":lambda:pistol("glock"),
         "deagle":lambda:pistol("deagle"),"mp9":mp9,"ak47":ak47,"m4":m4,"awp":awp}

def all_meshes():
    for k,f in WEAPONS.items():
        yield "SM_W_"+k,f()
        yield "SM_H_"+k,hands(k)

def write_obj(path,mesh,xf=lambda p:p):
    """xf maps UE coords to file coords (the importer calibrates it)."""
    V=[];T=[];N=[];out={}
    mats=set()
    for mat,faces,smooth in mesh.solids:
        mats.add(mat)
        faces=[[xf(p) for p in f] for f in faces]
        vol=sum(dot(f[0],cross(f[i],f[i+1])) for f in faces for i in range(1,len(f)-1))
        if vol<0: faces=[f[::-1] for f in faces]
        fn=[]
        for f in faces:
            s=(0,0,0)
            for i in range(1,len(f)-1): s=add(s,cross(sub(f[i],f[0]),sub(f[i+1],f[0])))
            fn.append(norm(s))
        near={}
        for f,n in zip(faces,fn):
            for p in f: near.setdefault(tuple(round(c,3) for c in p),[]).append(n)
        for f,n in zip(faces,fn):
            ax=max(range(3),key=lambda k:abs(n[k])); u,v=[k for k in range(3) if k!=ax]
            ref=[]
            for p in f:
                vn=n
                if smooth:
                    s=(0,0,0)
                    for o in near[tuple(round(c,3) for c in p)]:
                        if dot(o,n)>0.6: s=add(s,o)
                    vn=norm(s)
                V.append(p);T.append((p[u]/20,p[v]/20));N.append(vn)
                ref.append("%d/%d/%d"%(len(V),len(V),len(V)))
            out.setdefault(mat,[]).append("f "+" ".join(ref))
    with open(path,"w") as fh:
        fh.write("mtllib cs_weapons.mtl\n")
        fh.writelines("v %.4f %.4f %.4f\n"%p for p in V)
        fh.writelines("vt %.4f %.4f\n"%t for t in T)
        fh.writelines("vn %.4f %.4f %.4f\n"%n for n in N)
        for mat,fs in out.items(): fh.write("usemtl %s\n"%mat+"\n".join(fs)+"\n")
    with open(os.path.join(os.path.dirname(path),"cs_weapons.mtl"),"w") as fh:
        for k in ("steel","silver","dark","poly","rubber","wood","wood_dark","tan","olive","olive_dark","glass","red","glove","sleeve"):
            fh.write("newmtl %s\nKd 0.5 0.5 0.5\n"%k)
