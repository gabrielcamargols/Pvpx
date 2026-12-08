import bpy, sys, math, json
from mathutils import Vector
sys.path.insert(0,"/home/claude/rig")
import importlib, poses; importlib.reload(poses)
from poses import POSES, aplicar
from comum import render_vistas
arq=sys.argv[sys.argv.index("--")+1]; prefixo=sys.argv[sys.argv.index("--")+2]
renderizar = "--render" in sys.argv
sel=[a for a in sys.argv[sys.argv.index("--")+3:] if not a.startswith("--")]
bpy.ops.wm.open_mainfile(filepath=arq)
arm=bpy.data.objects["Pantera_Rig"]; corpo=bpy.data.objects["Pantera_FBX"]
vg={g.index:g.name for g in corpo.vertex_groups}
domv=[max(v.groups,key=lambda g:g.weight) for v in corpo.data.vertices]
domn=[vg[g.group] for g in domv]
rest=[v.co.copy() for v in corpo.data.vertices]
edges=[tuple(e.vertices) for e in corpo.data.edges]
polys=[tuple(p.vertices) for p in corpo.data.polygons]
def area_normal(co, pv):
    if len(pv)<3: return 0, Vector()
    n=Vector(); a=0
    for i in range(1,len(pv)-1):
        c=(co[pv[i]]-co[pv[0]]).cross(co[pv[i+1]]-co[pv[0]]); n+=c
    return n.length*0.5, (n.normalized() if n.length>0 else n)
rest_an=[area_normal(rest,p) for p in polys]
res={}
for nome,(passos,props) in POSES.items():
    if sel and nome not in sel: continue
    aplicar(arm, passos, props)
    dg=bpy.context.evaluated_depsgraph_get()
    ev=corpo.evaluated_get(dg); me=ev.to_mesh()
    co=[v.co.copy() for v in me.vertices]
    ev.to_mesh_clear()
    # estiramento de arestas
    piores=[]
    for a,b in edges:
        r0=(rest[a]-rest[b]).length
        if r0<0.003: continue   # arestas minúsculas (quinas) distorcem a razão
        r=(co[a]-co[b]).length/r0
        piores.append((r,domn[a],domn[b]))
    piores.sort()
    enc=piores[:3]; est=piores[-3:]
    # área e inversão (normal comparada à normal girada pelo osso dominante)
    P=arm.pose.bones
    inv=0; colap=0; reg={}
    for fi,pv in enumerate(polys):
        a0,n0=rest_an[fi]
        if a0<1e-7: continue
        a1,n1=area_normal(co,pv)
        b=domn[pv[0]]
        R=(P[b].matrix.to_3x3()@P[b].bone.matrix_local.to_3x3().inverted())
        nr=(R@n0).normalized()
        if n1.length>0 and nr.dot(n1)< -0.2: inv+=1; reg[b]=reg.get(b,0)+1
        if a1/a0<0.25: colap+=1; reg[b]=reg.get(b,0)+1
    res[nome]=dict(estica_max=round(est[-1][0],2), estica_onde=est[-1][1:], comprime_min=round(enc[0][0],2), comprime_onde=enc[0][1:],
                   faces_invertidas=inv, faces_colapsadas=colap, regioes=reg)
    print("POSE",nome,json.dumps(res[nome],ensure_ascii=False))
    if renderizar:
        render_vistas(f"{prefixo}_{nome}", res=300)
json.dump(res,open(prefixo+"_metricas.json","w"),ensure_ascii=False,indent=1)
