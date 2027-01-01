"""Build SMOG's static, editable J2 briefing room. +Y faces the briefing wall, +Z is up, metres."""
import bpy as b, sys, random
from pathlib import Path
from math import pi, sin, cos, radians as rad, sqrt
from mathutils import Vector as V
import numpy as np
HERE=Path(__file__).resolve().parent
SRC=HERE.parent/'main_menu'/'archive'
OUT=HERE.parents[1]/'outputs'/'SMOG-Room'
OUT.mkdir(parents=True,exist_ok=True)
b.ops.wm.read_factory_settings(use_empty=True)
b.context.preferences.filepaths.save_version=0
sc=b.context.scene
random.seed(91)
rng=np.random.default_rng(91)
def section(name):
    global coll
    coll=b.data.collections.new(name)
    sc.collection.children.link(coll)
def obj(name,data,p,rot=(0,0,0),parent=None):
    o=b.data.objects.new(name,data)
    coll.objects.link(o)
    o.parent=parent
    o.location=p
    o.rotation_euler=rot
    return o
def group(n,p,angle=0,parent=None,rot=None):
    return obj(n,None,p,rot or (0,0,rad(angle)),parent)
def rgb(c):
    return tuple(((int(c[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))
def mat(n,c,rough=.6,metal=0,tex=None,lit=0):
    m=b.data.materials.new(n)
    m.use_nodes=True
    m.diffuse_color=(*rgb(c),1)
    tree=m.node_tree
    pr=tree.nodes.get('Principled BSDF')
    pr.inputs['Base Color'].default_value=m.diffuse_color
    pr.inputs['Metallic'].default_value=metal
    pr.inputs['Roughness'].default_value=rough
    if lit:
        pr.inputs['Emission Color'].default_value=m.diffuse_color
        pr.inputs['Emission Strength'].default_value=lit
    if tex:
        t=tree.nodes.new('ShaderNodeTexImage')
        t.location=(-480,230)
        t.image=b.data.images.load(str(tex),check_existing=True)
        tree.links.new(t.outputs[0],pr.inputs['Base Color'])
    return m
def material_map(name,kind,base):
    # Procedural swatches, independent of the archived photographic prints.
    n=768
    v,u=np.indices((n,n))/n
    def noise(nx,ny):
        g=rng.standard_normal((ny,nx))
        xx=(u*nx).astype(int)%nx
        yy=(v*ny).astype(int)%ny
        a,bv=u*nx%1,v*ny%1
        a=a*a*(3-2*a);bv=bv*bv*(3-2*bv)
        return sum(g[(yy+j)%ny,(xx+i)%nx]*(a if i else 1-a)*(bv if j else 1-bv) for i in range(2) for j in range(2))
    if kind=='oak':
        t=u+.025*noise(5,3)+.004*noise(21,8)
        f=1+.05*noise(14,2)+.034*noise(101,5)+.018*noise(300,13)+.028*np.sin(t*599+np.sin(t*97)*6)
        f+=.022*noise(650,40)
    elif kind=='cork':
        f=1+.08*noise(44,44)+.09*noise(150,155)+.08*noise(324,324)
    else:
        f=1+.075*noise(42,42)+rng.normal(0,.061,(n,n))
    arr=np.ones((n,n,4),dtype='f')
    arr[:,:,:3]=np.clip((f[:,:,None]*np.array([int(base[i:i+2],16)/255 for i in (0,2,4)])),0,1)
    im=b.data.images.new(name,n,n)
    im.pixels.foreach_set(arr.ravel())
    im.filepath_raw=str(OUT/(name+'.png'))
    im.file_format='PNG'
    im.save()
    return mat(name,base,.43 if kind=='oak' else .89,tex=im.filepath_raw)
def mesh(n,points,faces,m,p=(0,0,0),rot=(0,0,0),parent=None,uv=None):
    d=b.data.meshes.new(n)
    d.from_pydata(points,[],faces)
    d.update()
    if uv is not None:
        layer=d.uv_layers.new()
        for f in d.polygons:
            for l in f.loop_indices:
                layer.data[l].uv=uv[d.loops[l].vertex_index]
    d.materials.append(m)
    return obj(n,d,p,rot,parent)
def box(n,p,d,m,r=0,parent=None,rot=(0,0,0),grain=0):
    x,y,z=[a/2 for a in d]
    pts=[(i*x,j*y,k*z) for k in (-1,1) for j in (-1,1) for i in (-1,1)]
    o=mesh(n,pts,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(1,3,7,5),(3,2,6,7),(2,0,4,6)],m,p,rot,parent)
    if m in patterned:
        layer=o.data.uv_layers.new()
        for f in o.data.polygons:
            for l in f.loop_indices:
                i,j,k=pts[o.data.loops[l].vertex_index]
                a,bb=(i,j) if abs(f.normal.z)>.5 else ((j,k) if abs(f.normal.x)>.5 else (i,k))
                if grain:a,bb=bb,a
                layer.data[l].uv=(a+.5,bb+.5)
    if r:
        bevel=o.modifiers.new('Rounded edge','BEVEL')
        bevel.width=min(r,x*.98,y*.98,z*.98)
        bevel.segments=1
    return o
def cyl(n,p,r,h,m,parent=None,rot=(0,0,0),steps=8,top=None):
    steps=min(steps,20 if n in ('Face','Bezel') else 8)
    if n in ('Carousel','Carousel well','Hub','Centre plate'): steps=16
    pts=[(k*cos(i*2*pi/steps),k*sin(i*2*pi/steps),z) for z,k in [(-h/2,r),(h/2,top if top is not None else r)] for i in range(steps)]
    o=mesh(n,pts,[(i,(i+1)%steps,(i+1)%steps+steps,i+steps) for i in range(steps)]+[list(reversed(range(steps))),list(range(steps,steps*2))],m,p,rot,parent)
    return o
def line(n,pts,m,r,parent=None):
    d=b.data.curves.new(n,'CURVE')
    d.dimensions='3D'
    d.bevel_depth=r
    d.bevel_resolution=0
    sp=d.splines.new('POLY')
    sp.points.add(len(pts)-1)
    for pt,co in zip(sp.points,pts):pt.co=(*co,1.)
    d.materials.append(m)
    return obj(n,d,(0,0,0),parent=parent)
def bar(p,q,r,m,parent=None,n='Rod'):
    d=V(q)-V(p)
    return cyl(n,(V(p)+V(q))/2,r,d.length,m,parent,d.to_track_quat('Z','Y').to_euler(),16)
X=(pi/2,0,0)
Y=(0,pi/2,0)
fonts={}
def letters(s,p,size,m,parent=None,face='consolab',rot=X):
    d=b.data.curves.new(s,'FONT')
    d.body=s
    d.align_x='CENTER';d.align_y='CENTER'
    if face not in fonts: fonts[face]=b.data.fonts.load('C:/Windows/Fonts/'+face+'.ttf')
    d.font=fonts[face]
    d.size=size
    d.resolution_u=4
    d.materials.append(m)
    return obj(s,d,p,rot,parent)
def print_mesh(n,p,w,h,m,parent=None,rot=(0,0,0),curl=0):
    a=16 if curl else 1
    pts=[];uv=[];faces=[]
    for j in range(a+1):
        for i in range(a+1):
            u,v=i/a,j/a
            pts.append(((u-.5)*w,-curl*((u-.5)**2*1.8+(1-v)**4*(.3+u)),(v-.5)*h))
            uv.append((u,v))
            t=j*(a+1)+i
            if j*i:faces.append((t-a-2,t-a-1,t,t-1))
    return mesh(n,pts,faces,m,p,rot,parent,uv)
oak=material_map('Black walnut','oak','634d3c')
deskwood=material_map('Polished mahogany','oak','785039')
cork=material_map('Cork','cork','936b48')
wool=material_map('Acoustic weave','cloth','666864')
patterned=[oak,deskwood,cork,wool]
iron=mat('Gunmetal','38494a',.31,.62)
steel=mat('Satin aluminium','93a6a4',.29,.73)
gold=mat('Brushed brass','c49552',.26,.65)
black=mat('Black ABS','1b1f21',.46)
vinyl=mat('Black leather','354646',.54)
trim=mat('Dark molding','352417',.45)
paper=mat('Photo stock','f7edda',.79)
khaki=mat('Buff folder','d2ae71')
red=mat('Signal red','a64232',.46)
blue=mat('Navy','203350')
ink=mat('Blue-black ink','19202a')
white=mat('Ivory','e1dfcd',.35)
glass=mat('Dark glass','152828',.13,.31)
lamp=mat('Fluorescent','d2efeb',.27,lit=3.)
led=mat('Red pilot light','ff3c12',.4,lit=3.)
slide=mat('Projection fabric','263442',.96,lit=.25)
photos={k:mat('Archive '+k,'ddddcc',.79,tex=SRC/(k+'.jpg')) for k in ('flight','troops','wreck','convoy','gulf')}
section('01 · Room and acoustic ceiling')
box('Carpet',(0,-3.4,-.055),(7.7,7.6,.1),wool)
box('Ceiling',(0,-3.4,3.14),(7.7,7.6,.08),wool)
for j in range(13):
    box('Ceiling seam',(0,.32-j*.6,3.093),(7.6,.018,.014),iron)
for i in range(-6,7):
    box('Ceiling track',(i*.6,-3.35,3.09),(.019,7.4,.015),iron)
for side in [-1,1]:
    for j in range(3):
        x,y=side*1.5,-.58-2.4*j
        box('Recessed fixture',(x,y,3.076),(.59,1.19,.026),iron)
        box('Diffuser',(x,y,3.058),(.52,1.13,.017),lamp)
        for i in range(11):box('Louver',(x,y-.5+i*.1,3.04),(.54,.008,.035),steel)
for x,y,t in [(0,.34,0),(3.8,-3.46,-90),(-3.8,-3.46,90),(0,-7.26,180)]:
    g=group('Panel assembly',(x,y,0),t)
    box('Stud wall',(0,0,1.55),(7.6,.1,3.10),trim,parent=g)
    for k in range(14):
        box('Veneer',((k-6.5)*.54,-.063,1.55),(.535,.025,3.1),oak,.002,g)
    for z in [.09,.88,3.04]:
        box('Wall trim',(0,-.083,z),(7.6,.04,.075),trim,.005,g)
        box('Brass reveal',(0,-.105,z+.028),(7.6,.005,.004),gold,parent=g)
section('02 · Pull down screen')
box('Roller housing',(-1.445,.055,2.875),(2.81,.19,.105),iron,.02)
box('Mask',(-1.445,.04,1.869),(2.716,.033,1.984),black,.009)
box('Matte screen',(-1.445,.017,1.869),(2.65,.013,1.915),slide)
bar((-2.83,-.002,.88),(-.06,-.002,.88),.024,iron)
line('Pull loop',[(-1.495,0,.88),(-1.48,0,.813),(-1.41,0,.813),(-1.395,0,.88)],black,.006)
section('03 · Intelligence board')
board=group('Kuwait theater',(1.625,.135,1.86))
box('Board backing',(0,.046,0),(2.54,.101,1.60),trim,.009,board)
box('Natural cork',(0,0,0),(2.487,.026,1.539),cork,parent=board)
for s in (-1,1):
    box('Board rail',(0,-.012,s*.788),(2.56,.065,.042),steel,.006,board)
    box('Board side',(s*1.25,-.012,0),(.047,.065,1.56),steel,.005,board)
    for t in (-1,1):cyl('Bolt',(s*1.25,-.05,t*.782),.008,.008,iron,board,X)
def pin(x,z,col=red,y=-.081,parent=board):
    cyl('Needle',(x,y+.022,z),.0026,.048,steel,parent,X,12)
    cyl('Flange',(x,y+.008,z),.016,.006,col,parent,X)
    cyl('Pushpin',(x,y,z),.010,.017,col,parent,X,24,.014)
    cyl('Cap',(x,y-.01,z),.014,.004,col,parent,X)
def photo(k,x,z,w,h,tilt,caption,depth):
    g=group('Print • '+k,(x,-depth,z),parent=board,rot=(0,rad(tilt),0))
    print_mesh('Paper border',(0,0,0),w+.035,h+.083,paper,g,curl=.0045)
    print_mesh(k,(0,-.002,.024),w,h,photos[k],g,curl=.0045)
    letters(caption,(0,-.013,-h/2-.006),.034,ink,g,'consolab')
    return g
survey=group('Folded Kuwait sheet',(-.34,-.025,.015),parent=board,rot=(0,rad(-3),0))
print_mesh('Cartography',(0,0,0),1.52,1.303,photos['gulf'],survey,curl=.005)
pin(-1.036,.587,gold,-.048)
pin(-.385,.639,gold,-.055)
report=group('Situation report',(.932,-.03,.19),parent=board,rot=(0,rad(4),0))
box('Folio',(0,0,0),(.555,.002,.76),paper,parent=report)
letters('INTEL',(.131,-.003,.29),.054,ink,report)
letters('REP. 041',(.131,-.003,.227),.032,ink,report)
for j in range(18):
    for i in range(2):
        box('Typescript',((i-.5)*.244,-.003,.164-.023*j),(.21*random.uniform(.63,1),.001,.005),ink,parent=report)
letters('CONFIDENTIAL',(0,-.004,-.31),.043,red,report)
pin(1.075,.5,gold,-.055)
photo('wreck',.531,.336,.755,.543,5.6,'KUWAIT    /    T-55    /    1991',.049)
photo('troops',-.835,-.249,.636,.47,-8,'M198    /    20 JAN 1991',.044)
photo('flight',.77,-.374,.727,.469,-4,'KUWAIT    /    VF-84',.063)
note=group('Memo',(.162,-.059,-.303),parent=board,rot=(0,rad(5),0))
print_mesh('Stationery',(0,0,0),.335,.374,khaki,note,curl=.009)
for i,t in enumerate(['BASRA','HWY 80','AL JAHRA']):
    letters(t,(0,-.016,.078-.089*i),.049,blue,note,'consolai')
box('Pencil line',(.003,-.017,-.133),(.24,.002,.005),blue,parent=note)
strip=group('Contact prints',(-.415,-.071,-.6),parent=board,rot=(0,rad(6),0))
box('Film',(0,0,0),(.944,.003,.19),black,parent=strip)
for i,k in enumerate(['convoy','wreck','flight','troops']):
    print_mesh(k,((i-1.5)*.229,-.002,0),.216,.14,photos[k],strip)
for s in [-1,1]:
    for j in range(32):box('Sprocket',((j-15.5)*.029,-.003,s*.081),(.015,.001,.009),khaki,parent=strip)
pin(-.764,-.564,black,-.093)
pin(-.025,-.636,black,-.093)
sites=[(-.835,.012),(-.196,.184),(.541,.616),(.167,-.163),(.835,-.123)]
for i,(x,z) in enumerate(sites):pin(x,z,gold if i==3 else red,-.087)
for a,j in [(0,1),(1,2),(1,3),(3,4)]:
    x,z=sites[a];xx,zz=sites[j]
    line('Map thread',[(x+(xx-x)*i/12,-.083,z+(zz-z)*i/12-.014*sin(i*pi/12)) for i in range(13)],red,.0032,board)
box('Title strip',(-.746,-.05,.692),(.747,.004,.087),ink,parent=board)
letters('GULF   /   1991 – 97',(-.746,-.054,.69),.049,paper,board)
for i in [-1,1]:
    box('Bracket',(i*.98,-.11,.837),(.019,.25,.028),iron,parent=board)
box('Chart lighting',(0,-.247,.856),(2.29,.129,.063),iron,.009,board)
box('Chart tube',(0,-.246,.82),(2.19,.078,.024),lamp,.006,board)
section('04 · Time zones and colours')
for i,(name,hour) in enumerate([('WASHINGTON',8),('ZULU',13),('RIYADH',16)]):
    g=group(name,(.74+.88*i,.17,2.916))
    cyl('Bezel',(0,0,0),.119,.058,black,g,X,64)
    cyl('Face',(0,-.031,0),.107,.009,white,g,X,64)
    for k in range(12):
        a=k*pi/6
        box('Index',(.09*sin(a),-.037,.09*cos(a)),(.005,.003,.016),ink,parent=g,rot=(0,a,0))
    for a,l in [(pi*(hour+.2)/6,.059),(pi*.4,.087)]:
        bar((0,-.042,0),(l*sin(a),-.042,l*cos(a)),.004,black,g)
    cyl('Axle',(0,-.046,0),.009,.006,red,g,X)
    box('Zone',(.30,0,0),(.331,.024,.076),iron,.004,g)
    letters(name,(.30,-.015,0),.053,white,g)
# Draped, freestanding national colour. Pattern is constructed from cloth geometry.
goldflag=mat('Flag braid','ce9c36',.42,.33)
cyl('Pole socket',(.032,-.204,.042),.177,.084,gold)
cyl('Standard',(.032,-.204,1.414),.017,2.77,gold)
cyl('Spear',(.032,-.204,2.843),.055,.178,gold,None,steps=6,top=.001)
def cloth(u,v):
    return (.043+u*(.25+.095*v)+.045*sin(10*u+v*1.6)-.08*v,
            -.235-.086*sin(16*u-v*2)*(.78+.22*v)-.122*v,
            2.735-.255*u-.062*sin(2.8*u)-1.84*v+.108*v*sin(u*6))
def patch(n,x,w,y,h,m):
    pts=[];faces=[]
    cols=round(21*w)+1
    for j in range(3):
        for i in range(cols):
            pts.append(cloth(x+w*i/(cols-1),y+h*j/2))
            a=len(pts)-1
            if i*j:faces.append((a-cols-1,a-1,a,a-cols))
    mesh(n,pts,faces,m)
for j in range(13):
    start=.54 if j<7 else 0
    patch('Stripe',start,1-start,j/13,1/13,red if j%2==0 else white)
patch('Canton',0,.54,0,7/13,blue)
for j in range(9):
    for k in range(6-j%2):
        u=.048+k*.089+(j%2)*.044
        v=.041+j*.056
        pts=[]
        for i in range(10):
            a=pi*i/5
            q=cloth(u+sin(a)*(.035 if i%2==0 else .015),v+cos(a)*(.012 if i%2==0 else .0053))
            pts.append((q[0],q[1]-.009,q[2]))
        mesh('Star',pts,[list(range(10))],white)
line('Gold fringe',[cloth(1,i/32) for i in range(33)],goldflag,.005)
line('Gold fringe',[cloth(i/48,1) for i in range(49)],goldflag,.005)
section('05 · Conference furniture')
def cut_panel(n,outline,y0,y1,m,parent):
    # The same profile on the near and far face, with hard edges between them.
    k=len(outline)
    pts=[(x,y,z) for y in [y0,y1] for x,z in outline]
    faces=[list(range(k)),list(reversed(range(k,2*k)))]
    for i in range(k):
        j=(i+1)%k
        faces.append((i,i+k,j+k,j))
    return mesh(n,pts,faces,m,parent=parent)
def chair_back(g):
    support=group('Seat frame',(0,.19,.473),parent=g,rot=(-.126,0,0))
    support.scale.z=.928
    cut_panel('Back shell',[(-.24,0),(.24,0),(.281,.14),(.268,.554),(.20,.63),
                           (-.20,.63),(-.268,.554),(-.281,.14)],0,.087,iron,support)
    cut_panel('Leather bolster',[(-.22,.048),(.22,.048),(.263,.132),(.25,.54),
                               (.191,.606),(-.191,.606),(-.25,.54),(-.263,.132)],-.07,.006,vinyl,support)
    box('Back pad',(0,-.079,.363),(.399,.06,.39),hide,.029,support)
    box('Lumbar',(0,-.075,.113),(.455,.085,.123),hide,.025,support)
    for s in [-1,1]:
        box('Seam',(s*.179,-.108,.37),(.008,.005,.313),vinyl,parent=support)
        box('End cap',(s*.254,.019,.298),(.038,.089,.29),vinyl,.01,support)
        box('Hinge',(s*.263,.015,.134),(.044,.068,.166),iron,.008,support)
        cyl('Pivot',(s*.287,.015,.164),.02,.009,steel,support,Y,8)
    box('Crown',(0,.009,.623),(.39,.078,.015),hide,.006,support)
    box('Spine',(0,.09,.198),(.205,.021,.396),vinyl,.009,support)
hide=mat('Slate upholstery','526463')
case=mat('Projector enamel','8b9687')
edge=mat('Painted steel edging','c3c1a7')
oxblood=mat('Telephone undercut','612e26')
vermilion=mat('Receiver enamel','be4933')
box('Conference table',(.08,-3.46,.706),(1.93,4.83,.105),deskwood,.044,grain=1)
box('Inlay',(.08,-3.46,.665),(1.941,4.828,.009),gold,.003)
for y in [-1.56,-5.12,-3.36]:
    box('Table support',(.08,y,.33),(1.44,.244,.655),oak,.037)
for i in range(5):
    for side in [-1,1]:
        g=group('Leather swivel chair',(.08+side*(1.287+random.uniform(0,.1)),-1.51-i*.956,0),-side*90+random.uniform(-9,9))
        cyl('Lift',(0,0,.242),.045,.36,steel,g)
        for j in range(5):
            pt=(.283*cos(j*2*pi/5),.283*sin(j*2*pi/5),.073)
            bar((0,0,.122),pt,.019,iron,g)
            cyl('Caster',(pt[0],pt[1],.039),.034,.052,black,g,X,12)
        box('Seat',(0,0,.446),(.56,.513,.128),vinyl,.061,g)
        chair_back(g)
        for s in [-1,1]:
            for k in [-.14,.149]:
                box('Post',(s*.273,k,.558),(.025,.039,.246),steel,.004,g,(0,s*.23,0))
            box('Armrest',(s*.303,0,.676),(.079,.411,.064),vinyl,.012,g)
box('Credenza',(1.87,-.028,.397),(2.963,.51,.785),oak,.017)
box('Counter',(1.87,-.028,.811),(3.01,.549,.058),deskwood,.012,grain=1)
for i in range(6):
    x=.65+.49*i
    box('Door',(x,-.302,.407),(.484,.026,.7),oak,.006)
    box('Handle',(x,-.331,.658),(.157,.043,.017),gold,.007)
# Twin CRTs on a rolling rack near the return wall
for i in range(2):
    g=group('Monitor', (2.82-i*.59,-.166,1.041),-12)
    box('Cabinet',(0,0,0),(.54,.43,.395),iron,.026,g)
    box('Glass',(-.037,-.21,0),(.403,.063,.326),glass,.031,g)
    box('Black mask',(-.037,-.24,0),(.386,.012,.299),black,.004,g)
    if i==0:
        print_mesh('Recon still',(-.037,-.249,0),.375,.283,photos['convoy'],g)
    else:
        for k,t in enumerate(['J2   /   INTELLIGENCE','---------------------',' 01  AREA SUMMARY',' 02  SIGNALS',' 03  FIELD REPORTS',' 04  IMAGERY','','    STANDBY']):
            if t:letters(t,(-.026,-.251,.102-.027*k),.024,mat('Phosphor '+str(k),'8bcfad',lit=.66),g)
    for k in range(7):box('Vent',(.205,-.217,-.117+.012*k),(.066,.007,.005),black,parent=g)
    for z in [.05,.129]:cyl('Dial',(.207,-.223,z),.033,.028,black,g,X)
    cyl('Power',(.207,-.219,-.018),.006,.009,led,g,X)
for i in range(8):
    x=.55+i*.077
    box('Binder',(x,-.08,1.021),(.071,.327,.361),[iron,blue,trim][i%3],.005)
    box('Label',(x,-.245,1.056),(.05,.005,.137),paper)
    letters('%02d'%(i+1),(x,-.249,1.091),.029,ink)
    for j in range(4):box('Index rule',(x,-.25,1.059-.014*j),(.036,.001,.003),ink)
    box('Band',(x,-.249,.99),(.051,.003,.015),[red,blue,gold][i%3])
    cyl('Ring',(x,-.246,.919),.013,.007,black,None,X)
section('06 · Briefing materials')
def folder(p,t,m):
    g=group('Briefing paper',p,t)
    box('Cover',(0,0,.006),(.321,.396,.012),m,.004,g)
    box('Pages',(0,0,.014),(.291,.374,.005),paper,.002,g)
    letters('SITUATION REPORT',(0,.133,.018),.024,ink,g,rot=(0,0,0))
    for i in range(14):
        box('Text',(0,.091-i*.014,.017),(.224*random.uniform(.6,1.),.0016,.001),ink,parent=g)
    letters('SECRET',(.079,-.149,.018),.023,red,g,rot=(0,0,0))
    bar((-.125,-.113,.022),(-.096,.079,.022),.005,black,g)
for i in range(4):
    for j in [-1,1]:
        if i in (0,1) and j==1:continue
        folder((.08+j*.663,-1.43-i*.924,.76),j*90+random.uniform(-15,15),khaki if i%2 else blue)
box('Folded chart',(.157,-2.021,.761),(.881,.747,.003),paper,parent=None,rot=(0,0,.134))
print_mesh('Table map',(.157,-2.021,.764),.864,.732,photos['gulf'],rot=(-pi/2,0,.134))
for i in range(3):box('Intel folder',(.048,-1.28,.772+i*.022),(.41,.284,.022),[khaki,blue,red][i],.004,rot=(0,0,i*.028))
# Coffee tray and thermal carafe
def mug(x,y,z):
    g=group('Coffee',(x,y,z),random.uniform(-40,40))
    cyl('Ceramic',(0,0,.064),.044,.128,white,g,steps=8,top=.051)
    cyl('Beverage',(0,0,.1285),.046,.001,trim,g,steps=8)
    line('Ear',[(.044,0,.112),(.081,0,.112),(.097,0,.091),(.091,0,.05),(.068,0,.033),(.041,0,.033)],white,.009,g)
mug(-.796,-1.94,.76)
mug(.45,-2.195,.764)
mug(1.87,-.17,.841)
def pot(x,y,z):
    g=group('Vacuum flask',(x,y,z))
    for i,(a,c,h) in enumerate([(.081,.082,.029),(.082,.067,.202),(.067,.045,.039),(.045,.053,.046),(.053,.035,.024)]):
        cyl('Thermos',(0,0,h*.5),a,h,steel if i in (1,2) else black,g,top=c).location.z += [0,.029,.231,.27,.316][i]
    cyl('Collar',(0,0,.234),.07,.016,iron,g)
    cyl('Base rim',(0,0,.035),.083,.012,iron,g)
    box('Spout',(-.053,0,.295),(.067,.044,.036),black,.008,g,(0,.26,0))
    line('Grip',[(.05,0,.289),(.131,0,.271),(.13,0,.145),(.067,0,.108)],black,.015,g)
pot(1.62,-.08,.841)
pot(.616,-1.322,.76)
# A carousel slide projector with ventilation grille and illuminated controls
g=group('Slide projector',(-.337,-2.383,.771),18)
box('Rubber base',(0,0,.013),(.382,.37,.026),black,.009,g)
box('Cast chassis',(0,0,.083),(.413,.395,.134),case,.016,g)
box('Lid seam',(0,0,.14),(.416,.398,.013),iron,.004,g)
box('Top',(0,0,.157),(.423,.407,.024),edge,.009,g)
cyl('Carousel well',(0,0,.178),.191,.023,iron,g)
cyl('Carousel',(0,0,.212),.185,.051,black,g)
cyl('Hub',(0,0,.233),.092,.022,iron,g)
cyl('Centre plate',(0,0,.246),.075,.009,edge,g)
cyl('Retainer',(0,0,.255),.041,.021,black,g)
for i in range(32):
    a=i*pi/16
    box('Slide gate',(.142*cos(a),.142*sin(a),.231),(.092,.009,.026),case if i%8==0 else iron,0,g,(0,0,a))
box('Inset grille',(-.086,-.198,.08),(.192,.009,.091),black,parent=g)
for k in range(10):
    box('Heat sink',(-.171+k*.019,-.204,.08),(.008,.009,.088),iron,parent=g)
box('Key panel',(.099,-.198,.08),(.155,.012,.09),iron,.005,g)
for i in range(3):
    box('Keys',(.056+.043*i,-.211,.071),(.033,.02,.024),[white,khaki,red][i],.003,g)
box('Pilot',(.146,-.207,.106),(.024,.006,.009),led,parent=g)
box('Index scale',(.068,-.207,.106),(.064,.006,.008),steel,parent=g)
for s in [-1,1]:
    box('Catch',(s*.206,-.102,.128),(.017,.037,.058),iron,.004,g)
    box('Catch tab',(s*.215,-.102,.137),(.009,.028,.019),steel,parent=g)
for i,r in enumerate([.067,.059,.057,.055,.054,.053,.051,.047]):
    cyl('Lens',(.101,.218+i*.014,.088),r,.027,iron if i%2 else black,g,X)
line('Cable',[(.201,-.14,.04),(.277,-.177,.006),(.44,-.252,-.007),(.501,-.302,-.008),(.584,-.485,-.007),(.613,-.70,-.007),(.644,-1.28,-.007)],black,.004,g)
# Secure telephone
g=group('Red telephone',(.739,-2.106,.765),-34)
box('Phone foot',(0,0,.014),(.237,.27,.028),oxblood,.007,g)
box('Telephone base',(0,0,.053),(.246,.286,.064),red,.012,g)
wedge=group('Desk set',(0,-.001,.08),-90,g)
cut_panel('Sloping shell',[(-.123,-.017),(.131,-.017),(.131,.014),(-.096,.093),(-.123,.093)],-.111,.111,red,wedge)
keys=group('Dial plate',(0,-.045,.132),parent=g,rot=(.335,0,0))
box('Key well',(0,0,0),(.144,.153,.013),oxblood,.005,keys)
for j in range(4):
    for i in range(3):
        box('Button',((i-1)*.042,-.052+.034*j,.009),(.034,.026,.018),white,.003,keys)
for s in [-1,1]:
    box('Cradle',(s*.074,.099,.171),(.034,.086,.064),red,.008,g)
    box('Earpiece',(s*.119,.088,.18),(.083,.092,.069),red,.015,g)
    box('Receiver ring',(s*.119,.088,.153),(.076,.085,.018),oxblood,.008,g)
cut_panel('Handset',[(-.16,.195),(-.099,.195),(-.071,.218),(.071,.218),(.099,.195),(.16,.195),
                      (.16,.218),(.127,.252),(.084,.263),(-.084,.263),(-.127,.252),(-.16,.218)],.052,.124,vermilion,g)
box('Line label',(0,-.143,.055),(.091,.003,.02),paper,parent=g)
box('Number',(0,-.145,.055),(.05,.002,.006),ink,parent=g)
line('Coil',[(-.128,.079,.162),(-.172,.036,.132),(-.172,-.014,.044)]+
     [(-.16+.012*cos(i*pi/2),-.03-i*.0028,.018+.012*sin(i*pi/2)) for i in range(48)]+[(-.108,-.128,.026)],oxblood,.005,g)
for j in range(2):
    g=group('Microphone',(-.115+.457*j,-1.654,.76),10 if j==0 else 169)
    box('Push to talk',(0,0,.019),(.138,.09,.038),black,.009,g)
    line('Gooseneck',[(0,0,.03),(0,0,.156),(.017,0,.211),(.068,0,.25),(.144,0,.276)],iron,.007,g)
    bar((.141,0,.276),(.217,0,.296),.019,black,g)
section('07 · Side walls')
for sign in [-1,1]:
    g=group('Observation gallery',(sign*3.698,-2.54,1.894),-90*sign)
    box('Jamb',(0,0,0),(3.94,.051,1.56),black,.011,g)
    box('Glazing',(0,-.039,0),(3.875,.034,1.473),glass,parent=g)
    for j in range(27):
        box('Venetian blind',(0,-.093,-.701+j*.054),(3.84,.062,.009),steel,.002,g,(.65,0,0))
    for x in [-1.62,-.53,.53,1.62]:
        line('Cord',[(x,-.127,-.726),(x,-.127,.721)],white,.003,g)
    box('End cabinet',(sign*3.384,-.395,.99),(.507,.76,1.98),iron,.015)
    for i in range(5):
        z=.24+i*.38
        box('Drawer',(sign*3.384,-.79,z),(.476,.035,.357),iron,.009)
        box('Pull',(sign*3.384,-.82,z),(.168,.046,.028),steel,.005)
        box('Card',(sign*3.384,-.814,z+.106),(.143,.012,.05),white,.002)
section('08 · Access')
door=group('Briefing suite entrance',(-2.09,-7.132,0),180)
box('Casing',(0,0,1.135),(1.185,.109,2.27),trim,.007,door)
box('Door',(0,-.071,1.10),(1.08,.036,2.20),oak,.006,door)
box('Kick plate',(0,-.096,.165),(1.04,.015,.287),steel,.003,door)
box('Door plate',(0,-.1,1.57),(.61,.014,.161),iron,.006,door)
letters('BRIEFING ROOM',(0,-.112,1.57),.06,white,door)
box('Lock',(.446,-.114,1.04),(.074,.031,.268),steel,.01,door)
bar((.446,-.12,1.014),(.446,-.18,1.014),.024,steel,door)
bar((.446,-.18,1.014),(.314,-.18,1.014),.014,steel,door)
section('09 · Cameras and illumination')
def camera(n,p,t,lens):
    c=b.data.cameras.new(n)
    c.lens=lens
    o=obj(n,c,p)
    o.rotation_euler=(V(t)-V(p)).to_track_quat('-Z','Y').to_euler()
    return o
home=camera('01 Menu',(0,-4.55,1.46),(0,0,1.46),27.5)
wall=camera('02 Board',(.808,-2.63,1.924),(1.55,.13,1.855),30)
wide=camera('03 Overview',(2.826,-6.485,2.184),(-.313,-1.149,1.272),24)
def light(n,p,t,watts,size,c):
    d=b.data.lights.new(n,'AREA')
    d.energy=watts;d.shape='DISK';d.size=size;d.color=c
    o=obj(n,d,p)
    o.rotation_euler=(V(t)-V(p)).to_track_quat('-Z','Y').to_euler()
light('Board wash',(1.55,-.667,2.68),(1.65,.1,1.725),35,1.51,(1.,.757,.496))
light('Ambient',(-.6,-3,2.95),(0,-2,0),74,3.17,(.69,.825,1.))
light('Slide bounce',(-1.423,-.59,1.853),(-1.423,-2,1.853),67,1.93,(.426,.71,1.))
light('Warm return',(2.99,-1.344,2.53),(.1,-2,.726),81,1.21,(1.,.587,.325))
light('Gallery',(-3.319,-2.706,2.543),(.1,-2,.726),75,1.23,(.465,.762,1.))
sc.camera=home
sc.world=b.data.worlds.new('After hours')
sc.world.color=(.034,.045,.062)
sc.render.engine='CYCLES'
sc.cycles.samples=12
sc.cycles.use_denoising=True
sc.render.resolution_x=1920;sc.render.resolution_y=1080;sc.render.resolution_percentage=100
sc.view_settings.exposure=.12
sc.render.image_settings.file_format='PNG'
b.context.view_layer.update()
print('Scene contains',len(sc.objects),'objects',flush=True)
# Convert typography to editable geometry before packaging. No OS font files are redistributed.
b.ops.object.select_all(action='DESELECT')
for o in sc.objects:
    if o.type=='FONT':
        o.select_set(True)
        b.context.view_layer.objects.active=o
b.ops.object.convert(target='MESH')
b.ops.object.select_all(action='DESELECT')
for im in b.data.images:
    if im.filepath and im.users: im.pack()
for area in b.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.overlay.show_overlays=False
        area.spaces.active.shading.color_type='TEXTURE'
# Per-face tints travel with the mesh through the bevel modifier. Keep
# paper, projected light, photos and small lettering free of extra tint.
for o in sc.objects:
    if o.type!='MESH' or not o.data.materials:continue
    m=o.data.materials[0]
    if m not in [iron,steel,case,edge,hide,vinyl,black,red,vermilion,oxblood,
                 blue,khaki,white,gold,trim,oak,deskwood]: continue
    attr=o.data.color_attributes.new(name='Paint',type='BYTE_COLOR',domain='CORNER')
    for face in o.data.polygons:
        x,y,z=face.normal
        v=.84+.16*z-.09*x-.04*y
        tint=(min(1,v),min(1,v+.022),min(1,v+.051),1.)
        for i in face.loop_indices:attr.data[i].color=tint
b.ops.wm.save_as_mainfile(filepath=str(OUT/'SMOG-Briefing.blend'),compress=True)
b.ops.export_scene.gltf(filepath=str(HERE/'briefing.glb'),export_format='GLB',export_apply=True,export_cameras=False,export_lights=False,export_yup=True,export_image_format='AUTO',export_vertex_color='ACTIVE')
for o in b.data.collections['03 · Intelligence board'].objects:
    o.select_set(True)
b.ops.export_scene.gltf(filepath=str(OUT/'SMOG-Board.glb'),use_selection=True,export_format='GLB',export_apply=True,export_cameras=False,export_lights=False,export_yup=True,export_image_format='AUTO',export_vertex_color='ACTIVE')
