import bpy, math
from mathutils import Vector
def setup_render(res=500, ortho=1.15, alvo=(0,0,0)):
    sc=bpy.context.scene
    if "CamR" not in bpy.data.objects:
        cam=bpy.data.cameras.new("CamR"); co=bpy.data.objects.new("CamR",cam); sc.collection.objects.link(co)
        l=bpy.data.lights.new("SolR",'SUN'); l.energy=4.5; lo=bpy.data.objects.new("SolR",l); sc.collection.objects.link(lo); lo.rotation_euler=(0.9,0.3,1.2)
        l2=bpy.data.lights.new("SolR2",'SUN'); l2.energy=2.2; lo2=bpy.data.objects.new("SolR2",l2); sc.collection.objects.link(lo2); lo2.rotation_euler=(1.1,0,-2.4)
        l3=bpy.data.lights.new("SolR3",'SUN'); l3.energy=1.6; lo3=bpy.data.objects.new("SolR3",l3); sc.collection.objects.link(lo3); lo3.rotation_euler=(0.9,0,2.6)
    co=bpy.data.objects["CamR"]; sc.camera=co
    co.data.type='ORTHO'; co.data.ortho_scale=ortho
    sc.render.resolution_x=res; sc.render.resolution_y=res
    sc.render.engine='CYCLES'; sc.cycles.samples=12; sc.cycles.device='CPU'
    sc.cycles.use_denoising=False
    if sc.world is None: sc.world=bpy.data.worlds.new("W")
    sc.world.color=(0.75,0.77,0.8)
    sc.render.film_transparent=False
    return co
VISTAS={"frente":(0,0),"lado":(90,0),"tras":(180,0),"tres_quartos":(40,15)}
def render_vistas(prefixo, alvo=Vector((0,0,0)), ortho=1.15, res=420, vistas=VISTAS, dist=4.0):
    co=setup_render(res, ortho)
    sc=bpy.context.scene; outs=[]
    for nome,(az,el) in vistas.items():
        a=math.radians(az); e=math.radians(el)
        d=Vector((math.cos(a)*math.cos(e), math.sin(a)*math.cos(e), math.sin(e)))*dist
        co.location=alvo+d
        co.rotation_euler=(d.normalized()*-1).to_track_quat('-Z','Y').to_euler()
        sc.render.filepath=f"{prefixo}_{nome}.png"
        bpy.ops.render.render(write_still=True); outs.append(sc.render.filepath)
    return outs
