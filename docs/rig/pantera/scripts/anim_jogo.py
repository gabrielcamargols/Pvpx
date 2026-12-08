"""Animações de jogo da Pantera (no lugar, sem root motion; o jogo move o lutador).
O jogo amostra cada uma pelo tempo da ação (acao_t), então os tempos-chave batem com o código."""
import bpy, sys, math
from mathutils import Vector, Quaternion
sys.path.insert(0,"/home/claude/rig")
from poses import girar, mover, zerar
from anim import nova_acao, pernas_ik, suave, FPS
def q(a,g): return Quaternion(Vector(a),math.radians(g))
def emp(arm,s,g): arm.pose.bones[f"CTRL_Empunhadura.{s}"].rotation_quaternion=q((1,0,0),g); bpy.context.view_layer.update()
def base_guarda(arm, resp=0.0, pes=True):
    mover(arm,"CTRL_Torso",(0,0,-0.035+0.004*resp)); girar(arm,"CTRL_Torso",'Y',9)
    girar(arm,"CTRL_Torso",'Z',-12)                      # ombro da espada um pouco à frente
    girar(arm,"CTRL_Peito",'Y',-2+1.5*resp); girar(arm,"CTRL_Cabeca",'Z',10); girar(arm,"CTRL_Cabeca",'Y',-6)
    if pes:
        mover(arm,"CTRL_IK_Pe.L",(0.05,0.015,0)); mover(arm,"CTRL_IK_Pe.R",(-0.05,-0.025,0))
        girar(arm,"CTRL_IK_Pe.L",'Z',-10); girar(arm,"CTRL_IK_Pe.R",'Z',-20)
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',-8)
def braco_espada(arm, ab=18, fl=35, cot=60, mao=None, tor=0, clav=0, elev=35):
    """elev = ângulo da lâmina acima da horizontal à frente (≈ fl + cot + mao)."""
    if mao is None:
        # o punho só desvia ±35° (desvio radial/ulnar, a palma fica para dentro); o resto vem do cotovelo
        mao=max(-35,min(35,elev-fl-cot)); cot=max(0,min(150,elev-fl-mao))
    girar(arm,"CTRL_Clavicula.R",'abd',clav)
    girar(arm,"FK_Braco.R",'abd',ab); girar(arm,"FK_Braco.R",'flexY',fl)
    girar(arm,"FK_Antebraco.R",'flexY',cot); girar(arm,"FK_Mao.R",'flexY',mao)   # tudo no plano sagital: elev = fl+cot+mao
    if tor: girar(arm,"FK_Mao.R",'torc',tor)
    emp(arm,"R",30)
def braco_livre(arm, fl=35, cot=85, ab=8):
    girar(arm,"FK_Braco.L",'abd',ab); girar(arm,"FK_Braco.L",'flexY',fl); girar(arm,"FK_Antebraco.L",'flex',cot); emp(arm,"L",25)
def guarda(arm,t,f):
    r=math.sin(2*math.pi*t)
    base_guarda(arm,r); braco_espada(arm,ab=18+2*r,elev=55+3*r); braco_livre(arm)
def corrida_guarda(arm,t,f):
    ph=2*math.pi*t
    mover(arm,"CTRL_Torso",(0.02,0,-0.04+0.02*abs(math.sin(ph)))); girar(arm,"CTRL_Torso",'Y',17)
    girar(arm,"CTRL_Quadril",'Z',9*math.sin(ph)); girar(arm,"CTRL_Coluna2",'Z',-5*math.sin(ph)); girar(arm,"CTRL_Peito",'Z',-4*math.sin(ph))
    girar(arm,"CTRL_Cabeca",'Y',-12)
    pernas_ik(arm,t,0.32,0.085,rolar_max=38,base_x=0.03)
    braco_espada(arm,ab=20,fl=25+6*math.sin(ph),cot=60,elev=45)
    girar(arm,"FK_Braco.L",'abd',8); girar(arm,"FK_Braco.L",'flexY',35*math.sin(ph+math.pi)+10); girar(arm,"FK_Antebraco.L",'flex',85); emp(arm,"L",25)
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',-15)
def espada(arm,t,f):
    # tempo real 0,4 s: 0→0,14 s ergue (35%), 0,14→0,30 s golpe diagonal (75%), depois segue
    T=t*0.4
    k=suave(T/0.14); k2=suave((T-0.14)/0.16)
    base_guarda(arm)
    for n,w in (("CTRL_Coluna1",10),("CTRL_Coluna2",12),("CTRL_Peito",10)): girar(arm,n,"Z",(-15*k+25*k2)*w/12)
    mover(arm,"CTRL_Torso",(0.03*k2,0,-0.02*k2))
    braco_espada(arm, ab=18+60*k-50*k2, fl=35+60*k-80*k2, cot=60+10*k-70*k2, elev=35+125*k-185*k2, clav=15*k)
    braco_livre(arm, fl=35-25*k2, cot=85)
def cabo(arm,t,f):
    T=t*0.3; k=suave(T/0.1); k2=suave((T-0.1)/0.15)
    base_guarda(arm)
    girar(arm,"CTRL_Peito",'Z',-14*k2); mover(arm,"CTRL_Torso",(0.025*k2,0,0))
    braco_espada(arm, ab=18-10*k2, fl=35+5*k+45*k2, cot=60+30*k-80*k2, elev=35+85*k)   # lâmina para cima/trás: o cabo bate à frente
    braco_livre(arm, fl=35+10*k2)
def investida(arm,t,f):
    base_guarda(arm, pes=False)
    girar(arm,"CTRL_Torso",'Y',18); mover(arm,"CTRL_Torso",(0.02,0,-0.05))
    mover(arm,"CTRL_IK_Pe.L",(0.1,0.02,0)); mover(arm,"CTRL_IK_Pe.R",(-0.12,-0.03,0.02))
    arm.pose.bones["CTRL_RolarPe.R"].rotation_quaternion=q((1,0,0),40); bpy.context.view_layer.update()
    braco_espada(arm, ab=10, fl=75, cot=0, elev=0)
    braco_livre(arm, fl=-25, cot=40, ab=15)
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',-30)
def investida_recupera(arm,t,f):
    k=suave(t)
    base_guarda(arm)
    girar(arm,"CTRL_Torso",'Y',25*(1-k)); mover(arm,"CTRL_Torso",(0.02*(1-k),0,-0.07*(1-k)))
    braco_espada(arm, ab=18-8*(1-k), fl=35+30*(1-k), cot=60-50*(1-k), elev=35-75*(1-k))   # espada cravada à frente, recolhendo
    braco_livre(arm)
def esquiva(lado):
    def f(arm,t,fr):
        a=math.sin(math.pi*t)
        base_guarda(arm, pes=False)
        mover(arm,"CTRL_Torso",(0,0.02*lado*a,-0.05*a)); girar(arm,"CTRL_Torso",'X',-22*a*lado)
        girar(arm,"CTRL_Coluna2",'X',-10*a*lado); girar(arm,"CTRL_Cabeca",'X',15*a*lado)
        for s,sy in (("L",1),("R",-1)):
            mover(arm,f"CTRL_IK_Pe.{s}",(0, 0.04*sy*a, 0.05*a if (sy==-lado) else 0.0))
        braco_espada(arm, ab=18+25*a, elev=35); braco_livre(arm, ab=8+30*a)
    return f
def ult_carga(arm,t,f):
    g=suave(t)
    base_guarda(arm)
    girar(arm,"CTRL_Torso",'Y',-8*g); girar(arm,"CTRL_Peito",'Y',-10*g); girar(arm,"CTRL_Coluna2",'Z',15*g)
    mover(arm,"CTRL_Torso",(-0.02*g,0,-0.04*g))
    braco_espada(arm, ab=18+75*g, fl=35+110*g, cot=60-10*g, elev=35+165*g, clav=20*g)
    braco_livre(arm, fl=35+70*g, cot=85-20*g)
def ult_golpe(arm,t,f):
    k=suave(min(1,t/0.3)); r=suave((t-0.3)/0.7)
    base_guarda(arm)
    girar(arm,"CTRL_Torso",'Y',-8+35*k-15*r); girar(arm,"CTRL_Coluna2",'Z',15-30*k)
    mover(arm,"CTRL_Torso",(-0.02+0.06*k,0,-0.04-0.06*k+0.04*r))
    braco_espada(arm, ab=93-70*k, fl=145-140*k+30*r, cot=50-50*k+30*r, elev=200-230*k+60*r, clav=20-20*k)
    braco_livre(arm, fl=105-90*k, cot=65)
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',-30)
def atordoado(arm,t,f):
    a=math.sin(2*math.pi*t); b=math.sin(4*math.pi*t)
    mover(arm,"CTRL_Torso",(0,0,-0.05)); girar(arm,"CTRL_Torso",'X',8*a); girar(arm,"CTRL_Torso",'Y',12)
    girar(arm,"CTRL_Cabeca",'X',-15*a); girar(arm,"CTRL_Cabeca",'Y',10+5*b)
    for s,sy in (("L",1),("R",-1)): mover(arm,f"CTRL_IK_Pe.{s}",(0,0.03*sy,0))
    braco_espada(arm, ab=10, fl=5, cot=15, elev=-55); braco_livre(arm, fl=5, cot=25)
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',25); girar(arm,f"CTRL_Orelha2.{s}",'Y',20)
def dano(arm,t,f):
    a=math.sin(math.pi*min(1,t*1.4))*(1-suave(t))
    base_guarda(arm)
    girar(arm,"CTRL_Torso",'Y',-14*a); girar(arm,"CTRL_Peito",'Y',-10*a); girar(arm,"CTRL_Cabeca",'Y',-18*a)
    mover(arm,"CTRL_Torso",(-0.03*a,0,0))
    braco_espada(arm, ab=18+20*a, fl=35-20*a, cot=60, elev=35+20*a); braco_livre(arm, fl=35-30*a, ab=8+20*a)
def morte(arm,t,f):
    k=suave(min(1,t/0.6)); r=suave((t-0.6)/0.4)
    mover(arm,"CTRL_Torso",(-0.12*k,0,-0.36*k)); girar(arm,"CTRL_Torso",'Y',-70*k-15*r)
    girar(arm,"CTRL_Cabeca",'Y',-20*k); girar(arm,"CTRL_Cabeca",'Z',25*r)
    for s,sy in (("L",1),("R",-1)):
        mover(arm,f"CTRL_IK_Pe.{s}",(0.06*k,0.05*sy*k,0.02*k)); girar(arm,f"FK_Braco.{s}",'abd',45*k); girar(arm,f"FK_Antebraco.{s}",'flex',20)
    for s in "LR": girar(arm,f"CTRL_Orelha1.{s}",'Y',20)
ACOES_JOGO=[("Guarda",60,guarda,True),("Corrida_Guarda",20,corrida_guarda,True),("Golpe_Espada",12,espada,False),("Golpe_Cabo",9,cabo,False),
    ("Investida_Pose",1,investida,False),("Investida_Recupera",12,investida_recupera,False),("Esquiva_Direita",9,esquiva(-1),False),("Esquiva_Esquerda",9,esquiva(1),False),
    ("Ultimate_Carga",15,ult_carga,False),("Ultimate_Golpe",12,ult_golpe,False),("Atordoado",40,atordoado,True),("Dano",8,dano,False),("Morte",30,morte,False)]
if __name__=="__main__":
    bpy.ops.wm.open_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_animado.blend")
    arm=bpy.data.objects["Pantera_Rig"]
    for nome,qd,fn,ciclo in ACOES_JOGO:
        if nome in bpy.data.actions: bpy.data.actions.remove(bpy.data.actions[nome])
        nova_acao(arm,nome,qd,fn,passo=1,ciclo=ciclo); print("acao",nome)
    arm.animation_data.action=bpy.data.actions["Guarda"]; zerar(arm)
    bpy.ops.wm.save_as_mainfile(filepath="/home/claude/rig/pantera/pantera_rig_animado.blend")
    print("OK JOGO")
