import bpy
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath='PvPx_Kabutomushi_Animado.glb')
rig=bpy.data.objects['Kabutomushi.001']
for o in list(bpy.data.objects):
    if o.name in ('Kabutomushi_Rig','Icosphere','Icosphere.001'):
        bpy.data.objects.remove(o, do_unlink=True)
for b in rig.pose.bones: b.custom_shape=None
rig.name='Kabuto'; rig.data.name='Kabuto'
print('acoes', [a.name for a in bpy.data.actions], 'objs', [o.name for o in bpy.data.objects])
# todas as ações ficam disponíveis (NLA) para o exportador
ad=rig.animation_data or rig.animation_data_create()
ad.action=None
for a in bpy.data.actions:
    a.use_fake_user=True
    t=ad.nla_tracks.new(); t.name=a.name; t.strips.new(a.name, 0, a)
bpy.ops.export_scene.gltf(filepath='/home/claude/kabuto/kabuto.glb', export_format='GLB', export_animation_mode='NLA_TRACKS', export_force_sampling=True, export_def_bones=False, export_yup=True)
