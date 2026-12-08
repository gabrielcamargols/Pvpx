"""Poses de teste da Pantera, definidas no espaço do mundo (independe do roll dos ossos).
Cada passo: (osso, eixo, graus) gira no mundo em torno da cabeça do osso; ('loc', osso, vetor) move.
Os eixos de flexão são calculados pela direção do osso: 'flex' = dobra para a frente, 'abd' = afasta do corpo,
'torc' = torção em torno do próprio osso."""
import bpy, math
from mathutils import Vector, Matrix, Quaternion
FRENTE=Vector((1,0,0)); CIMA=Vector((0,0,1))
def espelhar_eixo(v): return Vector((-v.x, v.y, -v.z))
def eixo(pb, tipo, lado=1):
    d=(pb.tail-pb.head).normalized()
    if tipo=='flex': a=d.cross(FRENTE)      # dobra levando a ponta para a frente
    elif tipo=='flexY': a=Vector((0,-1,0))   # flexão pura no plano sagital (ombro/quadril)
    elif tipo=='abd': a=FRENTE*(-lado) if False else d.cross(Vector((0,lado,0))).cross(d).cross(d)  # afasta lateralmente
    elif tipo=='torc': a=d
    elif tipo in ('X','Y','Z'): a=Vector({'X':(1,0,0),'Y':(0,1,0),'Z':(0,0,1)}[tipo])
    else: a=Vector(tipo)
    if a.length<1e-6: a=Vector((0,1,0))
    return a.normalized()
def girar(arm, nome, tipo, graus):
    P=arm.pose.bones; pb=P[nome]
    lado=-1 if nome.endswith(".R") else 1
    if tipo=='abd':
        d=(pb.tail-pb.head).normalized(); a=FRENTE*lado    # gira em torno do eixo frente: afasta do corpo
        a=Vector((1,0,0)) if lado==1 else Vector((-1,0,0))
    else:
        a=eixo(pb,tipo,lado)
    if tipo=='flexY' and lado==-1: a=Vector((0,-1,0))
    q=Quaternion(a, math.radians(graus))
    h=pb.head.copy()
    M=Matrix.Translation(h)@q.to_matrix().to_4x4()@Matrix.Translation(-h)
    pb.matrix = M@pb.matrix
    bpy.context.view_layer.update()
def mover(arm, nome, v):
    pb=arm.pose.bones[nome]; m=pb.matrix.copy(); m.translation+=Vector(v); pb.matrix=m; bpy.context.view_layer.update()
def zerar(arm):
    for pb in arm.pose.bones:
        pb.location=(0,0,0); pb.rotation_quaternion=(1,0,0,0); pb.rotation_euler=(0,0,0); pb.scale=(1,1,1)
    bpy.context.view_layer.update()
def ambos(passos):
    """Passos com '*' no nome valem para os dois lados (R espelhado)."""
    out=[]
    for p in passos:
        if '*' in p[1]:
            for s in "LR":
                q=list(p); q[1]=p[1].replace('*',s)
                if p[0]=='loc' and s=='R': q[2]=(p[2][0],-p[2][1],p[2][2])
                if p[0]=='rot' and s=='R' and isinstance(p[2],tuple): q[2]=tuple(espelhar_eixo(Vector(p[2])))
                out.append(tuple(q))
        else: out.append(p)
    return out
def aplicar(arm, passos, props=None):
    zerar(arm)
    P=arm.pose.bones
    for k,v in (props or {}).items(): P["CTRL_Propriedades"][k]=v
    arm.update_tag(); bpy.context.view_layer.update()
    for p in ambos(passos):
        if p[0]=='rot': girar(arm, p[1], p[2], p[3])
        elif p[0]=='loc': mover(arm, p[1], p[2])
        elif p[0]=='rotL':  # rotação local direta (eixo local, graus)
            pb=P[p[1]]; pb.rotation_quaternion=Quaternion(Vector(p[2]), math.radians(p[3]))@pb.rotation_quaternion; bpy.context.view_layer.update()
FK={"ik_braco_L":0.0,"ik_braco_R":0.0,"ik_perna_L":0.0,"ik_perna_R":0.0}
IKP={"ik_braco_L":0.0,"ik_braco_R":0.0,"ik_perna_L":1.0,"ik_perna_R":1.0}
POSES={
 "neutra": ([],FK),
 "bracos_abertos": ([('rot','FK_Braco.*','abd',75)],FK),
 "bracos_frente": ([('rot','FK_Braco.*','flexY',90)],FK),
 "bracos_cima": ([('rot','CTRL_Clavicula.*','abd',20),('rot','FK_Braco.*','abd',140)],FK),
 "cotovelos": ([('rot','FK_Braco.*','flexY',25),('rot','FK_Antebraco.*','flex',115)],FK),
 "punhos_torcao": ([('rot','FK_Antebraco.*','flex',80),('rot','FK_Mao.*','torc',75),('rot','FK_Mao.*','flex',45)],FK),
 "maos_fechar_abrir": ([('rotL','CTRL_Empunhadura.L',(1,0,0),85),('rotL','CTRL_Empunhadura.R',(1,0,0),-70)],FK),
 "tronco_torcao": ([('rot','CTRL_Coluna1','Z',18),('rot','CTRL_Coluna2','Z',18),('rot','CTRL_Peito','Z',14)],FK),
 "tronco_frente": ([('rot','CTRL_Coluna1','Y',22),('rot','CTRL_Coluna2','Y',18),('rot','CTRL_Peito','Y',12)],FK),
 "tronco_lado": ([('rot','CTRL_Coluna1','X',-15),('rot','CTRL_Coluna2','X',-12),('rot','CTRL_Peito','X',-8)],FK),
 "cabeca": ([('rot','CTRL_Pescoco','Z',25),('rot','CTRL_Cabeca','Z',25),('rot','CTRL_Cabeca','X',15),('rot','CTRL_Cabeca','Y',-12)],FK),
 "pernas_flexao": ([('rot','FK_Coxa.L','flex',85),('rot','FK_Canela.L','flex',-110),('rot','FK_Coxa.R','flex',-35),('rot','FK_Canela.R','flex',-60)],FK),
 "perna_lado": ([('rot','FK_Coxa.L','abd',45),('rot','FK_Coxa.R','abd',20)],FK),
 "agachamento": ([('loc','CTRL_Torso',(-0.03,0,-0.16)),('rot','CTRL_Torso','Y',18),('rot','CTRL_Coluna2','Y',10),('rot','CTRL_Cabeca','Y',-20),('rot','FK_Braco.*','flex',50)],IKP),
}
