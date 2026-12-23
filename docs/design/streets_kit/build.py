import bpy, math, os
OUT=os.path.expanduser("~/workspace/tehran-streets-models")
MATS={}
def mat(name,color,rough=0.9,metal=0.0):
    if name in MATS: return MATS[name]
    m=bpy.data.materials.new(name); m.use_nodes=True
    bs=m.node_tree.nodes["Principled BSDF"]
    bs.inputs["Base Color"].default_value=(*color,1)
    bs.inputs["Roughness"].default_value=rough
    bs.inputs["Metallic"].default_value=metal
    MATS[name]=m; return m
# palette
ASPH=mat("asphalt",(0.09,0.09,0.10),0.95)
ASPH_W=mat("asphalt_wet",(0.04,0.045,0.06),0.25)
LINE=mat("lane_line_white",(0.9,0.9,0.88),0.6)
YEL=mat("lane_line_yellow",(0.85,0.65,0.1),0.6)
CONC=mat("concrete",(0.55,0.55,0.53),0.95)
CONC_D=mat("concrete_dark",(0.38,0.38,0.37),0.95)
STEEL=mat("steel_galvanized",(0.6,0.62,0.65),0.4,0.8)
GREEN_SIGN=mat("sign_green_persian",(0.02,0.35,0.18),0.5)
BLUE_SIGN=mat("sign_blue_persian",(0.05,0.2,0.55),0.5)
BRICK=mat("brick_old",(0.55,0.32,0.22),0.95)
BRICK2=mat("brick_light",(0.7,0.5,0.35),0.95)
PLASTER=mat("plaster_cream",(0.82,0.76,0.65),0.95)
GLASS=mat("glass_shop",(0.15,0.3,0.4),0.2,0.3)
LEAF=mat("tree_leaf",(0.15,0.4,0.15),0.9)
TRUNK=mat("tree_trunk",(0.3,0.2,0.12),0.95)
RED=mat("paint_red",(0.7,0.1,0.08),0.6)
AWN=mat("awning_stripe",(0.75,0.25,0.15),0.8)
AWN2=mat("awning_teal",(0.1,0.45,0.45),0.8)
WATER=mat("water_fountain",(0.2,0.5,0.7),0.15)
GRASS=mat("grass_median",(0.25,0.5,0.2),0.95)
BLACK=mat("rubber_black",(0.05,0.05,0.05),0.9)
LAMP=mat("lamp_glow",(1.0,0.85,0.5),0.3)

def box(name,loc,scale,material,rot=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(location=loc,rotation=rot)
    o=bpy.context.object; o.name=name; o.dimensions=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if material: o.data.materials.append(material)
    return o
def cyl(name,loc,radius,depth,material,rot=(0,0,0),verts=10):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts,radius=radius,depth=depth,location=loc,rotation=rot)
    o=bpy.context.object; o.name=name
    if material: o.data.materials.append(material)
    return o
def cone(name,loc,r1,r2,depth,material,verts=8):
    bpy.ops.mesh.primitive_cone_add(vertices=verts,radius1=r1,radius2=r2,depth=depth,location=loc)
    o=bpy.context.object; o.name=name
    if material: o.data.materials.append(material)
    return o
CLEAR_ON=[True]
def clear():
    if not CLEAR_ON[0]: return
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete()
# segment along -Y (exports +Z forward in glTF/Godot), origin at start, length L
def road(width,L,material=ASPH,z=0.0,x=0.0):
    return box("road",(x,-L/2,z-0.05),(width,L,0.1),material)
def dashes(x,L,matl=LINE,dash=2.0,gap=2.0,w=0.15,z=0.01):
    y=-dash/2
    while y>-L:
        box("dash",(x,y,z),(w,dash,0.02),matl); y-=dash+gap
def solid_line(x,L,matl=LINE,w=0.15,z=0.01):
    box("line",(x,-L/2,z),(w,L,0.02),matl)
def guardrail(x,L,z=0.0):
    box("guardrail_beam",(x,-L/2,z+0.55),(0.08,L,0.3),STEEL)
    y=-2
    while y>-L:
        box("guardrail_post",(x,y,z+0.3),(0.12,0.12,0.6),STEEL); y-=4
def light_pole(x,y,double=False):
    cyl("light_pole",(x,y,3.0),0.09,6.0,STEEL)
    box("light_arm",(x+ (0.9 if x<=0 else -0.9),y,5.9),(1.8,0.1,0.1),STEEL)
    box("light_head",(x+(1.7 if x<=0 else -1.7),y,5.85),(0.5,0.25,0.12),LAMP)
    if double:
        box("light_arm2",(x-(0.9 if x<=0 else -0.9),y,5.9),(1.8,0.1,0.1),STEEL)
        box("light_head2",(x-(1.7 if x<=0 else -1.7),y,5.85),(0.5,0.25,0.12),LAMP)
def tree(x,y,s=1.0):
    cyl("tree_trunk",(x,y,1.0*s),0.12*s,2.0*s,TRUNK,verts=6)
    cone("tree_canopy",(x,y,3.2*s),1.4*s,0.3*s,2.8*s,LEAF,verts=8)
def sign_gantry(L,width,y=None):
    if y is None: y=-L/2
    for sx in (-width/2,width/2):
        cyl("gantry_post",(sx,y,3.0),0.15,6.0,STEEL)
    box("gantry_beam",(0,y,5.8),(width+0.5,0.25,0.35),STEEL)
    box("sign_board_green",(-width/4,y-0.15,4.6),(width/2-1,0.1,1.8),GREEN_SIGN)
    box("sign_board_green2",(width/4,y-0.15,4.6),(width/2-1,0.1,1.8),GREEN_SIGN)
def shop_block(x,y,w=8,d=6,h=7,material=PLASTER,awning=AWN,face=1):
    box("building",(x,y,h/2),(d,w,h),material)
    # shopfront glass facing street (face=+1 means front at x+d/2... caller positions)
    box("shop_glass",(x+face*(d/2+0.03),y,1.1),(0.06,w*0.8,2.2),GLASS)
    box("sign_board_shop",(x+face*(d/2+0.06),y,2.7),(0.08,w*0.85,0.7),BLUE_SIGN)
    box("awning",(x+face*(d/2+0.7),y,2.35),(1.4,w*0.85,0.08),awning,rot=(0,face*0.35,0))
    for i in range(3):
        box("window",(x+face*(d/2+0.03),y-w/3+i*w/3,h-1.5),(0.06,1.2,1.4),GLASS)

def export(name):
    path=os.path.join(OUT,"glb",name+".glb")
    bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',export_apply=True)
    print("EXPORTED",name,os.path.getsize(path))
def render(name,cam_loc,target=(0,-10,0)):
    sc=bpy.context.scene
    sc.render.engine='CYCLES'; sc.cycles.samples=16; sc.cycles.device='CPU'; sc.cycles.use_denoising=True
    sc.render.resolution_x=960; sc.render.resolution_y=540
    sc.render.filepath=os.path.join(OUT,"preview",name+".png")
    # sun
    bpy.ops.object.light_add(type='SUN',location=(20,-20,40))
    sun=bpy.context.object; sun.data.energy=4; sun.rotation_euler=(math.radians(50),0,math.radians(35))
    bpy.ops.object.camera_add(location=cam_loc)
    cam=bpy.context.object; sc.camera=cam
    import mathutils
    d=mathutils.Vector(target)-mathutils.Vector(cam_loc)
    cam.rotation_euler=d.to_track_quat('-Z','Y').to_euler()
    cam.data.lens=28
    w=bpy.data.worlds['World']; w.use_nodes=True
    w.node_tree.nodes['Background'].inputs[0].default_value=(0.65,0.78,0.9,1)
    w.node_tree.nodes['Background'].inputs[1].default_value=0.7
    bpy.ops.render.render(write_still=True)
    # remove cam+sun before export
    bpy.ops.object.select_all(action='DESELECT')
    cam.select_set(True); sun.select_set(True); bpy.ops.object.delete()

# 1 expressway segment L=40 width 22 (3+3 lanes ~3.2m game, shoulders, median)
def m_expressway(wet=False):
    clear(); L=40; W=22
    road(W,L,ASPH_W if wet else ASPH)
    box("median",(0,-L/2,0.35),(1.2,L,0.7),CONC)
    guardrail(-0.75,L); guardrail(0.75,L)
    for x in (-6.4,-3.2,3.2,6.4): dashes(x,L)
    for x in (-9.6,9.6): solid_line(x,L,YEL)
    guardrail(-10.8,L); guardrail(10.8,L)
    box("shoulder_l",(-11.4,-L/2,-0.02),(1.2,L,0.06),CONC_D)
    box("shoulder_r",(11.4,-L/2,-0.02),(1.2,L,0.06),CONC_D)
    light_pole(0,-10,True); light_pole(0,-30,True)
    sign_gantry(L,W)
    return L
m_expressway(); render("01_expressway",(26,14,16),(0,-20,0)); export("01_expressway_segment")
m_expressway(wet=True); export("01b_expressway_segment_wet")

# 2 ramp curve: quarter arc made of segments
def m_ramp():
    clear(); R=26; steps=10; W=7
    for i in range(steps):
        a0=math.radians(90*i/steps); a1=math.radians(90*(i+1)/steps); am=(a0+a1)/2
        cx=R*math.sin(am); cy=-(R-R*math.cos(am)); seg=R*(a1-a0)+0.3
        box("ramp_road",(cx,cy,-0.05),(W,seg,0.1),ASPH,rot=(0,0,-am))
        for s in (-1,1):
            gx=cx+s*(W/2)*math.cos(am); gy=cy+s*(W/2)*math.sin(am)
            box("ramp_guardrail",(gx,gy,0.55),(0.08,seg,0.3),STEEL,rot=(0,0,-am))
        box("ramp_dash",(cx,cy,0.01),(0.15,seg*0.5,0.02),LINE,rot=(0,0,-am))
    # chevron sign
    cyl("chevron_post",(3,-2,1.2),0.06,2.4,STEEL)
    box("chevron_sign",(3,-2,2.6),(1.6,0.08,0.8),YEL)
m_ramp(); render("02_ramp",(34,16,22),(12,-12,0)); export("02_expressway_ramp_curve")

# 3 interchange: overpass crossing + 2 ramps
def m_interchange():
    clear(); L=48; W=20
    road(W,L)  # main under
    for x in (-3.2,3.2): dashes(x,L)
    box("median",(0,-L/2,0.35),(1.2,L,0.7),CONC)
    # bridge deck across X at y=-24, height 6
    box("bridge_deck",(0,-24,6.0),(64,10,0.8),CONC)
    box("bridge_road",(0,-24,6.45),(64,9,0.1),ASPH)
    for i in range(-3,4):
        box("bridge_dash",(i*8,-24,6.52),(3,0.15,0.02),LINE)
    for sy in (-28.8,-19.2):
        box("bridge_parapet",(0,sy,7.0),(64,0.3,1.0),CONC_D)
    for px in (-14,14):
        for py in (-27,-21):
            cyl("bridge_pier",(px,py,2.8),0.9,5.6,CONC,verts=10)
    # ramps: sloped boxes from main to bridge ends
    for s in (-1,1):
        box("ramp_slope",(s*20,-12,2.8),(6,26,0.4),ASPH,rot=(math.radians(-13),0,0))
        box("ramp_slope2",(s*20,-36,2.8),(6,26,0.4),ASPH,rot=(math.radians(13),0,0))
    sign_gantry(L,W,y=-8)
m_interchange(); render("03_interchange",(40,20,26),(0,-24,2)); export("03_interchange_overpass")

# 4 main avenue Azadi-style L=40 W=20, BRT center, trees, shops
def m_avenue():
    clear(); L=40
    road(20,L)
    box("brt_lane",(0,-L/2,0.02),(5,L,0.04),mat("brt_red_asphalt",(0.45,0.15,0.12),0.9))
    box("brt_median_l",(-2.8,-L/2,0.15),(0.5,L,0.3),CONC)
    box("brt_median_r",(2.8,-L/2,0.15),(0.5,L,0.3),CONC)
    for x in (-6.5,6.5): dashes(x,L)
    for s in (-1,1):
        box("sidewalk",(s*11.5,-L/2,0.08),(3,L,0.16),CONC)
        for i in range(5): tree(s*11.5,-4-i*8)
        for i in range(4):
            shop_block(s*17,-5-i*10,w=9.5,d=6,h=8+(i%2)*3,material=[PLASTER,BRICK2][i%2],face=-s)
        light_pole(s*10.3,-10); light_pole(s*10.3,-30)
    # BRT station
    box("brt_station_platform",(0,-20,0.25),(4.5,12,0.5),CONC)
    box("brt_station_roof",(0,-20,3.2),(5,12.5,0.15),STEEL)
    for py in (-25,-20,-15):
        cyl("brt_station_post",(-2,py,1.7),0.08,3.0,STEEL); cyl("brt_station_post",(2,py,1.7),0.08,3.0,STEEL)
    box("brt_station_sign",(0,-14,2.6),(3,0.1,0.7),BLUE_SIGN)
m_avenue(); render("04_avenue",(30,16,18),(0,-20,0)); export("04_main_avenue_azadi")

# 5 boulevard Marzdaran tree median
def m_boulevard():
    clear(); L=40
    road(16,L)
    box("tree_median",(0,-L/2,0.12),(3.4,L,0.24),GRASS)
    for i in range(6): tree(0,-3-i*6.5,1.15)
    for x in (-5,5): dashes(x,L)
    for s in (-1,1):
        box("sidewalk",(s*9.5,-L/2,0.08),(3,L,0.16),CONC)
        for i in range(4): tree(s*9.5,-6-i*9,0.9)
        for i in range(3):
            shop_block(s*15,-7-i*13,w=12,d=6,h=11,material=PLASTER,awning=AWN2,face=-s)
        light_pole(s*8.3,-12); light_pole(s*8.3,-32)
m_boulevard(); render("05_boulevard",(28,16,18),(0,-20,0)); export("05_boulevard_marzdaran")

# 6 market street narrow
def m_market():
    clear(); L=32
    road(9,L)
    dashes(0,L)
    for s in (-1,1):
        box("sidewalk",(s*5.5,-L/2,0.08),(2,L,0.16),CONC_D)
        for i in range(4):
            shop_block(s*9.5,-4-i*8,w=7.5,d=6,h=6+(i%3)*2,material=[BRICK2,PLASTER,BRICK][i%3],awning=[AWN,AWN2][i%2],face=-s)
        for i in range(3):
            box("crate",(s*5.2,-6-i*10,0.35),(0.7,0.7,0.7),mat("crate_wood",(0.6,0.45,0.25),0.95))
        light_pole(s*4.8,-16)
m_market(); render("06_market",(22,12,15),(0,-16,0)); export("06_market_street")

# 7 south alley/street
def m_south():
    clear(); L=28
    road(6,L,CONC_D)
    for s in (-1,1):
        for i in range(4):
            h=5+(i%2)*2.5
            box("old_house",(s*6,-3.5-i*7,h/2),(6,6.8,h),[BRICK,BRICK2][i%2])
            box("old_door",(s*2.95,-3.5-i*7,1.0),(0.1,1.0,2.0),mat("door_metal_blue",(0.15,0.3,0.5),0.5,0.4))
            box("old_window",(s*2.95,-5.5-i*7,h-1.2),(0.1,1.1,1.2),GLASS)
            box("roof_edge",(s*6,-3.5-i*7,h+0.15),(6.3,7.1,0.3),CONC_D)
    # motorcycles simplified
    for (mx,my) in [(-2.2,-8),(2.2,-18),(-2.2,-24)]:
        box("motorcycle_body",(mx,my,0.55),(0.35,1.7,0.5),RED)
        cyl("motorcycle_wheel",(mx,my-0.75,0.32),0.32,0.12,BLACK,rot=(0,math.radians(90),0),verts=10)
        cyl("motorcycle_wheel",(mx,my+0.75,0.32),0.32,0.12,BLACK,rot=(0,math.radians(90),0),verts=10)
        box("motorcycle_box",(mx,my+0.7,1.0),(0.55,0.55,0.55),BLUE_SIGN)
    cyl("utility_pole",(2.7,-14,3.5),0.09,7,TRUNK)
    box("utility_crossarm",(2.7,-14,6.6),(1.6,0.08,0.08),TRUNK)
m_south(); render("07_south",(18,10,13),(0,-14,0)); export("07_south_tehran_street")

# 8 roundabout
def m_roundabout():
    clear(); R=16
    cyl("roundabout_asphalt",(0,0,-0.05),R,0.1,ASPH,verts=36)
    cyl("roundabout_island",(0,0,0.15),7,0.3,GRASS,verts=28)
    cyl("fountain_base",(0,0,0.6),3.2,0.9,CONC,verts=20)
    cyl("fountain_water",(0,0,1.05),2.8,0.15,WATER,verts=20)
    cyl("fountain_pillar",(0,0,1.8),0.35,1.8,CONC,verts=10)
    cone("fountain_spray",(0,0,3.2),1.2,0.15,1.6,WATER,verts=12)
    for i in range(8): tree(5.8*math.cos(i*math.pi/4),5.8*math.sin(i*math.pi/4),0.85)
    # 4 entry roads
    for a in (0,90,180,270):
        r=math.radians(a)
        cx,cy=(R+7)*math.sin(r),-(R+7)*math.cos(r)
        box("entry_road",(cx,cy,-0.05),(10,16,0.1),ASPH,rot=(0,0,-r))
        box("entry_median",(cx,cy,0.15),(1,16,0.3),CONC,rot=(0,0,-r))
    for i in range(12):
        a=i*math.pi/6
        box("roundabout_dash",(11.5*math.cos(a),11.5*math.sin(a),0.01),(0.15,2,0.02),LINE,rot=(0,0,-a))
m_roundabout(); render("08_roundabout",(34,30,28),(0,0,0)); export("08_roundabout_fountain")

# 9 props pack (each prop also separate? one GLB row + individual exports)
def prop_light():
    clear(); light_pole(0,0)
def prop_traffic():
    clear(); cyl("traffic_pole",(0,0,2.5),0.08,5,STEEL)
    box("traffic_arm",(1.6,0,4.9),(3.2,0.1,0.1),STEEL)
    box("traffic_box",(3.0,0,4.2),(0.35,0.3,1.0),BLACK)
    for i,c in enumerate([(0.8,0.1,0.1),(0.9,0.7,0.1),(0.1,0.7,0.2)]):
        cyl("traffic_light",(3.0,-0.17,4.55-i*0.33),0.11,0.05,mat(f"traffic_{i}",c,0.3),rot=(math.radians(90),0,0),verts=10)
def prop_busstop():
    clear(); box("busstop_platform",(0,0,0.1),(2,6,0.2),CONC)
    box("busstop_roof",(0,0,2.6),(2.2,6.2,0.12),STEEL)
    box("busstop_glass",(-0.9,0,1.3),(0.06,5.6,2.2),GLASS)
    box("busstop_bench",( -0.4,0,0.55),(0.5,4,0.1),mat("bench_wood",(0.55,0.4,0.25),0.9))
    box("busstop_sign",(0,3.2,2.2),(0.9,0.08,0.6),BLUE_SIGN)
    for py in (-2.8,2.8): cyl("busstop_post",(0.9,py,1.3),0.06,2.6,STEEL)
def prop_sign():
    clear(); cyl("sign_post",(0,0,1.5),0.06,3,STEEL)
    box("sign_board_blue",(0,0,3.2),(2.4,0.08,1.1),BLUE_SIGN)
    box("sign_board_border",(0,-0.05,3.2),(2.5,0.03,1.2),LINE)
def prop_guard():
    clear(); guardrail(0,8)
def prop_tree():
    clear(); tree(0,0,1.2)
def prop_bump():
    clear(); box("speed_bump",(0,0,0.09),(7,0.7,0.18),BLACK)
    for i in range(4): box("speed_bump_stripe",(-2.6+i*1.75,0,0.19),(0.9,0.72,0.02),YEL)
def prop_manhole():
    clear(); cyl("manhole",(0,0,0.02),0.45,0.04,CONC_D,verts=16)
    cyl("manhole_rim",(0,0,0.045),0.32,0.02,STEEL,verts=16)
props=[("prop_light_pole",prop_light),("prop_traffic_light",prop_traffic),("prop_bus_stop",prop_busstop),
("prop_persian_sign",prop_sign),("prop_guardrail_8m",prop_guard),("prop_plane_tree",prop_tree),
("prop_speed_bump",prop_bump),("prop_manhole",prop_manhole)]
for name,fn in props:
    fn(); export("09_"+name)
# combined props preview: rebuild row
clear(); CLEAR_ON[0]=False
# simple row preview using boxes representation: re-run each offset via translating after build
offset=0
for name,fn in props:
    before=set(bpy.data.objects); fn()
    for o in bpy.data.objects:
        if o not in before: o.location.x+=offset
    offset+=9
render("09_props",(offset/2,-26,16),(offset/2-4,0,1))
export("09_props_pack_all")
print("ALL DONE")
