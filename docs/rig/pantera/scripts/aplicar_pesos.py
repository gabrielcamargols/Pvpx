import bpy, sys
sys.path.insert(0,"/home/claude/rig")
import importlib, pesos2 as pesos; importlib.reload(pesos)
from pesos2 import *
bpy.ops.wm.open_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_etapa1.blend")
arm=bpy.data.objects["Pantera_Rig"]; corpo=bpy.data.objects["Pantera_FBX"]
final,heat=aplicar_pesos(arm, corpo, CFG)
# peitoral: rígido no Peito; olhos: branco/contorno no Olho, pupila na Pupila; sobrancelhas
def r_peitoral(o,v): return "Peito"
# peitoral: acompanha a coluna e as clavículas por baixo dele (placa dobra pouco), sem pegar os braços
pesos_transferidos(arm, bpy.data.objects["Peitoral"], corpo, {"Coluna1","Coluna2","Peito","Pescoco","Clavicula.L","Clavicula.R"}, suavizar=6, rigidez=0.25)
for s in "LR":
    nome="Olho_E" if s=="L" else "Olho_D"
    o=bpy.data.objects[nome]
    pup=[i for i,m in enumerate(o.data.materials) if "Pupila" in m.name]
    vp=set()
    for f in o.data.polygons:
        if f.material_index in pup: vp.update(f.vertices)
    pesos_rigidos(arm, o, lambda ob,v,s=s,vp=vp: f"Pupila.{s}" if v.index in vp else f"Olho.{s}")
    pesos_rigidos(arm, bpy.data.objects["Sobrancelha_E" if s=="L" else "Sobrancelha_D"], lambda ob,v,s=s: f"Sobrancelha.{s}")
cont={}
for w in final:
    k=max(w,key=w.get); cont[k]=cont.get(k,0)+1
print("DOMINANTES", sorted(cont.items(), key=lambda x:-x[1]))
print("MAX INFLUENCIAS", max(len(w) for w in final), "SEM PESO", sum(1 for w in final if not w))
bpy.ops.wm.save_as_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_pesos.blend")
hc={}
for w in heat:
    k=max(w,key=w.get) if w else None; hc[k]=hc.get(k,0)+1
print("HEAT", sorted(hc.items(), key=lambda x:-(x[1])))
