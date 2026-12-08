# Esqueleto de deformação da Pantera, medido nos cortes da malha (coordenadas do GLB; +X frente, +Y lado esquerdo, Z cima, 1 m de altura).
# (nome, cabeça, cauda, pai, eixo_z_desejado (para o roll), deforma)
from mathutils import Vector as V
def lado(nome, h, t, pai, z, deform=True):
    out=[]
    for s, sy in (("L",1),("R",-1)):
        hh=V((h[0],h[1]*sy,h[2])); tt=V((t[0],t[1]*sy,t[2]))
        zz=V((z[0],z[1]*sy,z[2])) if z else None
        out.append((f"{nome}.{s}", hh, tt, (f"{pai}.{s}" if pai and pai.endswith("*") is False and pai+".L" else pai), zz, deform))
    return out
OSSOS=[]
def B(n,h,t,p,z=None,d=True): OSSOS.append((n,V(h),V(t),p,V(z) if z else None,d))
def BL(n,h,t,p,z=None,d=True, pai_lateral=True):
    for s,sy in (("L",1),("R",-1)):
        hh=V((h[0],h[1]*sy,h[2])); tt=V((t[0],t[1]*sy,t[2])); zz=V((z[0],z[1]*sy,z[2])) if z else None
        pp=(f"{p}.{s}" if pai_lateral else p)
        OSSOS.append((f"{n}.{s}",hh,tt,pp,zz,d))
# tronco (coluna mais perto das costas: a malha é um tronco largo com peitoral na frente)
B("Raiz",      (0,0,-0.5),      (0,0,-0.42),   None,      (-1,0,0))
B("Quadril",   (-0.012,0,-0.105),(-0.012,0,-0.035),"Raiz",  (1,0,0))
B("Coluna1",   (-0.012,0,-0.035),(-0.016,0,0.045),"Quadril",(1,0,0))
B("Coluna2",   (-0.016,0,0.045),(-0.024,0,0.125), "Coluna1",(1,0,0))
B("Peito",     (-0.024,0,0.125),(-0.022,0,0.205), "Coluna2",(1,0,0))
B("Pescoco",   (-0.022,0,0.205),(-0.012,0,0.250), "Peito",  (1,0,0))
B("Cabeca",    (-0.012,0,0.250),(-0.012,0,0.420), "Pescoco",(1,0,0))
B("Mandibula", (0.010,0,0.287), (0.112,0,0.252),  "Cabeca", (0,0,-1))
BL("Orelha1",  (-0.040,0.070,0.400),(-0.055,0.088,0.452),"Cabeca",(1,0,0),pai_lateral=False)
BL("Orelha2",  (-0.055,0.088,0.452),(-0.068,0.102,0.498),"Orelha1",(1,0,0))
BL("Olho",     (0.055,0.056,0.336),(0.085,0.056,0.336),"Cabeca",(0,0,1),pai_lateral=False)
BL("Pupila",   (0.075,0.056,0.336),(0.092,0.056,0.336),"Olho",(0,0,1))
BL("Sobrancelha",(0.050,0.059,0.362),(0.080,0.059,0.362),"Cabeca",(0,0,1),pai_lateral=False)
# braços (a mão fica de lado, palma para dentro; cotovelo dobra para a frente)
BL("Clavicula",(-0.008,0.028,0.178),(-0.030,0.112,0.158),"Peito",(0,0,1),pai_lateral=False)
BL("Escapula", (-0.060,0.040,0.170),(-0.072,0.095,0.100),"Peito",(-1,0,0),pai_lateral=False)
BL("Braco",    (-0.030,0.124,0.142),(-0.045,0.195,0.020),"Clavicula",(-1,0,0))
BL("BracoTorcao",(-0.030,0.124,0.142),(-0.0375,0.1595,0.081),"Braco",(-1,0,0))
BL("Antebraco",(-0.045,0.195,0.020),(-0.020,0.234,-0.085),"Braco",(-1,0,0))
BL("AntebracoTorcao",(-0.0325,0.2145,-0.0325),(-0.020,0.234,-0.085),"Antebraco",(-1,0,0))
# ajudantes de volume: giram metade da articulação e seguram a pele dobrada (cotovelo, joelho)
BL("CotoveloMeio",(-0.045,0.195,0.020),(-0.0374,0.2069,-0.0119),"Braco",(-1,0,0))   # mesma direção do antebraço
BL("Mao",      (-0.020,0.234,-0.085),(-0.006,0.262,-0.145),"Antebraco",(0,-1,0))
BL("Polegar1", (0.004,0.222,-0.105),(0.009,0.200,-0.138),"Mao",(0,-1,0))
BL("Polegar2", (0.009,0.200,-0.138),(0.012,0.186,-0.172),"Polegar1",(0,-1,0))
for i,(x,yb,ym,yt) in enumerate([(0.033,0.252,0.243,0.222),(-0.004,0.278,0.269,0.246),(-0.046,0.293,0.289,0.266)],1):
    BL(f"Dedo{i}_1",(x,yb,-0.148),(x-0.001,ym,-0.185),"Mao",(0,-1,0))
    BL(f"Dedo{i}_2",(x-0.001,ym,-0.185),(x-0.008,yt,-0.226),f"Dedo{i}_1",(0,-1,0))
BL("Arma",     (-0.006,0.250,-0.188),(0.060,0.250,-0.188),"Mao",(0,0,1))   # soquete (sem pesos): punho fechado, eixo para a frente
# pernas (joelho dobra para a frente: pólo à frente)
BL("Coxa",     (-0.006,0.068,-0.128),(-0.010,0.090,-0.268),"Quadril",(1,0,0),pai_lateral=False)
BL("Canela",   (-0.010,0.090,-0.268),(-0.016,0.108,-0.408),"Coxa",(1,0,0))
BL("JoelhoMeio",(-0.010,0.090,-0.268),(-0.0115,0.0945,-0.3027),"Coxa",(1,0,0))       # mesma direção da canela
BL("Pe",       (-0.016,0.108,-0.408),(0.066,0.132,-0.472),"Canela",(0,0,1))
BL("DedosPe",  (0.066,0.132,-0.472),(0.128,0.140,-0.488),"Pe",(0,0,1))
# abas vermelhas do saiote (cadeias próprias presas ao quadril)
for nome,x,seg in (("AbaFrente",0.105,0.094),("AbaTras",-0.10,0.094)):
    ant="Quadril"; z0=-0.068
    for k in range(1,4):
        B(f"{nome}_{k}",(x,0,z0-(k-1)*seg),(x,0,z0-k*seg),ant,(1 if x>0 else -1,0,0))
        ant=f"{nome}_{k}"
SEM_PESO={"Raiz","Arma.L","Arma.R","AbaFrente_1","AbaFrente_2","AbaFrente_3","AbaTras_1","AbaTras_2","AbaTras_3"}
