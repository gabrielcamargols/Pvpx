import bpy, sys, math
from mathutils import Vector, Quaternion, Euler
sys.path.insert(0,"/home/claude/rig")
from comum import render_vistas
from poses import zerar
arm=None; P=None
if __name__=="__main__":
    bpy.ops.wm.open_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_pesos.blend")
    arm=bpy.data.objects["Pantera_Rig"]; P=arm.pose.bones
def q(ax,g): return Quaternion(Vector(ax),math.radians(g))
# expressões: valores locais dos controles do rosto (iguais nos dois lados, espelhados pelo roll)
EXPR={
 "neutra": {},
 "piscar": {"CTRL_Piscar.*":("loc",(0,-0.02,0))},
 "olhar_esquerda": {"CTRL_Olhar":("loc",(0,0,0)), "_olhar":(0,0.25,0)},
 "olhar_baixo": {"_olhar":(0,0,-0.15)},
 "mandibula_aberta": {"CTRL_Mandibula":("rotx",20)},
 "combate": {"CTRL_Sobrancelha.*":("rot",(0,1,0),14,(0,0,-0.004)), "CTRL_Piscar.*":("loc",(0,-0.004,0)), "CTRL_Orelha1.*":("rot",(0,1,0),-20,None)},
 "impacto": {"CTRL_Sobrancelha.*":("rot",(0,1,0),-18,(0,0,0.005)), "CTRL_Piscar.*":("loc",(0,-0.017,0)), "CTRL_Mandibula":("rotx",10), "CTRL_Orelha1.*":("rot",(0,1,0),-35,None)},
 "esforco": {"CTRL_Sobrancelha.*":("rot",(0,1,0),20,(0,0,-0.005)), "CTRL_Piscar.*":("loc",(0,-0.010,0)), "CTRL_Mandibula":("rotx",6), "CTRL_Orelha1.*":("rot",(0,1,0),-25,None)},
}
def aplicar_expr(nome):
    zerar(arm)
    for k,v in EXPR[nome].items():
        if k=="_olhar":
            P["CTRL_Olhar"].location=Vector(v); continue
        for s in ("L","R") if "*" in k else ("",):
            n=k.replace("*",s)
            pb=P[n]
            if v[0]=="loc": pb.location=Vector(v[1])
            elif v[0]=="rotx": pb.rotation_quaternion=q((1 if True else 0,0,0), v[1]) 
            elif v[0]=="rot":
                eixo=Vector(v[1])
                if s=="R" and n.startswith("CTRL_Sobrancelha"): eixo=-eixo   # espelha a inclinação
                pb.rotation_quaternion=q(eixo, v[2])
                if v[3]: 
                    # deslocamento no mundo convertido para local
                    mw=pb.bone.matrix_local.to_3x3(); pb.location=mw.inverted()@Vector(v[3])
    bpy.context.view_layer.update()
if __name__=="__main__":
    import json
    for n in EXPR:
        aplicar_expr(n)
        render_vistas(f"/home/claude/rig/pantera/rosto_{n}", alvo=Vector((0,0,0.35)), ortho=0.28, res=260, vistas={"frente":(0,0),"q":(35,5)})
