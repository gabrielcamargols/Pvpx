import bpy, bmesh, math
from mathutils import Vector, Matrix
def malha_ossos(arm, nome="OssosVis", filtro=None, raio=0.006, cor=(1,0.75,0.1,1)):
    """Malha de octaedros nos ossos (para renderizar o esqueleto no Cycles)."""
    bm=bmesh.new()
    dg=bpy.context.evaluated_depsgraph_get()
    for pb in arm.pose.bones:
        if filtro and not filtro(pb): continue
        h=arm.matrix_world@pb.head; t=arm.matrix_world@pb.tail
        d=t-h; L=d.length
        if L<1e-5: continue
        q=d.normalized().to_track_quat('Z','Y')
        r=min(raio, L*0.18)
        pts=[Vector((0,0,0)),Vector((r,0,L*0.2)),Vector((0,r,L*0.2)),Vector((-r,0,L*0.2)),Vector((0,-r,L*0.2)),Vector((0,0,L))]
        vs=[bm.verts.new(h+q@p) for p in pts]
        for a,b in ((1,2),(2,3),(3,4),(4,1)):
            bm.faces.new((vs[0],vs[a],vs[b])); bm.faces.new((vs[5],vs[b],vs[a]))
        for c in (h,t):
            s=bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r*0.9)
            bmesh.ops.translate(bm, verts=s['verts'], vec=c)
    me=bpy.data.meshes.new(nome); bm.to_mesh(me); bm.free()
    if nome in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects[nome])
    o=bpy.data.objects.new(nome,me); bpy.context.scene.collection.objects.link(o)
    m=bpy.data.materials.get("MatOssos") or bpy.data.materials.new("MatOssos")
    m.use_nodes=True; bsdf=m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value=cor; bsdf.inputs["Emission Color"].default_value=cor; bsdf.inputs["Emission Strength"].default_value=1.5
    me.materials.append(m)
    return o
def raio_x(objs, alpha=0.35):
    """Deixa malhas semitransparentes (para ver os ossos por dentro)."""
    for o in objs:
        for slot in o.material_slots:
            m=slot.material
            if m is None or m.get("_rx"): continue
            m2=m.copy(); m2["_rx"]=1; m2.use_nodes=True
            nt=m2.node_tree; out=[n for n in nt.nodes if n.type=='OUTPUT_MATERIAL'][0]
            src=out.inputs['Surface'].links[0].from_socket if out.inputs['Surface'].links else None
            tr=nt.nodes.new('ShaderNodeBsdfTransparent'); mix=nt.nodes.new('ShaderNodeMixShader')
            mix.inputs[0].default_value=1-alpha
            nt.links.new(tr.outputs[0], mix.inputs[1])
            if src: nt.links.new(src, mix.inputs[2])
            nt.links.new(mix.outputs[0], out.inputs['Surface'])
            slot.material=m2
