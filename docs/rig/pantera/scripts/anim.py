"""Animações de teste da Pantera (procedurais, chaves nos controles). Linguagem corporal felina:
centro de massa baixo, passos leves e silenciosos, coluna que ondula, cabeça estável e à frente."""
import bpy, sys, math
from mathutils import Vector, Quaternion
sys.path.insert(0,"/home/claude/rig")
from poses import girar, mover, zerar
import rosto
FPS=30
def sn(x): return math.sin(x)
def suave(t): t=max(0,min(1,t)); return t*t*(3-2*t)
def ctrls(arm): return [pb for pb in arm.pose.bones if pb.name.startswith(("CTRL_","FK_"))]
def chave(arm, f):
    for pb in ctrls(arm):
        pb.keyframe_insert("location", frame=f); pb.keyframe_insert("rotation_quaternion", frame=f)
    pp=arm.pose.bones["CTRL_Propriedades"]
    for k in ("ik_braco_L","ik_braco_R","ik_perna_L","ik_perna_R"): pp.keyframe_insert(f'["{k}"]', frame=f)
def nova_acao(arm, nome, quadros, funcao, passo=2, ciclo=False):
    act=bpy.data.actions.new(nome); act.use_fake_user=True
    arm.animation_data_create(); arm.animation_data.action=act
    fs=list(range(0,quadros+1,passo))
    if fs[-1]!=quadros: fs.append(quadros)
    for f in fs:
        zerar(arm)
        pp=arm.pose.bones["CTRL_Propriedades"]
        for k,v in (("ik_braco_L",0.0),("ik_braco_R",0.0),("ik_perna_L",1.0),("ik_perna_R",1.0)): pp[k]=v
        bpy.context.view_layer.update()
        funcao(arm, (f % quadros)/quadros if ciclo else f/quadros, f)
        chave(arm, f)
    act.frame_range=(0,quadros); act["ciclo"]=ciclo
    # slot (Blender 4.4+): exportador usa o nome da ação
    return act
def pernas_ik(arm, fase, passada, altura, rolar_max=28, base_x=0.0, sep=0.0):
    """Passo: fase 0 = contato do pé esquerdo à frente. Pé no chão de 0 a 0,5 (desliza para trás), no ar de 0,5 a 1."""
    for s,off in (("L",0.0),("R",0.5)):
        t=(fase+off)%1.0
        if t<0.5:   # apoio: da frente para trás
            u=t/0.5; x=passada*(0.5-u); z=0.0
            rol=-14*(1-suave(u/0.15)) if u<0.15 else (rolar_max*suave((u-0.7)/0.3) if u>0.7 else 0.0)
        else:       # balanço: de trás para a frente, levantando
            u=(t-0.5)/0.5; x=passada*(-0.5+suave(u)); z=altura*math.sin(math.pi*u)
            rol=rolar_max*(1-suave(u/0.3))*0.6 - 10*suave((u-0.7)/0.3)
        sy=1 if s=="L" else -1
        mover(arm,f"CTRL_IK_Pe.{s}",(x+base_x,sep*sy,z))
        arm.pose.bones[f"CTRL_RolarPe.{s}"].rotation_quaternion=Quaternion((1,0,0),math.radians(rol))
        bpy.context.view_layer.update()
def bracos_balanco(arm, fase, amp, cot):
    for s,off in (("L",0.5),("R",0.0)):
        a=math.sin(2*math.pi*(fase+off))
        girar(arm,f"FK_Braco.{s}",'abd',6)
        girar(arm,f"FK_Braco.{s}",'flexY',amp*a+8)
        girar(arm,f"FK_Antebraco.{s}",'flex',cot+8*max(0,a))
        arm.pose.bones[f"CTRL_Empunhadura.{s}"].rotation_quaternion=Quaternion((1,0,0),math.radians(15)); bpy.context.view_layer.update()
# ------------------------------------------------------------------ ciclos
def neutra(arm,t,f):
    r=math.sin(2*math.pi*t)
    mover(arm,"CTRL_Torso",(0,0,-0.012+0.003*r))
    girar(arm,"CTRL_Torso",'Y',4)            # leve inclinação à frente, prontidão
    girar(arm,"CTRL_Peito",'Y',-2+1.5*r)      # respiração
    girar(arm,"CTRL_Cabeca",'Y',-3)
    for s in "LR":
        girar(arm,f"CTRL_Clavicula.{s}",'abd',1.5*r)
        girar(arm,f"FK_Braco.{s}",'abd',8); girar(arm,f"FK_Antebraco.{s}",'flex',18)
        arm.pose.bones[f"CTRL_Empunhadura.{s}"].rotation_quaternion=Quaternion((1,0,0),math.radians(20)); bpy.context.view_layer.update()
    for s,sy in (("L",1),("R",-1)): mover(arm,f"CTRL_IK_Pe.{s}",(0.01,0.012*sy,0))
    # piscar perto do fim
    if 0.78<t<0.86:
        for s in "LR": arm.pose.bones[f"CTRL_Piscar.{s}"].location=(0,-0.02*math.sin(math.pi*(t-0.78)/0.08),0)
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',3*math.sin(2*math.pi*t*2))
def caminhada(arm,t,f):
    ph=2*math.pi*t
    mover(arm,"CTRL_Torso",(0,0,-0.02+0.008*math.cos(2*ph)))     # baixo nos contatos
    girar(arm,"CTRL_Torso",'Y',8)                                   # felino: corpo à frente
    girar(arm,"CTRL_Quadril",'Z',7*math.sin(ph)); girar(arm,"CTRL_Quadril",'X',3*math.cos(ph))
    girar(arm,"CTRL_Coluna1",'Z',-3*math.sin(ph)); girar(arm,"CTRL_Coluna2",'Z',-3*math.sin(ph))
    girar(arm,"CTRL_Peito",'Z',-4*math.sin(ph)); girar(arm,"CTRL_Peito",'X',-1.5*math.cos(ph))
    girar(arm,"CTRL_Pescoco",'Z',2*math.sin(ph)); girar(arm,"CTRL_Cabeca",'Y',-6)   # cabeça estável
    pernas_ik(arm,t,0.22,0.045)
    bracos_balanco(arm,t,18,22)
def corrida(arm,t,f):
    ph=2*math.pi*t
    mover(arm,"CTRL_Torso",(0.02,0,-0.035+0.022*abs(math.sin(ph))))   # fase aérea
    girar(arm,"CTRL_Torso",'Y',18)
    girar(arm,"CTRL_Quadril",'Z',10*math.sin(ph))
    girar(arm,"CTRL_Coluna1",'Y',4+3*math.cos(2*ph)); girar(arm,"CTRL_Coluna2",'Z',-5*math.sin(ph))
    girar(arm,"CTRL_Peito",'Z',-6*math.sin(ph))
    girar(arm,"CTRL_Cabeca",'Y',-14)
    pernas_ik(arm,t,0.34,0.09,rolar_max=40,base_x=0.03)
    bracos_balanco(arm,t,38,85)
def agachamento(arm,t,f):
    a=math.sin(math.pi*t)
    mover(arm,"CTRL_Torso",(-0.025*a,0,-0.17*a)); girar(arm,"CTRL_Torso",'Y',22*a)
    girar(arm,"CTRL_Coluna2",'Y',8*a); girar(arm,"CTRL_Cabeca",'Y',-24*a)
    for s,sy in (("L",1),("R",-1)):
        mover(arm,f"CTRL_IK_Pe.{s}",(0.0,0.02*sy*a,0)); mover(arm,f"CTRL_Polo_Perna.{s}",(0,0.05*sy*a,0))
        girar(arm,f"FK_Braco.{s}",'flexY',45*a); girar(arm,f"FK_Antebraco.{s}",'flex',30*a)
def salto(arm,t,f):
    # 0-.25 antecipa | .25-.35 impulso | .35-.7 voo encolhido | .7-.8 aterrissa | .8-1 recupera
    if t<0.25: d=-0.14*suave(t/0.25); inc=22*suave(t/0.25); voo=0
    elif t<0.35: u=(t-0.25)/0.1; d=-0.14+0.2*u; inc=22-30*u; voo=0
    elif t<0.7: u=(t-0.35)/0.35; d=0.06+0.12*math.sin(math.pi*u); inc=-8+16*u; voo=math.sin(math.pi*u)
    elif t<0.8: u=(t-0.7)/0.1; d=0.06-0.22*u; inc=8+20*u; voo=0
    else: u=(t-0.8)/0.2; d=-0.16*(1-suave(u)); inc=28*(1-suave(u)); voo=0
    mover(arm,"CTRL_Torso",(0,0,d)); girar(arm,"CTRL_Torso",'Y',inc); girar(arm,"CTRL_Cabeca",'Y',-inc*0.8)
    ar=max(0,d)
    for s,sy in (("L",1),("R",-1)):
        mover(arm,f"CTRL_IK_Pe.{s}",(0.03*voo,0,ar*0.85+0.05*voo))
        arm.pose.bones[f"CTRL_RolarPe.{s}"].rotation_quaternion=Quaternion((1,0,0),math.radians(35 if 0.3<t<0.4 else (-10*voo)))
        girar(arm,f"FK_Braco.{s}",'flexY',-30 if t<0.3 else 70*voo+10)
        girar(arm,f"FK_Antebraco.{s}",'flex',30+40*voo)
    bpy.context.view_layer.update()
def torcao(arm,t,f):
    a=math.sin(2*math.pi*t)
    for n,g in (("CTRL_Coluna1",14),("CTRL_Coluna2",14),("CTRL_Peito",12),("CTRL_Pescoco",-10)): girar(arm,n,'Z',g*a)
    for s in "LR": girar(arm,f"FK_Braco.{s}",'abd',10); girar(arm,f"FK_Antebraco.{s}",'flex',60)
def cabeca(arm,t,f):
    a=math.sin(2*math.pi*t); b=math.sin(4*math.pi*t)
    girar(arm,"CTRL_Pescoco",'Z',22*a); girar(arm,"CTRL_Cabeca",'Z',22*a); girar(arm,"CTRL_Cabeca",'Y',-14*b); girar(arm,"CTRL_Cabeca",'X',10*b)
    arm.pose.bones["CTRL_Olhar"].location=(0,0.15*a,0.05*b); bpy.context.view_layer.update()
def flexao_bracos(arm,t,f):
    a=math.sin(math.pi*t)
    for s in "LR":
        girar(arm,f"CTRL_Clavicula.{s}",'abd',15*a); girar(arm,f"FK_Braco.{s}",'abd',85*a if s=="L" else 0)
        girar(arm,f"FK_Braco.{s}",'flexY',0 if s=="L" else 100*a)
        girar(arm,f"FK_Antebraco.{s}",'flex',130*a); girar(arm,f"FK_Mao.{s}",'torc',60*a); girar(arm,f"FK_Mao.{s}",'flex',-40*a)
def flexao_pernas(arm,t,f):
    a=math.sin(math.pi*t)
    pp=arm.pose.bones["CTRL_Propriedades"]; pp["ik_perna_L"]=0.0; pp["ik_perna_R"]=0.0; bpy.context.view_layer.update()
    girar(arm,"FK_Coxa.L",'flexY',95*a); girar(arm,"FK_Canela.L",'flex',-125*a); girar(arm,"FK_Pe.L",'flex',25*a)
    girar(arm,"FK_Coxa.R",'abd',40*a); girar(arm,"FK_Coxa.R",'flexY',-25*a); girar(arm,"FK_Canela.R",'flex',-40*a)
def empunhadura(arm,t,f):
    a=math.sin(math.pi*t)
    for s in "LR":
        girar(arm,f"FK_Antebraco.{s}",'flex',70)
        arm.pose.bones[f"CTRL_Empunhadura.{s}"].rotation_quaternion=Quaternion((1,0,0),math.radians(-80+115*a)); bpy.context.view_layer.update()
        girar(arm,f"FK_Mao.{s}",'torc',40*math.sin(2*math.pi*t))
def ataque_espada(arm,t,f):
    # guarda → arma (antecipação) → golpe diagonal → acompanhamento → guarda
    if t<0.3: k=suave(t/0.3); g=-1*k
    elif t<0.45: k=suave((t-0.3)/0.15); g=-1+2*k
    else: k=suave((t-0.45)/0.55); g=1-k
    mover(arm,"CTRL_Torso",(0.03*max(0,g),0,-0.04-0.02*abs(g)))
    girar(arm,"CTRL_Torso",'Y',10+8*max(0,g))
    for n,w in (("CTRL_Coluna1",12),("CTRL_Coluna2",14),("CTRL_Peito",12)): girar(arm,n,'Z',-w*g)
    girar(arm,"CTRL_Cabeca",'Z',20*g)
    girar(arm,"CTRL_Clavicula.R",'abd',10+15*max(0,-g))
    girar(arm,"FK_Braco.R",'abd',30+60*max(0,-g)); girar(arm,"FK_Braco.R",'flexY',40+55*max(0,g))
    girar(arm,"FK_Antebraco.R",'flex',75-50*max(0,g)); girar(arm,"FK_Mao.R",'flex',-35*g)
    girar(arm,"FK_Braco.L",'flexY',30-30*g); girar(arm,"FK_Antebraco.L",'flex',70)
    for s,sy,x in (("L",1,0.08),("R",-1,-0.08)): mover(arm,f"CTRL_IK_Pe.{s}",(x,0.03*sy,0))
    arm.pose.bones["CTRL_Empunhadura.R"].rotation_quaternion=Quaternion((1,0,0),math.radians(30)); bpy.context.view_layer.update()
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',-20)
def investida(arm,t,f):
    if t<0.25: k=suave(t/0.25); a=-k; av=0
    elif t<0.5: k=suave((t-0.25)/0.25); a=-1+2*k; av=k
    else: k=suave((t-0.5)/0.5); a=1-k; av=1-k
    mover(arm,"CTRL_Raiz",(0.25*av,0,0))
    mover(arm,"CTRL_Torso",(0.0,0,-0.06-0.04*abs(a))); girar(arm,"CTRL_Torso",'Y',15+20*max(0,a)-8*max(0,-a))
    girar(arm,"CTRL_Coluna2",'Y',8*max(0,a)); girar(arm,"CTRL_Cabeca",'Y',-25*max(0,a))
    girar(arm,"FK_Braco.R",'flexY',30+60*max(0,a)); girar(arm,"FK_Antebraco.R",'flex',60-45*max(0,a))
    girar(arm,"FK_Braco.L",'flexY',-30*max(0,a)); girar(arm,"FK_Antebraco.L",'flex',50)
    for s,sy,x in (("L",1,0.12),("R",-1,-0.12)): mover(arm,f"CTRL_IK_Pe.{s}",(x*max(0,a)+0.25*av - (0.25*av),0.03*sy,0))
    arm.pose.bones["CTRL_Empunhadura.R"].rotation_quaternion=Quaternion((1,0,0),math.radians(30)); bpy.context.view_layer.update()
def esquiva(arm,t,f):
    a=math.sin(math.pi*t)
    mover(arm,"CTRL_Raiz",(0,-0.22*suave(t),0))
    mover(arm,"CTRL_Torso",(0,0.03*a,-0.12*a)); girar(arm,"CTRL_Torso",'X',-20*a)
    girar(arm,"CTRL_Coluna2",'X',-12*a); girar(arm,"CTRL_Cabeca",'X',18*a)
    for s,sy in (("L",1),("R",-1)):
        mover(arm,f"CTRL_IK_Pe.{s}",(0,0.05*sy*a,0.03*a if s=="L" else 0))
        girar(arm,f"FK_Braco.{s}",'abd',35*a); girar(arm,f"FK_Antebraco.{s}",'flex',60*a)
def pose_extrema(arm,t,f):
    a=suave(min(1,t*2)) if t<0.5 else 1-suave((t-0.5)*2)*0.0
    mover(arm,"CTRL_Torso",(0.05*a,0,-0.2*a)); girar(arm,"CTRL_Torso",'Y',35*a); girar(arm,"CTRL_Torso",'Z',25*a)
    for n,g in (("CTRL_Coluna1",-15),("CTRL_Coluna2",-15),("CTRL_Peito",-12)): girar(arm,n,'Z',g*a)
    girar(arm,"CTRL_Cabeca",'Y',-30*a); girar(arm,"CTRL_Cabeca",'Z',25*a)
    mover(arm,"CTRL_IK_Pe.L",(0.2*a,0.06*a,0)); mover(arm,"CTRL_IK_Pe.R",(-0.2*a,-0.05*a,0))
    arm.pose.bones["CTRL_RolarPe.R"].rotation_quaternion=Quaternion((1,0,0),math.radians(45*a)); bpy.context.view_layer.update()
    girar(arm,"CTRL_Clavicula.R",'abd',20*a); girar(arm,"FK_Braco.R",'abd',110*a); girar(arm,"FK_Braco.R",'flexY',30*a); girar(arm,"FK_Antebraco.R",'flex',40*a)
    girar(arm,"FK_Braco.L",'flexY',80*a); girar(arm,"FK_Antebraco.L",'flex',110*a)
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',-30*a)
def expressao(nome):
    def f(arm,t,fr):
        rosto.arm=arm; rosto.P=arm.pose.bones
        for k,v in rosto.EXPR[nome].items():
            pass
        estado={}
        # aplica a expressão sem zerar o corpo
        for k,v in rosto.EXPR[nome].items():
            if k=="_olhar": arm.pose.bones["CTRL_Olhar"].location=Vector(v); continue
            for s in (("L","R") if "*" in k else ("",)):
                n=k.replace("*",s); pb=arm.pose.bones[n]
                if v[0]=="loc": pb.location=Vector(v[1])
                elif v[0]=="rotx": pb.rotation_quaternion=Quaternion((1,0,0),math.radians(v[1]))
                elif v[0]=="rot":
                    e=Vector(v[1]); e=-e if (s=="R" and n.startswith("CTRL_Sobrancelha")) else e
                    pb.rotation_quaternion=Quaternion(e,math.radians(v[2]))
                    if v[3]: pb.location=pb.bone.matrix_local.to_3x3().inverted()@Vector(v[3])
        bpy.context.view_layer.update()
    return f
def piscar(arm,t,f):
    a=math.sin(math.pi*t)
    for s in "LR": arm.pose.bones[f"CTRL_Piscar.{s}"].location=(0,-0.02*a,0)
    bpy.context.view_layer.update()
ACOES=[("Neutra",60,neutra,True),("Caminhada",32,caminhada,True),("Corrida",20,corrida,True),("Agachamento",40,agachamento,False),
       ("Salto",44,salto,False),("Torcao_Tronco",48,torcao,True),("Cabeca",60,cabeca,True),("Flexao_Bracos",40,flexao_bracos,False),
       ("Flexao_Pernas",40,flexao_pernas,False),("Empunhadura",30,empunhadura,False),("Ataque_Espada",28,ataque_espada,False),
       ("Investida",30,investida,False),("Esquiva",20,esquiva,False),("Pose_Extrema",30,pose_extrema,False),
       ("Expr_Neutra",2,expressao("neutra"),False),("Expr_Combate",2,expressao("combate"),False),("Expr_Impacto",2,expressao("impacto"),False),
       ("Expr_Esforco",2,expressao("esforco"),False),("Piscar",6,piscar,False)]
if __name__=="__main__":
    bpy.ops.wm.open_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_montado.blend")
    arm=bpy.data.objects["Pantera_Rig"]
    bpy.context.scene.render.fps=FPS
    for nome,q,fn,ciclo in ACOES:
        nova_acao(arm,nome,q,fn,passo=1 if q<=6 else 2,ciclo=ciclo)
        print("acao",nome)
    arm.animation_data.action=bpy.data.actions["Neutra"]
    zerar(arm)
    bpy.ops.wm.save_as_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_animado.blend")
    print("ANIM OK")
