"""Junta: rig + pesos + espada e armadura provisória (referência do Godot) presas aos ossos."""
import bpy, sys
from mathutils import Vector, Matrix
bpy.ops.wm.open_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_pesos.blend")
arm=bpy.data.objects["Pantera_Rig"]
antes=set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath="/home/claude/rig/pantera/pantera_acessorios_godot.glb")
novos=[o for o in bpy.data.objects if o not in antes]
col=bpy.data.collections.new("Acessorios_Godot_referencia"); bpy.context.scene.collection.children.link(col)
for o in novos:
    for c in o.users_collection: c.objects.unlink(o)
    col.objects.link(o)
# o brilho da espada é transparente no jogo
for o in novos:
    if o.type=='MESH' and o.name.startswith("_MeshInstance3D_36"): o.hide_render=True
P=arm.pose.bones; B=arm.data.bones
def prender(o, osso):
    mw=o.matrix_world.copy()
    o.parent=arm; o.parent_type='BONE'; o.parent_bone=osso
    bpy.context.view_layer.update()
    o.matrix_world=mw
# espada: punho no soquete Arma.R, lâmina ao longo do eixo Y do osso (para a frente)
esp=bpy.data.objects["Espada_PROVISORIA"]
b=B["Arma.R"]
alvo=b.matrix_local.copy()   # Y = direção do osso
# a espada tem a lâmina no +Z local; gira -90° em X para a lâmina ir para +Y do osso
M=alvo@Matrix.Rotation(-1.5708,4,'X')
esp.parent=None
esp.matrix_world=M
prender(esp,"Arma.R")
# armadura: cada peça no osso mais próximo do seu centro (como um BoneAttachment3D no Godot)
def centro(o):
    bb=[o.matrix_world@Vector(c) for c in o.bound_box]; return sum(bb,Vector())/8
ossos_arm=["Peito","Coluna2","Quadril","Clavicula.L","Clavicula.R","BracoTorcao.L","BracoTorcao.R","AntebracoTorcao.L","AntebracoTorcao.R",
           "Coxa.L","Coxa.R","Canela.L","Canela.R","Pe.L","Pe.R"]
raiz=bpy.data.objects.get("Armadura_PROVISORIA")
for o in [o for o in novos if o.type=='MESH' and raiz and (o.parent==raiz)]:
    c=centro(o)
    def d(n): 
        h=B[n].head_local; t=B[n].tail_local; u=max(0,min(1,(c-h).dot(t-h)/max((t-h).length_squared,1e-9))); return (c-(h+(t-h)*u)).length
    osso=min(ossos_arm,key=d)
    # saiote e cinto: quadril; botas: pé
    if c.z<-0.35: osso="Pe.L" if c.y>0 else "Pe.R"
    prender(o,osso)
# abas do Godot: usam os ossos AbaFrente/AbaTras deste rig no jogo; aqui só como referência no quadril
for o in novos:
    if o.type=='ARMATURE': o.hide_render=True; o.hide_viewport=True
    if o.type=='MESH' and o.name.startswith(("AbaFrente","AbaTras")):
        for m in list(o.modifiers): o.modifiers.remove(m)
        o.hide_render=True
col.hide_render=False
bpy.ops.wm.save_as_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_montado.blend")
print("OK montado", len(novos))
