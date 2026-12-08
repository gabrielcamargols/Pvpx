"""Rig de controle da Pantera: ossos DEF (exportados), MCH (mecanismo) e CTRL (animador)."""
import bpy, sys, math
from mathutils import Vector, Matrix
sys.path.insert(0,"/home/claude/rig")
import importlib, pantera_def; importlib.reload(pantera_def)
from pantera_def import OSSOS, SEM_PESO
R=math.radians

def _sinal(arm, nome, eixo, ref):
    """+1 se girar o osso +eixo local leva a ponta na direção ref (no mundo)."""
    from mathutils import Quaternion
    pb=arm.pose.bones[nome]; q0=pb.rotation_quaternion.copy(); t0=pb.tail.copy()
    pb.rotation_quaternion=Quaternion(Vector(eixo), R(10)); bpy.context.view_layer.update()
    d=(pb.tail-t0).dot(Vector(ref)); pb.rotation_quaternion=q0; bpy.context.view_layer.update()
    return 1 if d>0 else -1
def _limite(arm, nome, x=None, y=None, z=None):
    c=arm.pose.bones[nome].constraints.new('LIMIT_ROTATION'); c.owner_space='LOCAL'; c.use_transform_limit=True; c.name="Limite anatômico"
    for ax,v in (("x",x),("y",y),("z",z)):
        if v is None: continue
        setattr(c,f"use_limit_{ax}",True); setattr(c,f"min_{ax}",R(min(v))); setattr(c,f"max_{ax}",R(max(v)))
def _forma(nome, tipo, tam=1.0):
    import bmesh
    if nome in bpy.data.objects: return bpy.data.objects[nome]
    bm=bmesh.new()
    if tipo=="circulo":
        bmesh.ops.create_circle(bm, segments=24, radius=1.0)
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0,0,0), matrix=__import__("mathutils").Matrix.Rotation(R(90),3,'X'))
    elif tipo=="cubo":
        bmesh.ops.create_cube(bm, size=1.0)
    elif tipo=="esfera":
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.5)
    elif tipo=="seta":
        vs=[bm.verts.new(v) for v in ((0,0,0),(0,1,0),(-0.25,0.7,0),(0.25,0.7,0))]
        bm.edges.new((vs[0],vs[1])); bm.edges.new((vs[1],vs[2])); bm.edges.new((vs[1],vs[3]))
    elif tipo=="quadrado":
        vs=[bm.verts.new(v) for v in ((-1,0,-1),(1,0,-1),(1,0,1),(-1,0,1))]
        for i in range(4): bm.edges.new((vs[i],vs[(i+1)%4]))
    me=bpy.data.meshes.new(nome); bm.to_mesh(me); bm.free()
    if tipo in ("cubo","esfera"):
        # só arestas (fica como arame no viewport)
        me.polygons.foreach_set("hide",[False]*len(me.polygons))
    o=bpy.data.objects.new(nome,me)
    col=bpy.data.collections.get("WGT_Formas") or bpy.data.collections.new("WGT_Formas")
    if col.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(col)
    col.objects.link(o); col.hide_render=True; col.hide_viewport=True
    return o
def finalizar_controles(arm):
    P=arm.pose.bones
    bpy.context.view_layer.update()
    # limites anatômicos (sinal da flexão medido no próprio rig)
    for s,sy in (("L",1),("R",-1)):
        fe=_sinal(arm,f"FK_Antebraco.{s}",(1,0,0),(1,0,0))      # cotovelo: dobra só para a frente
        _limite(arm,f"FK_Antebraco.{s}",x=(0,150*fe),y=(0,0),z=(0,0))
        fj=_sinal(arm,f"FK_Canela.{s}",(1,0,0),(-1,0,0))        # joelho: dobra só para trás
        _limite(arm,f"FK_Canela.{s}",x=(0,155*fj),y=(-8,8),z=(0,0))
        _limite(arm,f"FK_Mao.{s}",x=(-75,75),y=(-80,80),z=(-35,35))
        _limite(arm,f"FK_Pe.{s}",x=(-45,50),y=(-20,20),z=(-25,25))
        _limite(arm,f"FK_DedosPe.{s}",x=(-60,40),y=(0,0),z=(0,0))
        _limite(arm,f"CTRL_Clavicula.{s}",x=(-25,25),y=(-15,15),z=(-30,30))
        _limite(arm,f"CTRL_Escapula.{s}",x=(-20,20),y=(-10,10),z=(-20,20))
        for o in ("Orelha1","Orelha2"): _limite(arm,f"CTRL_{o}.{s}",x=(-45,45),y=(-30,30),z=(-40,40))
        _limite(arm,f"CTRL_Sobrancelha.{s}",x=(-25,25),y=(-15,15),z=(-25,25))
        for d in ["Polegar1","Polegar2"]+[f"Dedo{i}_{k}" for i in (1,2,3) for k in (1,2)]:
            _limite(arm,f"CTRL_{d}.{s}",x=(-70,60),y=(-10,10),z=(-15,15))
        _limite(arm,f"CTRL_Empunhadura.{s}",x=(-90,37.5),y=(0,0),z=(0,0))
        # IK: cotovelo e joelho como dobradiças
        for mch,f in ((f"MCH_IK_Antebraco.{s}",fe),(f"MCH_IK_Canela.{s}",fj)):
            pb=P[mch]; pb.lock_ik_y=True; pb.lock_ik_z=True; pb.use_ik_limit_x=True
            pb.ik_min_x=R(min(0,152*f)); pb.ik_max_x=R(max(0,152*f))
    for n,lim in (("CTRL_Coluna1",(-30,30)),("CTRL_Coluna2",(-30,30)),("CTRL_Peito",(-25,25))):
        _limite(arm,n,x=lim,y=(-25,25),z=(-22,22))
    _limite(arm,"CTRL_Pescoco",x=(-35,35),y=(-40,40),z=(-30,30))
    _limite(arm,"CTRL_Cabeca",x=(-40,40),y=(-50,50),z=(-35,35))
    fm=_sinal(arm,"CTRL_Mandibula",(1,0,0),(0,0,-1))
    _limite(arm,"CTRL_Mandibula",x=(0,22*fm),y=(-5,5),z=(-6,6))
    # formas e cores
    forma={"circulo":_forma("WGT_Circulo","circulo"),"cubo":_forma("WGT_Cubo","cubo"),"esfera":_forma("WGT_Esfera","esfera"),
           "seta":_forma("WGT_Seta","seta"),"quadrado":_forma("WGT_Quadrado","quadrado")}
    for pb in P:
        n=pb.name
        if not n.startswith(("CTRL_","FK_")): continue
        lado=n[-1] if n[-2]=="." else "C"
        pb.color.palette={"L":"THEME04","R":"THEME01"}.get(lado,"THEME09")
        if any(k in n for k in ("Olhar","Piscar","Sobrancelha","Mandibula","Orelha")): pb.color.palette="THEME03"
        tipo,esc="circulo",1.0
        if "IK_Mao" in n or "IK_Pe" in n: tipo,esc="cubo",1.2
        elif "Polo" in n: tipo,esc="esfera",0.6
        elif n in ("CTRL_Raiz",): tipo,esc="quadrado",3.0
        elif n=="CTRL_Torso": tipo,esc="quadrado",2.2
        elif n=="CTRL_Propriedades": tipo,esc="seta",1.0
        elif "Rolar" in n or "Empunhadura" in n: tipo,esc="seta",1.5
        elif "Olhar" in n or "Piscar" in n: tipo,esc="esfera",0.8
        elif "Arma" in n: tipo,esc="seta",2.0
        elif n.startswith(("CTRL_Dedo","CTRL_Polegar")): esc=0.5
        elif n.startswith("FK_") or n.startswith("CTRL_Coluna") or n in ("CTRL_Peito","CTRL_Quadril","CTRL_Pescoco","CTRL_Cabeca"): esc=1.2
        pb.custom_shape=forma[tipo]; pb.custom_shape_scale_xyz=(esc,esc,esc)
        if tipo=="circulo": pb.use_custom_shape_bone_size=True
    # travas: controles de IK/polos só movem; dedos/cabeça só giram
    for pb in P:
        n=pb.name
        if n.startswith(("FK_","CTRL_Coluna","CTRL_Peito","CTRL_Pescoco","CTRL_Cabeca","CTRL_Dedo","CTRL_Polegar","CTRL_Orelha","CTRL_Clavicula","CTRL_Escapula","CTRL_Empunhadura","CTRL_RolarPe","CTRL_Mandibula","CTRL_Aba")):
            pb.lock_location=(True,True,True)
        if "Polo" in n or "Olhar" in n or "Piscar" in n: pb.lock_rotation=(True,True,True); pb.lock_rotation_w=True
        if n.startswith(("CTRL_","FK_")): pb.lock_scale=(True,True,True)
    for n in ("CTRL_Raiz","CTRL_Torso","CTRL_Quadril"): P[n].lock_scale=(False,False,False) if n=="CTRL_Raiz" else (True,True,True)

def construir(arquivo_saida, base="/home/claude/rig/pantera/pantera_original_importado.blend"):
    bpy.ops.wm.open_mainfile(filepath=base)
    ad=bpy.data.armatures.new("Pantera_Esqueleto"); arm=bpy.data.objects.new("Pantera_Rig",ad)
    bpy.context.scene.collection.objects.link(arm); bpy.context.view_layer.objects.active=arm
    arm.show_in_front=True
    # ---------- coleções de ossos
    cols={}
    for n in ["Controles","Controles FK","Controles IK","Rosto","Dedos","Abas e soquetes","Deformação","Mecanismo"]:
        cols[n]=ad.collections.new(n)
    cols["Deformação"].is_visible=False; cols["Mecanismo"].is_visible=False
    bpy.ops.object.mode_set(mode='EDIT'); E=ad.edit_bones
    def novo(nome, h, t, pai=None, roll_z=None, deform=False, col="Mecanismo", copiar=None):
        eb=E.new(nome)
        if copiar:
            src=E[copiar]; eb.head=src.head.copy(); eb.tail=src.tail.copy(); eb.roll=src.roll
        else:
            eb.head=Vector(h); eb.tail=Vector(t)
            if roll_z is not None: eb.align_roll(Vector(roll_z))
        if pai: eb.parent=E[pai]
        eb.use_deform=deform
        cols[col].assign(eb)
        return eb
    # DEF
    for n,h,t,p,z,d in OSSOS:
        eb=E.new(n); eb.head=h; eb.tail=t
        if z: eb.align_roll(z)
        eb.use_deform=True; cols["Deformação"].assign(eb)
    for n,h,t,p,z,d in OSSOS:
        if p: E[n].parent=E[p]
    # mão: articulação do punho ligada (sem deslocamento)
    for n in E:
        if n.parent and (n.head-n.parent.tail).length<1e-4 and not n.name.startswith(("BracoTorcao","Arma")): n.use_connect=True
    # ---------- controles globais e tronco
    novo("CTRL_Raiz",(0,0,-0.5),(0,0,-0.30),None,(1,0,0),col="Controles")
    novo("CTRL_Propriedades",(-0.12,0,0.46),(-0.12,0,0.52),"CTRL_Raiz",(1,0,0),col="Controles")
    novo("CTRL_Torso",(-0.012,0,-0.07),(-0.012,0,0.0),"CTRL_Raiz",(1,0,0),col="Controles")   # centro de massa
    novo("CTRL_Quadril",None,None,"CTRL_Torso",copiar="Quadril",col="Controles")  # gira na altura das articulações do quadril
    for n,p in (("Coluna1","CTRL_Torso"),("Coluna2","CTRL_Coluna1"),("Peito","CTRL_Coluna2"),("Pescoco","CTRL_Peito"),("Cabeca","CTRL_Pescoco")):
        novo("CTRL_"+n,None,None,p,copiar=n,col="Controles")
    E["Raiz"].parent=None
    novo("CTRL_Mandibula",None,None,"CTRL_Cabeca",copiar="Mandibula",col="Rosto")
    for s in "LR":
        novo(f"CTRL_Orelha1.{s}",None,None,"CTRL_Cabeca",copiar=f"Orelha1.{s}",col="Rosto")
        novo(f"CTRL_Orelha2.{s}",None,None,f"CTRL_Orelha1.{s}",copiar=f"Orelha2.{s}",col="Rosto")
        novo(f"CTRL_Sobrancelha.{s}",None,None,"CTRL_Cabeca",copiar=f"Sobrancelha.{s}",col="Rosto")
        novo(f"CTRL_Piscar.{s}",(0.10,0.056*(1 if s=='L' else -1),0.375),(0.10,0.056*(1 if s=='L' else -1),0.395),"CTRL_Cabeca",(1,0,0),col="Rosto")
    # olhar: alvo à frente do rosto (segue a cabeça)
    novo("CTRL_Olhar",(0.42,0,0.336),(0.42,0,0.366),"CTRL_Cabeca",(1,0,0),col="Rosto")
    for s,sy in (("L",1),("R",-1)):
        novo(f"CTRL_Olhar.{s}",(0.42,0.056*sy,0.336),(0.42,0.056*sy,0.356),"CTRL_Olhar",(1,0,0),col="Rosto")
        novo(f"MCH_OlharDir.{s}",None,None,"Cabeca",copiar=f"Olho.{s}")   # aponta para o alvo
    # ---------- braços
    for s,sy in (("L",1),("R",-1)):
        novo(f"CTRL_Clavicula.{s}",None,None,"CTRL_Peito",copiar=f"Clavicula.{s}",col="Controles")
        novo(f"CTRL_Escapula.{s}",None,None,"CTRL_Peito",copiar=f"Escapula.{s}",col="Controles")
        novo(f"FK_Braco.{s}",None,None,f"CTRL_Clavicula.{s}",copiar=f"Braco.{s}",col="Controles FK")
        novo(f"FK_Antebraco.{s}",None,None,f"FK_Braco.{s}",copiar=f"Antebraco.{s}",col="Controles FK")
        novo(f"FK_Mao.{s}",None,None,f"FK_Antebraco.{s}",copiar=f"Mao.{s}",col="Controles FK")
        novo(f"MCH_IK_Braco.{s}",None,None,f"CTRL_Clavicula.{s}",copiar=f"Braco.{s}")
        novo(f"MCH_IK_Antebraco.{s}",None,None,f"MCH_IK_Braco.{s}",copiar=f"Antebraco.{s}")
        E[f"MCH_IK_Antebraco.{s}"].use_connect=True
        ik=novo(f"CTRL_IK_Mao.{s}",None,None,"CTRL_Raiz",copiar=f"Mao.{s}",col="Controles IK")
        novo(f"MCH_IK_Mao.{s}",None,None,f"MCH_IK_Antebraco.{s}",copiar=f"Mao.{s}")
        # pólo atrás do cotovelo (o cotovelo dobra para a frente)
        cot=E[f"Antebraco.{s}"].head
        novo(f"CTRL_Polo_Braco.{s}",(cot.x-0.22,cot.y,cot.z),(cot.x-0.22,cot.y,cot.z+0.03),"CTRL_Raiz",(1,0,0),col="Controles IK")
        # empunhadura: girar fecha/abre todos os dedos
        m=E[f"Mao.{s}"]
        novo(f"CTRL_Empunhadura.{s}",(m.head.x,m.head.y+0.07*sy,m.head.z),(m.head.x,m.head.y+0.07*sy,m.head.z-0.035),f"Mao.{s}",(1,0,0),col="Dedos")
        for d in ["Polegar1","Polegar2"]+[f"Dedo{i}_{k}" for i in (1,2,3) for k in (1,2)]:
            pai={"Polegar1":f"Mao.{s}","Polegar2":f"CTRL_Polegar1.{s}"}.get(d) or (f"Mao.{s}" if d.endswith("_1") else f"CTRL_{d[:-2]}_1.{s}")
            novo(f"CTRL_{d}.{s}",None,None,pai,copiar=f"{d}.{s}",col="Dedos")
        novo(f"CTRL_Arma.{s}",None,None,f"Mao.{s}",copiar=f"Arma.{s}",col="Abas e soquetes")
    # ---------- pernas com pé reverso (rolar o pé)
    for s,sy in (("L",1),("R",-1)):
        novo(f"FK_Coxa.{s}",None,None,"CTRL_Quadril",copiar=f"Coxa.{s}",col="Controles FK")
        novo(f"FK_Canela.{s}",None,None,f"FK_Coxa.{s}",copiar=f"Canela.{s}",col="Controles FK")
        novo(f"FK_Pe.{s}",None,None,f"FK_Canela.{s}",copiar=f"Pe.{s}",col="Controles FK")
        novo(f"FK_DedosPe.{s}",None,None,f"FK_Pe.{s}",copiar=f"DedosPe.{s}",col="Controles FK")
        novo(f"MCH_IK_Coxa.{s}",None,None,"CTRL_Quadril",copiar=f"Coxa.{s}")
        novo(f"MCH_IK_Canela.{s}",None,None,f"MCH_IK_Coxa.{s}",copiar=f"Canela.{s}"); E[f"MCH_IK_Canela.{s}"].use_connect=True
        pe=E[f"Pe.{s}"]; dp=E[f"DedosPe.{s}"]
        calc=Vector((-0.085,0.110*sy,-0.5)); ponta=Vector((0.130,0.140*sy,-0.5)); bola=Vector((dp.head.x,dp.head.y,-0.5))
        novo(f"CTRL_IK_Pe.{s}",(calc.x,calc.y,-0.5),(ponta.x,ponta.y,-0.5),"CTRL_Raiz",(0,0,1),col="Controles IK")
        novo(f"CTRL_RolarPe.{s}",(calc.x-0.03,calc.y,-0.47),(calc.x-0.03,calc.y,-0.44),f"CTRL_IK_Pe.{s}",(1,0,0),col="Controles IK")
        novo(f"MCH_Calcanhar.{s}",calc,calc+Vector((0.03,0,0)),f"CTRL_IK_Pe.{s}",(0,0,1))
        novo(f"MCH_PontaPe.{s}",ponta,ponta-Vector((0.03,0,0)),f"MCH_Calcanhar.{s}",(0,0,1))
        novo(f"MCH_Bola.{s}",bola,bola-Vector((0.03,0,0)),f"MCH_PontaPe.{s}",(0,0,1))
        novo(f"MCH_DedosIK.{s}",None,None,f"MCH_PontaPe.{s}",copiar=f"DedosPe.{s}")
        novo(f"MCH_Tornozelo.{s}",None,None,f"MCH_Bola.{s}",copiar=f"Pe.{s}")
        joe=E[f"Canela.{s}"].head
        novo(f"CTRL_Polo_Perna.{s}",(joe.x+0.30,joe.y,joe.z),(joe.x+0.30,joe.y,joe.z+0.03),f"CTRL_IK_Pe.{s}",(1,0,0),col="Controles IK")
    # abas
    for nome in ("AbaFrente","AbaTras"):
        for k in (1,2,3):
            pai="CTRL_Quadril" if k==1 else f"CTRL_{nome}_{k-1}"
            novo(f"CTRL_{nome}_{k}",None,None,pai,copiar=f"{nome}_{k}",col="Abas e soquetes")
    # ângulo do pólo de cada cadeia IK (para a cadeia não girar ao ligar o IK)
    def ang_polo(base, fim, polo):
        b=E[base]; f=E[fim]; pl=E[polo].head
        normal=(f.tail-b.head).cross(pl-b.head)
        proj=normal.cross(b.tail-b.head)
        x=b.x_axis
        a=x.angle(proj)
        if x.cross(proj).dot(b.tail-b.head)<0: a=-a
        return a
    polos={}
    for s in "LR":
        polos[f"MCH_IK_Antebraco.{s}"]=ang_polo(f"MCH_IK_Braco.{s}",f"MCH_IK_Antebraco.{s}",f"CTRL_Polo_Braco.{s}")
        polos[f"MCH_IK_Canela.{s}"]=ang_polo(f"MCH_IK_Coxa.{s}",f"MCH_IK_Canela.{s}",f"CTRL_Polo_Perna.{s}")
    bpy.ops.object.mode_set(mode='POSE')
    P=arm.pose.bones
    # propriedades IK/FK (0 = FK, 1 = IK)
    pp=P["CTRL_Propriedades"]
    for k,v in (("ik_braco_L",0.0),("ik_braco_R",0.0),("ik_perna_L",1.0),("ik_perna_R",1.0)):
        pp[k]=v
        ui=pp.id_properties_ui(k); ui.update(min=0.0,max=1.0,soft_min=0.0,soft_max=1.0,description="0 = FK, 1 = IK")
    def ct(dono, alvo, infl=1.0, prop=None, nome="Copiar", espaco='WORLD'):
        c=P[dono].constraints.new('COPY_TRANSFORMS'); c.target=arm; c.subtarget=alvo; c.influence=infl; c.name=nome
        c.owner_space=espaco; c.target_space=espaco
        if prop: driver(c,"influence",prop)
        return c
    def driver(obj, campo, prop, expr="v"):
        fc=obj.driver_add(campo); d=fc.driver; d.type='SCRIPTED'
        var=d.variables.new(); var.name="v"; var.type='SINGLE_PROP'
        var.targets[0].id=arm; var.targets[0].data_path=f'pose.bones["CTRL_Propriedades"]["{prop}"]'
        d.expression=expr
    # tronco e cabeça: DEF copia o CTRL
    for n in ("Coluna1","Coluna2","Peito","Pescoco","Cabeca","Mandibula"):
        ct(n,"CTRL_"+n)
    ct("Quadril","CTRL_Quadril")
    for s in "LR":
        for n in ("Orelha1","Orelha2","Sobrancelha","Clavicula","Escapula"):
            ct(f"{n}.{s}",f"CTRL_{n}.{s}")
        # olhos: a pupila desliza seguindo o alvo; piscar = escala vertical do olho
        dt=P[f"MCH_OlharDir.{s}"].constraints.new('DAMPED_TRACK'); dt.target=arm; dt.subtarget=f"CTRL_Olhar.{s}"
        tr=P[f"Pupila.{s}"].constraints.new('TRANSFORM'); tr.target=arm; tr.subtarget=f"MCH_OlharDir.{s}"; tr.name="Olhar → pupila"
        tr.map_from='ROTATION'; tr.from_rotation_mode='SWING_TWIST_Y'; tr.map_to='LOCATION'
        tr.owner_space='LOCAL'; tr.target_space='LOCAL'
        tr.from_min_x_rot=R(-30); tr.from_max_x_rot=R(30); tr.from_min_z_rot=R(-30); tr.from_max_z_rot=R(30)
        tr.map_to_x_from='Z'; tr.map_to_z_from='X'
        tr.to_min_x=0.014; tr.to_max_x=-0.014; tr.to_min_z=-0.012; tr.to_max_z=0.012   # a pupila corre dentro do branco
        tr2=P[f"Olho.{s}"].constraints.new('TRANSFORM'); tr2.target=arm; tr2.subtarget=f"CTRL_Piscar.{s}"; tr2.name="Piscar"
        tr2.map_from='LOCATION'; tr2.map_to='SCALE'; tr2.owner_space='LOCAL'; tr2.target_space='LOCAL'
        tr2.from_min_y=-0.02; tr2.from_max_y=0.0; tr2.map_to_z_from='Y'
        tr2.to_min_z_scale=0.08; tr2.to_max_z_scale=1.0; tr2.to_min_x_scale=1; tr2.to_max_x_scale=1; tr2.to_min_y_scale=1; tr2.to_max_y_scale=1
        lim=P[f"CTRL_Piscar.{s}"].constraints.new('LIMIT_LOCATION'); lim.owner_space='LOCAL'
        for ax in "xz": setattr(lim,f"use_min_{ax}",True); setattr(lim,f"use_max_{ax}",True)
        lim.use_min_y=True; lim.min_y=-0.02; lim.use_max_y=True; lim.max_y=0.0; lim.use_transform_limit=True
        # braço: FK + IK misturados
        P[f"MCH_IK_Antebraco.{s}"].constraints.new('IK')
        ikc=P[f"MCH_IK_Antebraco.{s}"].constraints[-1]; ikc.target=arm; ikc.subtarget=f"CTRL_IK_Mao.{s}"; ikc.pole_target=arm; ikc.pole_subtarget=f"CTRL_Polo_Braco.{s}"; ikc.chain_count=2; ikc.use_tail=True
        ikc.pole_angle=polos[f"MCH_IK_Antebraco.{s}"]
        c=P[f"MCH_IK_Mao.{s}"].constraints.new('COPY_ROTATION'); c.target=arm; c.subtarget=f"CTRL_IK_Mao.{s}"
        for dn,fk,mch in (("Braco","FK_Braco","MCH_IK_Braco"),("Antebraco","FK_Antebraco","MCH_IK_Antebraco"),("Mao","FK_Mao","MCH_IK_Mao")):
            ct(f"{dn}.{s}",f"{fk}.{s}",nome="FK")
            ct(f"{dn}.{s}",f"{mch}.{s}",prop=f"ik_braco_{s}",nome="IK")
        # ajudantes de volume: metade da rotação da articulação
        for aj,alvo in ((f"CotoveloMeio.{s}",f"Antebraco.{s}"),(f"JoelhoMeio.{s}",f"Canela.{s}")):
            c=P[aj].constraints.new('COPY_ROTATION'); c.target=arm; c.subtarget=alvo; c.name="Meia rotação"
            c.mix_mode='REPLACE'; c.owner_space='LOCAL'; c.target_space='LOCAL'; c.influence=0.5
        # torção: metade da torção do braço volta perto do ombro; metade da do punho vai ao antebraço
        c=P[f"BracoTorcao.{s}"].constraints.new('COPY_ROTATION'); c.target=arm; c.subtarget=f"Braco.{s}"
        c.use_x=False; c.use_z=False; c.invert_y=True; c.mix_mode='ADD'; c.owner_space='LOCAL'; c.target_space='LOCAL'; c.influence=0.5
        c=P[f"AntebracoTorcao.{s}"].constraints.new('COPY_ROTATION'); c.target=arm; c.subtarget=f"Mao.{s}"
        c.use_x=False; c.use_z=False; c.mix_mode='ADD'; c.owner_space='LOCAL'; c.target_space='LOCAL'; c.influence=0.5
        # dedos: CTRL + empunhadura (girar CTRL_Empunhadura em X fecha a mão)
        for d in ["Polegar1","Polegar2"]+[f"Dedo{i}_{k}" for i in (1,2,3) for k in (1,2)]:
            c=P[f"{d}.{s}"].constraints.new('COPY_ROTATION'); c.target=arm; c.subtarget=f"CTRL_{d}.{s}"; c.owner_space='LOCAL'; c.target_space='LOCAL'; c.mix_mode='ADD'
            t=P[f"{d}.{s}"].constraints.new('TRANSFORM'); t.target=arm; t.subtarget=f"CTRL_Empunhadura.{s}"; t.name="Empunhadura"
            t.map_from='ROTATION'; t.map_to='ROTATION'; t.owner_space='LOCAL'; t.target_space='LOCAL'; t.mix_mode_rot='ADD'
            t.from_min_x_rot=R(-90); t.from_max_x_rot=R(37.5); t.map_to_x_from='X'
            k=0.5 if d.startswith("Polegar") else 1.0
            t.to_min_x_rot=R(-60*k); t.to_max_x_rot=R(25*k)    # +X fecha (aperta o punho), -X abre; 0 → 0
        ct(f"Arma.{s}",f"CTRL_Arma.{s}")
        # pernas
        ikc=P[f"MCH_IK_Canela.{s}"].constraints.new('IK'); ikc.target=arm; ikc.subtarget=f"MCH_Tornozelo.{s}"; ikc.use_tail=True
        ikc.pole_target=arm; ikc.pole_subtarget=f"CTRL_Polo_Perna.{s}"; ikc.chain_count=2; ikc.pole_angle=polos[f"MCH_IK_Canela.{s}"]
        # rolar o pé: rotação X do CTRL_RolarPe → calcanhar (negativo), bola (0..40°), ponta (40..90°)
        for mch,a0,a1,b0,b1 in ((f"MCH_Calcanhar.{s}",-60,0,-60,0),(f"MCH_Bola.{s}",0,40,0,40),(f"MCH_PontaPe.{s}",40,100,0,60)):
            t=P[mch].constraints.new('TRANSFORM'); t.target=arm; t.subtarget=f"CTRL_RolarPe.{s}"; t.name="Rolar pé"
            t.map_from='ROTATION'; t.map_to='ROTATION'; t.owner_space='LOCAL'; t.target_space='LOCAL'
            t.from_min_x_rot=R(a0); t.from_max_x_rot=R(a1); t.map_to_x_from='X'; t.to_min_x_rot=R(b0); t.to_max_x_rot=R(b1)
        for dn,fk,mch in (("Coxa","FK_Coxa","MCH_IK_Coxa"),("Canela","FK_Canela","MCH_IK_Canela"),("Pe","FK_Pe","MCH_Tornozelo"),("DedosPe","FK_DedosPe","MCH_DedosIK")):
            ct(f"{dn}.{s}",f"{fk}.{s}",nome="FK")
            ct(f"{dn}.{s}",f"{mch}.{s}",prop=f"ik_perna_{s}",nome="IK")
    for nome in ("AbaFrente","AbaTras"):
        for k in (1,2,3): ct(f"{nome}_{k}",f"CTRL_{nome}_{k}")
    # calibra o ângulo do pólo: escolhe o que deixa a cadeia IK exatamente na pose de repouso
    import itertools
    for s in "LR":
        for cad,base in ((f"MCH_IK_Antebraco.{s}",f"MCH_IK_Braco.{s}"),(f"MCH_IK_Canela.{s}",f"MCH_IK_Coxa.{s}")):
            ikc=[c for c in P[cad].constraints if c.type=='IK'][0]
            a0=ikc.pole_angle; melhor=None
            for a in (a0,-a0,a0+math.pi,-a0+math.pi,a0-math.pi,-a0-math.pi):
                ikc.pole_angle=math.atan2(math.sin(a),math.cos(a)); bpy.context.view_layer.update()
                e=sum((P[b].matrix.to_3x3()-P[b].bone.matrix_local.to_3x3()).median_scale if False else 0 for b in ())
                q=(P[base].matrix.to_3x3()@P[base].bone.matrix_local.to_3x3().inverted()).to_quaternion().angle
                q2=(P[cad].matrix.to_3x3()@P[cad].bone.matrix_local.to_3x3().inverted()).to_quaternion().angle
                if melhor is None or q+q2<melhor[0]: melhor=(q+q2,ikc.pole_angle)
            ikc.pole_angle=melhor[1]
            print("polo",cad,round(math.degrees(melhor[1]),1),"erro",round(math.degrees(melhor[0]),2))
    finalizar_controles(arm)
    bpy.ops.object.mode_set(mode='OBJECT')
    arm["rig_versao"]="pantera_v1"
    bpy.ops.wm.save_as_mainfile(filepath=arquivo_saida)
    return arm

if __name__=="__main__":
    construir("/home/claude/rig/pantera/pantera_rig_etapa1.blend")
    print("RIG OK")
