"""Pesos da Pantera v2: regiões pelo calor + transições analíticas nas articulações (ombro, quadril, pescoço),
cadeias paramétricas nos membros, ajudantes de volume, torções e suavização restrita."""
import bpy, sys, math
from mathutils import Vector
sys.path.insert(0,"/home/claude/rig")
from pantera_def import SEM_PESO
def ss(e0,e1,x):
    if e1==e0: return 1.0 if x>=e0 else 0.0
    t=max(0.0,min(1.0,(x-e0)/(e1-e0))); return t*t*(3-2*t)
def param_seg(p,h,t):
    d=t-h; L2=d.length_squared; return (p-h).dot(d)/L2 if L2>0 else 0.0
MAPA_REG={"Olho":"Cabeca","Pupila":"Cabeca","Sobrancelha":"Cabeca","Mandibula":"Cabeca","Orelha1":"Cabeca","Orelha2":"Cabeca",
          "BracoTorcao":"Braco","AntebracoTorcao":"Antebraco","CotoveloMeio":"Braco","JoelhoMeio":"Coxa"}
def regiao(nome):
    b=nome.split(".")[0]; b=MAPA_REG.get(b,b)
    if b in ("Braco","Antebraco","Mao"): return "braco"
    if b.startswith(("Dedo","Polegar")) and b!="DedosPe": return "dedo"
    if b in ("Coxa","Canela","Pe","DedosPe"): return "perna"
    if b in ("Cabeca","Pescoco"): return "cabeca"
    return "tronco"
def calor(arm, corpo):
    B=arm.data.bones
    salvo={b.name:b.use_deform for b in B}
    for b in B: b.use_deform = salvo[b.name] and b.name not in SEM_PESO and "Meio" not in b.name
    for m in list(corpo.modifiers):
        if m.type=='ARMATURE': corpo.modifiers.remove(m)
    corpo.vertex_groups.clear(); corpo.parent=None
    bpy.ops.object.select_all(action='DESELECT'); corpo.select_set(True); arm.select_set(True); bpy.context.view_layer.objects.active=arm
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    for b in B: b.use_deform=salvo[b.name]
    vg={g.index:g.name for g in corpo.vertex_groups}
    return [{vg[g.group]:g.weight for g in v.groups if g.weight>1e-4} for v in corpo.data.vertices]
def aplicar_pesos(arm, corpo, cfg):
    B=arm.data.bones
    H=lambda n: B[n].head_local.copy(); T=lambda n: B[n].tail_local.copy(); L=lambda n:(T(n)-H(n)).length
    heat=calor(arm, corpo)
    adj=[[] for _ in corpo.data.vertices]
    for e in corpo.data.edges:
        a,b=e.vertices; adj[a].append(b); adj[b].append(a)
    W=[]
    for i,v in enumerate(corpo.data.vertices):
        p=v.co.copy(); hw=heat[i]
        dom=max(hw,key=hw.get) if hw else "Peito"
        reg=regiao(dom)
        s="L" if p.y>=0 else "R"; sy=1 if s=="L" else -1
        w={}
        # ---------------- tronco (base para todos que não forem 100% membro)
        def tronco(p):
            zs=cfg["coluna"]; bw=zs[3]
            a=ss(zs[0]-bw,zs[0]+bw,p.z); b=ss(zs[1]-bw,zs[1]+bw,p.z); c=ss(zs[2]-bw,zs[2]+bw,p.z)
            t={"Quadril":1-a,"Coluna1":a*(1-b),"Coluna2":a*b*(1-c),"Peito":a*b*c}
            # pescoço/cabeça
            if abs(p.y)<0.1 and p.z>cfg["pescoco"][0]:
                n=ss(cfg["pescoco"][0],cfg["pescoco"][1],p.z); h=ss(cfg["cabeca"][0],cfg["cabeca"][1],p.z)
                t={k:vv*(1-n) for k,vv in t.items()}; t["Pescoco"]=n*(1-h); t["Cabeca"]=n*h
            # clavícula (topo do ombro) e escápula (costas)
            S=H(f"Clavicula.{s}"); dy=abs(p.y)
            if p.z>0.13 and dy>0.05:
                e=ss(0.05,0.10,dy)*ss(0.13,0.17,p.z)*cfg["clavicula"]
                t={k:vv*(1-e) for k,vv in t.items()}; t[f"Clavicula.{s}"]=t.get(f"Clavicula.{s}",0)+e
            if p.x<-0.045 and 0.06<p.z<0.2 and dy>0.03:
                e=ss(-0.045,-0.075,p.x)*ss(0.03,0.08,dy)*ss(0.06,0.11,p.z)*cfg["escapula"]
                t={k:vv*(1-e) for k,vv in t.items()}; t[f"Escapula.{s}"]=t.get(f"Escapula.{s}",0)+e
            return t
        # ---------------- pertença ao braço (analítica perto do ombro)
        S=H(f"Braco.{s}")
        dS=(p-S).length
        if reg in ("braco","dedo") and dS>cfg["zona_ombro"]:
            a_braco=1.0
        elif dS<=cfg["zona_ombro"] and p.z>-0.06 and not (abs(p.y)<0.07 and p.z>0.19):
            lat=(p.y-S.y)*sy
            x=lat+cfg["axila_k"]*(S.z-p.z)
            a_braco=ss(cfg["ombro_band"][0],cfg["ombro_band"][1],x)
            a_braco*=ss(cfg["frente_tras"][0],cfg["frente_tras"][1],abs(p.x-S.x))     # peito/costas longe da junta: tronco
            if reg=="braco" and dS>cfg["zona_ombro"]*0.75: a_braco=max(a_braco,0.9)
        else:
            a_braco=0.0
        # ---------------- pertença à perna (analítica perto do quadril)
        C=H(f"Coxa.{s}")
        dC=(p-C).length
        if reg=="perna" and dC>cfg["zona_quadril"]:
            a_perna=1.0
        elif dC<=cfg["zona_quadril"] and p.z<C.z+0.06:
            lat=(abs(p.y)-abs(C.y))
            x=(C.z-p.z)+cfg["quadril_k"]*lat
            a_perna=ss(cfg["quadril_band"][0],cfg["quadril_band"][1],x)
            if p.x<-0.05: a_perna*=ss(-0.11,-0.06,p.x)*0.6+0.4*ss(C.z-0.03,C.z-0.08,p.z)   # nádega acompanha mais o quadril
        else:
            a_perna=0.0
        # ---------------- cabeça e rosto
        if reg=="cabeca" and p.z>cfg["cabeca"][1]:
            w={"Cabeca":1.0}
            if p.z>0.392 and abs(p.y)>0.03 and p.x<0.01:
                e=ss(0.392,0.425,p.z); t2=ss(0.44,0.465,p.z)
                w={"Cabeca":1-e, f"Orelha1.{s}":e*(1-t2), f"Orelha2.{s}":e*t2}
            jm=cfg["mandibula"]
            if p.x>jm["x0"] and p.z<jm["z1"] and abs(p.y)<jm["y"]:
                k=ss(jm["z1"],jm["z0"],p.z)*ss(jm["x0"],jm["x1"],p.x)
                w={"Cabeca":1-k,"Mandibula":k}
        elif reg=="dedo":
            base=dom.split(".")[0]
            if base.startswith("Polegar"): n1,n2=f"Polegar1.{s}",f"Polegar2.{s}"
            else: n1,n2=f"{base[:-2]}_1.{s}",f"{base[:-2]}_2.{s}"
            k=ss(-cfg["falange"],cfg["falange"],param_seg(p,H(n2),T(n2))*L(n2))
            m=ss(-cfg["nodulo"],cfg["nodulo"],param_seg(p,H(n1),T(n1))*L(n1))
            w={f"Mao.{s}":1-m, n1:m*(1-k), n2:m*k}
        else:
            tr=tronco(p)
            braco={}; perna={}
            if a_braco>0:
                br,ab,mo=f"Braco.{s}",f"Antebraco.{s}",f"Mao.{s}"
                u2=param_seg(p,H(ab),T(ab)); u1=param_seg(p,H(br),T(br))
                alem_cot=u2*L(ab) if (u2>0 or u1>1) else (u1-1)*L(br)
                c=ss(-cfg["cotovelo"],cfg["cotovelo"],alem_cot)
                q=ss(-cfg["punho"],cfg["punho"],param_seg(p,H(mo),T(mo))*L(mo))
                h=(1-abs(2*c-1))*cfg["ajudante"]
                braco={br:(1-c)*(1-h), f"CotoveloMeio.{s}":h, ab:c*(1-h)*(1-q), mo:c*(1-h)*q}
            if a_perna>0:
                cx,cn,pe,dp=f"Coxa.{s}",f"Canela.{s}",f"Pe.{s}",f"DedosPe.{s}"
                k=ss(-cfg["joelho"],cfg["joelho"],param_seg(p,H(cn),T(cn))*L(cn))
                t=ss(cfg["tornozelo_z"]+cfg["tornozelo"],cfg["tornozelo_z"]-cfg["tornozelo"],p.z)
                dd=ss(-cfg["dedos_pe"],cfg["dedos_pe"],param_seg(p,H(dp),T(dp))*L(dp))
                h=(1-abs(2*k-1))*cfg["ajudante"]
                perna={cx:(1-t)*(1-k)*(1-h), f"JoelhoMeio.{s}":(1-t)*h, cn:(1-t)*k*(1-h), pe:t*(1-dd), dp:t*dd}
            resto=max(0.0,1-a_braco-a_perna)
            w={k:vv*resto for k,vv in tr.items()}
            for k,vv in braco.items(): w[k]=w.get(k,0)+vv*a_braco
            for k,vv in perna.items(): w[k]=w.get(k,0)+vv*a_perna
        W.append(w)
    # torções
    for i,v in enumerate(corpo.data.vertices):
        w=W[i]; p=v.co
        for s in "LR":
            br=f"Braco.{s}"
            if w.get(br,0)>0:
                u=max(0,min(1,param_seg(p,H(br),T(br)))); tw=1-ss(0.15,0.7,u)
                val=w.pop(br); w[f"BracoTorcao.{s}"]=w.get(f"BracoTorcao.{s}",0)+val*tw; w[br]=val*(1-tw)
            ab=f"Antebraco.{s}"
            if w.get(ab,0)>0:
                u=max(0,min(1,param_seg(p,H(ab),T(ab)))); tw=ss(0.3,0.9,u)
                val=w.pop(ab); w[f"AntebracoTorcao.{s}"]=w.get(f"AntebracoTorcao.{s}",0)+val*tw; w[ab]=val*(1-tw)
    # suavização restrita (mesmos ossos), dedos: deixa a membrana entre dedos misturar com a mão
    for it in range(cfg["suavizar"]):
        N=[]
        for i in range(len(W)):
            if not adj[i]: N.append(W[i]); continue
            acc={k:vv*2 for k,vv in W[i].items()}
            for j in adj[i]:
                for k,vv in W[j].items(): acc[k]=acc.get(k,0)+vv
            permitido=set(W[i])
            if any(k.startswith(("Dedo","Polegar","Mao")) for k in W[i]):
                permitido|={k for k in acc if k.startswith(("Mao","Dedo","Polegar")) and k.endswith(next(iter(W[i]))[-2:])}
            acc={k:vv for k,vv in acc.items() if k in permitido}
            tot=sum(acc.values()) or 1; N.append({k:vv/tot for k,vv in acc.items()})
        W=N
    # triângulos-agulha da malha original (arestas < 1,5 mm): as pontas recebem o mesmo peso,
    # assim a agulha se move rígida e não vira uma lasca esticada na pose
    pai=list(range(len(W)))
    def raiz(x):
        while pai[x]!=x: pai[x]=pai[pai[x]]; x=pai[x]
        return x
    for e in corpo.data.edges:
        a,b=e.vertices
        if (corpo.data.vertices[a].co-corpo.data.vertices[b].co).length<cfg["solda"]:
            ra,rb=raiz(a),raiz(b)
            if ra!=rb: pai[ra]=rb
    grupos={}
    for i in range(len(W)): grupos.setdefault(raiz(i),[]).append(i)
    soldados=0
    for g in grupos.values():
        if len(g)<2: continue
        soldados+=len(g)
        acc={}
        for j in g:
            for k,vv in W[j].items(): acc[k]=acc.get(k,0)+vv/len(g)
        for j in g: W[j]=dict(acc)
    tam=sorted((len(g) for g in grupos.values() if len(g)>1), reverse=True)
    print("vértices soldados (agulhas):",soldados,"maiores grupos:",tam[:8])
    # vértices coincidentes recebem o mesmo peso (sem rasgo)
    from mathutils import kdtree
    kd=kdtree.KDTree(len(corpo.data.vertices))
    for v in corpo.data.vertices: kd.insert(v.co,v.index)
    kd.balance()
    for v in corpo.data.vertices:
        r=kd.find_range(v.co,1e-5)
        if len(r)>1:
            acc={}
            for _,j,_ in r:
                for k,vv in W[j].items(): acc[k]=acc.get(k,0)+vv/len(r)
            for _,j,_ in r: W[j]=dict(acc)
    final=[]
    for w in W:
        it=sorted(((k,vv) for k,vv in w.items() if vv>2e-3), key=lambda x:-x[1])[:4]
        tot=sum(vv for k,vv in it) or 1.0
        final.append({k:vv/tot for k,vv in it})
    corpo.vertex_groups.clear()
    gs={}
    for i,w in enumerate(final):
        for k,vv in w.items():
            if k not in gs: gs[k]=corpo.vertex_groups.new(name=k)
            gs[k].add([i],vv,'REPLACE')
    return final, heat
CFG=dict(coluna=(-0.035,0.045,0.125,0.03), pescoco=(0.188,0.222), cabeca=(0.232,0.262),
         clavicula=0.55, escapula=0.35,
         zona_ombro=0.11, axila_k=0.08, ombro_band=(-0.006,0.03), frente_tras=(0.095,0.055),
         zona_quadril=0.10, quadril_k=0.3, quadril_band=(-0.012,0.035),
         mandibula=dict(x0=0.045,x1=0.085,z0=0.255,z1=0.282,y=0.055),
         cotovelo=0.026, punho=0.016, falange=0.009, nodulo=0.012, joelho=0.03, tornozelo_z=-0.405, tornozelo=0.02, dedos_pe=0.014,
         ajudante=0.7, suavizar=2, solda=0.0015)

def pesos_rigidos(arm, obj, regra):
    """Malhas rígidas (peitoral, olhos, sobrancelhas): cada vértice 100% num osso."""
    mw=obj.matrix_world.copy()
    obj.parent=None; obj.matrix_world=mw
    # aplica transformação para coordenadas do mundo
    bpy.ops.object.select_all(action='DESELECT'); obj.select_set(True); bpy.context.view_layer.objects.active=obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.vertex_groups.clear()
    for m in list(obj.modifiers):
        if m.type=='ARMATURE': obj.modifiers.remove(m)
    gs={}
    for v in obj.data.vertices:
        b=regra(obj, v)
        if b not in gs: gs[b]=obj.vertex_groups.new(name=b)
        gs[b].add([v.index],1.0,'REPLACE')
    obj.parent=arm
    md=obj.modifiers.new("Armature",'ARMATURE'); md.object=arm


def pesos_transferidos(arm, obj, corpo, permitidos, suavizar=4, rigidez=0.0, rigido_em="Peito"):
    """Armadura que acompanha o corpo: cada vértice copia os pesos do ponto mais próximo do corpo
    (só ossos permitidos), suavizado para a placa dobrar pouco; 'rigidez' mistura com um osso só."""
    from mathutils import kdtree
    mw=obj.matrix_world.copy(); obj.parent=None; obj.matrix_world=mw
    bpy.ops.object.select_all(action='DESELECT'); obj.select_set(True); bpy.context.view_layer.objects.active=obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    vgc={g.index:g.name for g in corpo.vertex_groups}
    kd=kdtree.KDTree(len(corpo.data.vertices))
    for v in corpo.data.vertices: kd.insert(v.co,v.index)
    kd.balance()
    W=[]
    for v in obj.data.vertices:
        acc={}
        for co,j,d in kd.find_n(v.co,4):
            f=1/(d+1e-4)
            for g in corpo.data.vertices[j].groups:
                n=vgc[g.group]
                n={"BracoTorcao":"Clavicula","Braco":"Clavicula"}.get(n.split(".")[0],n.split(".")[0])+("."+n.split(".")[1] if "." in n else "")
                if n in permitidos: acc[n]=acc.get(n,0)+g.weight*f
        tot=sum(acc.values()) or 1; W.append({k:x/tot for k,x in acc.items()} or {rigido_em:1.0})
    adj=[[] for _ in obj.data.vertices]
    for e in obj.data.edges:
        a,b=e.vertices; adj[a].append(b); adj[b].append(a)
    for it in range(suavizar):
        N=[]
        for i in range(len(W)):
            acc=dict(W[i])
            for j in adj[i]:
                for k,x in W[j].items(): acc[k]=acc.get(k,0)+x
            tot=sum(acc.values()) or 1; N.append({k:x/tot for k,x in acc.items()})
        W=N
    # cada peça solta da placa (ilha) se move inteira com a média dos pesos: não se desmancha
    pai=list(range(len(W)))
    def raiz(x):
        while pai[x]!=x: pai[x]=pai[pai[x]]; x=pai[x]
        return x
    for e in obj.data.edges:
        a,b=e.vertices; ra,rb=raiz(a),raiz(b)
        if ra!=rb: pai[ra]=rb
    ilhas={}
    for i in range(len(W)): ilhas.setdefault(raiz(i),[]).append(i)
    for g in ilhas.values():
        c=sum((obj.data.vertices[j].co for j in g), Vector())/len(g)
        if abs(c.y)>0.075 and c.z>0.16:
            # alças e fivelas dos ombros: seguem um pouco a clavícula
            sd="L" if c.y>0 else "R"
            for j in g: W[j]={"Peito":0.6,f"Clavicula.{sd}":0.4}
        else:
            # placas de aço: rígidas e todas juntas (o conjunto não se desmancha), no peito + coluna média
            for j in g: W[j]={"Peito":0.65,"Coluna2":0.35}
    obj.vertex_groups.clear()
    for m in list(obj.modifiers):
        if m.type=='ARMATURE': obj.modifiers.remove(m)
    gs={}
    for i,w in enumerate(W):
        w={k:x*(1-rigidez) for k,x in w.items()}; w[rigido_em]=w.get(rigido_em,0)+rigidez
        it=sorted(w.items(),key=lambda x:-x[1])[:4]; tot=sum(x for k,x in it)
        for k,x in it:
            if k not in gs: gs[k]=obj.vertex_groups.new(name=k)
            gs[k].add([i],x/tot,'REPLACE')
    obj.parent=arm
    md=obj.modifiers.new("Armature",'ARMATURE'); md.object=arm
