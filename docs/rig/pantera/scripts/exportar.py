import bpy, sys
import sys; sys.path.insert(0,"/home/claude/rig")
bpy.ops.wm.open_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_animado.blend")
arm=bpy.data.objects["Pantera_Rig"]
bpy.ops.object.select_all(action='DESELECT')
meshes=[bpy.data.objects[n] for n in ("Pantera_FBX","Peitoral","Olho_E","Olho_D","Sobrancelha_E","Sobrancelha_D")]
for o in meshes+[arm]: o.select_set(True)
bpy.context.view_layer.objects.active=arm
arm.animation_data.action=None
from poses import zerar
zerar(arm)
import inspect
ops=bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
kw=dict(filepath="/home/claude/rig/pantera/pantera_cinza_rig.glb", export_format='GLB', use_selection=True,
        export_def_bones=True, export_animations=True, export_animation_mode='ACTIONS', export_force_sampling=True,
        export_frame_step=1, export_skins=True, export_morph=False, export_apply=False, export_yup=True,
        export_materials='EXPORT', export_image_format='AUTO')
kw={k:v for k,v in kw.items() if k in ops or k=="filepath"}
bpy.ops.export_scene.gltf(**kw)
print("EXPORT OK", sorted(kw))
