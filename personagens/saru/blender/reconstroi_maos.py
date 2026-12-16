# Reconstrução das mãos do Saru (Blender 5.3):
#   python (módulo bpy) personagens/saru/blender/reconstroi_maos.py -- <Saru_rig_meshy.fbx> <saida.fbx> [<saida.blend>]
#
# A malha do Meshy tinha os dedos grudados e cruzados (cerca de 34 faces se atravessando em cada mão) e a malha
# solta nas costuras de UV. Este script:
#   1. corta o punho (faixa bege) por um plano em y = CORTE no quadro do osso da mão e apaga a mão inteira além
#      dele (pele, dedos e a ponta do punho);
#   2. reconstrói o fim do punho (bege, com uma borda para dentro), a palma e cinco dedos separados, low poly
#      (seção de 6 lados), com três anéis de arestas em cada articulação, e o polegar saindo de um encaixe na
#      lateral da palma; a costura com o punho cortado é feita por triângulos (ziper por ângulo);
#   3. cria 30 ossos de dedos (3 por dedo, 3 no polegar) filhos das mãos, com o eixo X local = eixo de flexão;
#   4. pesa a geometria nova pela própria construção (cada dedo só nos seus ossos, juntas divididas entre as
#      falanges vizinhas) e põe UVs na pele vermelha e no bege do punho da textura.
# Os 22 ossos originais e todo o resto da malha ficam como estavam.
#
# Quadro do osso da mão (unidades do modelo, 1,9 m de altura): Y do pulso às pontas, palma em +Z; o polegar fica
# em -X na mão esquerda. A mão direita é a mesma construção espelhada em X.
import bpy, bmesh, mathutils, math, sys
from mathutils import Vector, Matrix, Quaternion

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ENTRADA = argv[0] if len(argv) > 0 else "Saru_rig.fbx"
SAIDA = argv[1] if len(argv) > 1 else "Saru_rig_maos.fbx"
BLEND = argv[2] if len(argv) > 2 else ""

CORTE = -0.01
UV_PELE = (0.900, 0.112)

# ---------------------------------------------------------------- desenho da mão (esquerda)
# dedos: x da base, abertura (graus, em volta de Z), falanges (m), meia largura, meia espessura, curva de repouso
DEDOS = [
    ("Index",  -0.0435, -8.0, (0.049, 0.037, 0.030), 0.0128, 0.0152, (6.0, 8.0, 6.0)),
    ("Middle", -0.0145, -2.0, (0.053, 0.039, 0.032), 0.0131, 0.0157, (6.0, 8.0, 6.0)),
    ("Ring",   0.0145, 4.5,  (0.049, 0.037, 0.030), 0.0126, 0.0152, (6.0, 8.0, 6.0)),
    ("Pinky",  0.0425, 11.0, (0.040, 0.030, 0.026), 0.0113, 0.0136, (6.0, 8.0, 6.0)),
]
Y_FIM = 0.150            # fim da palma (linha das articulações da base dos dedos)
Z_DEDOS = 0.030          # altura do centro dos dedos
# anéis da palma: (y, meia largura à esquerda, à direita, meia espessura, centro z)
PALMA = [
    (0.066, 0.043, 0.043, 0.024, 0.012),
    (0.101, 0.057, 0.055, 0.025, 0.022),
    (0.123, 0.058, 0.056, 0.021, 0.026),
]
# punho reconstruído: (y, escala do contorno do corte)
PUNHO = [(0.030, 1.02), (0.054, 1.05), (0.059, 0.86)]
# polegar: direção, falanges, raio, curva de repouso
POL_DIR = Vector((-0.86, 0.40, 0.32)).normalized()
POL_L = (0.038, 0.034, 0.029)
POL_R = 0.0155
POL_CURVA = (5.0, 10.0, 8.0)


def hexagono(a, b):
    """Seção de 6 lados no quadro (x lateral, z palma): costas-esq, costas-dir, lado-dir, palma-dir, palma-esq,
    lado-esq (mesma ordem da base de cada dedo na ponta da palma)."""
    return [(-a, -b), (a, -b), (a * 1.07, 0.0), (a, b), (-a, b), (-a * 1.07, 0.0)]


def projeto_mao():
    """Gera a mão esquerda em coordenadas locais: devolve vértices, faces, anéis e esqueleto dos dedos.
    Cada vértice tem pesos {nome_curto: peso} (Hand, Index1...); cada face guarda um ponto de referência
    interno (para orientar a normal para fora)."""
    V, P, F, R = [], [], [], []

    def vert(p, pesos, uv="pele"):
        V.append(Vector(p)); P.append((pesos, uv)); return len(V) - 1

    def face(idx, ref, uv="pele"):
        F.append((list(idx), Vector(ref), uv))

    # --- anel da ponta da palma: bordas de cada dedo (costas e palma) e laterais externas
    xs = []
    for _, x, _, _, a, _, _ in DEDOS:
        xs += [x - a, x + a]
    b0 = DEDOS[0][5]
    def anel_palma(y, wl, wr, h, zc, pesos, uv="pele"):
        # escala as bordas dos dedos para a largura do anel
        x0, x1 = xs[0], xs[-1]
        def mx(x):
            return -wl + (x - x0) / (x1 - x0) * (wl + wr)
        idx = []
        for k, x in enumerate(xs):                          # costas, da esquerda para a direita
            hz = h * (0.82 if k in (0, len(xs) - 1) else 1.0)
            idx.append(vert((mx(x), y, zc - hz), pesos, uv))
        idx.append(vert((wr + 0.004, y, zc), pesos, uv))   # lateral direita
        for k, x in reversed(list(enumerate(xs))):         # palma, da direita para a esquerda
            hz = h * (0.82 if k in (0, len(xs) - 1) else 1.0)
            idx.append(vert((mx(x), y, zc + hz), pesos, uv))
        idx.append(vert((-wl - 0.004, y, zc), pesos, uv))  # lateral esquerda
        return idx

    aneis = []
    for (y, wl, wr, h, zc) in PALMA:
        aneis.append(anel_palma(y, wl, wr, h, zc, {"Hand": 1.0}))
    # ponta da palma: verts da base dos dedos (meio peso na mão, meio na primeira falange)
    fim = []
    n8 = len(xs)
    for k, x in enumerate(xs):
        d = DEDOS[k // 2]
        fim.append(vert((x, Y_FIM, Z_DEDOS - d[5]), {"Hand": 0.5, d[0] + "1": 0.5}))
    fim.append(vert((xs[-1] + 0.0025, Y_FIM, Z_DEDOS), {"Hand": 0.5, DEDOS[-1][0] + "1": 0.5}))
    for k in reversed(range(n8)):
        d = DEDOS[k // 2]
        fim.append(vert((xs[k], Y_FIM, Z_DEDOS + d[5]), {"Hand": 0.5, d[0] + "1": 0.5}))
    fim.append(vert((xs[0] - 0.0025, Y_FIM, Z_DEDOS), {"Hand": 0.5, DEDOS[0][0] + "1": 0.5}))
    aneis.append(fim)
    # faces entre anéis da palma (o encaixe do polegar fica aberto entre o 1º e o 2º anel)
    N = len(fim)                     # 18
    encaixe = {(0, N - 3), (0, N - 2)}
    for r in range(len(aneis) - 1):
        a, b = aneis[r], aneis[r + 1]
        ya = V[a[0]].y; yb = V[b[0]].y
        ref = (sum((V[i] for i in a), Vector()) + sum((V[i] for i in b), Vector())) / (2 * len(a))
        for i in range(N):
            if (r, i) in encaixe:
                continue
            j = (i + 1) % N
            face([a[i], a[j], b[j], b[i]], ref)
    # buraco do polegar: laço entre o anel 0 e o 1, lados palma-esquerda e lateral esquerda
    ia, ib = aneis[0], aneis[1]
    buraco = [ia[N - 3], ia[N - 2], ia[N - 1], ib[N - 1], ib[N - 2], ib[N - 3]]

    # --- dedos
    esq = {}
    web_m = {}
    for di, (nome, x, abre, L, a, b, curva) in enumerate(DEDOS):
        # base: verts da ponta da palma + laterais internas (na membrana entre os dedos)
        tl, tr = fim[2 * di], fim[2 * di + 1]
        pl, pr = fim[N - 2 - 2 * di], fim[N - 3 - 2 * di]
        if di == 0:
            ml = fim[N - 1]
        else:
            ml = vert((x - a * 1.02, Y_FIM + 0.006, Z_DEDOS), {"Hand": 0.6, nome + "1": 0.25, DEDOS[di - 1][0] + "1": 0.15})
        if di == len(DEDOS) - 1:
            mr = fim[n8]
        else:
            mr = vert((x + a * 1.02, Y_FIM + 0.006, Z_DEDOS), {"Hand": 0.6, nome + "1": 0.25, DEDOS[di + 1][0] + "1": 0.15})
        web_m[di] = (ml, mr)
        base = [tl, tr, mr, pr, pl, ml]
        # caminho do dedo: direção aberta em Z, dobrando para a palma (+Z) nas articulações
        d = Quaternion(Vector((0, 0, 1)), math.radians(-abre)) @ Vector((0, 1, 0))
        lado = d.cross(Vector((0, 0, 1))).normalized()     # eixo de flexão (x do dedo)
        P0 = Vector((x, Y_FIM, Z_DEDOS))
        juntas = [P0]
        dirs = []
        dd = d.copy()
        for k in range(3):
            dd = Quaternion(lado, math.radians(curva[k])) @ dd
            dirs.append(dd.copy())
            juntas.append(juntas[-1] + dd * L[k])
        # pivô das juntas do meio e da ponta 30% da espessura para o lado da palma (a dobra comprime menos)
        piv = [juntas[0]]
        for k in (1, 2):
            dk = (dirs[k - 1] + dirs[k]).normalized()
            zf = -lado.cross(dk).normalized()
            if zf.z < 0:
                zf = -zf
            piv.append(juntas[k] + zf * (b * 0.3))
        piv.append(juntas[3])
        esq[nome] = (piv, dirs, lado)
        # estações ao longo do dedo: (falange, fração)
        # anéis das juntas afastados ±25–30% da falange: a pele de dentro da dobra tem comprimento para dobrar
        # até ~90° sem se cruzar
        est = [(0, 0.45), (0, 0.74), (0, 1.0), (1, 0.27), (1, 0.5), (1, 0.73), (1, 1.0), (2, 0.3), (2, 0.6), (2, 0.86)]
        anterior = base
        Ltot = sum(L)
        for (k, t) in est:
            c = juntas[k] + dirs[k] * (L[k] * t)
            s = sum(L[:k]) + L[k] * t
            afina = 1.0 - 0.22 * (s / Ltot)
            # direção média na junta
            dk = dirs[k] if t < 1.0 else (dirs[k] + dirs[min(k + 1, 2)]).normalized()
            zf = lado.cross(dk).normalized() * -1.0             # lado da palma do dedo
            if zf.z < 0:
                zf = -zf
            xf = dk.cross(zf).normalized() * -1.0
            if xf.dot(lado) < 0:
                xf = -xf
            # pesos: junta 50/50, perto dela 80/20
            nome_k = f"{nome}{k + 1}"
            if t >= 1.0:
                pesos = {nome_k: 0.5, f"{nome}{k + 2}": 0.5}
            elif t >= 0.7:
                pesos = {nome_k: 0.9, f"{nome}{k + 2}": 0.1}
            elif t <= 0.3 and k > 0:
                pesos = {nome_k: 0.9, f"{nome}{k}": 0.1}
            elif k == 0 and t <= 0.45:
                pesos = {nome_k: 0.85, "Hand": 0.15}
            else:
                pesos = {nome_k: 1.0}
            anel = [vert(c + xf * (px * afina) + zf * (pz * afina), pesos) for (px, pz) in hexagono(a, b)]
            for i in range(6):
                j = (i + 1) % 6
                face([anterior[i], anterior[j], anel[j], anel[i]], c - dk * 0.004)
            anterior = anel
        ponta = vert(juntas[3] + dirs[2] * 0.003, {f"{nome}3": 1.0})
        for i in range(6):
            face([anterior[i], anterior[(i + 1) % 6], ponta], juntas[3] - dirs[2] * 0.01)
    # membranas entre dedos (fecham a ponta da palma)
    for di in range(len(DEDOS) - 1):
        _, mr = web_m[di]
        ml, _ = web_m[di + 1]
        tr = fim[2 * di + 1]; tl2 = fim[2 * di + 2]
        pr = fim[N - 3 - 2 * di]; pl2 = fim[N - 4 - 2 * di]
        ref = Vector(((V[tr].x + V[tl2].x) * 0.5, Y_FIM - 0.01, Z_DEDOS))
        face([tr, tl2, ml, mr], ref)
        face([mr, ml, pl2, pr], ref)

    # --- polegar
    cb = sum((V[i] for i in buraco), Vector()) / len(buraco)
    # sai do encaixe perpendicular à lateral da palma e só depois vira para a frente (não raspa na palma)
    n_out = Vector((-1.0, 0.0, 0.45)).normalized()
    juntas = [cb + n_out * 0.016]
    dirs = []
    # dobra em direção à palma e aos dedos
    mov = Vector((0.55, 0.15, 0.82))
    mov = (mov - POL_DIR * mov.dot(POL_DIR)).normalized()
    eixo_pol = POL_DIR.cross(mov).normalized()
    dd = POL_DIR.copy()
    for k in range(3):
        dd = Quaternion(eixo_pol, math.radians(POL_CURVA[k])) @ dd
        dirs.append(dd.copy())
        juntas.append(juntas[-1] + dd * POL_L[k])
    esq["Thumb"] = ([cb - n_out * 0.006] + juntas[1:], dirs, eixo_pol)
    # o laço do buraco recebe peso do polegar
    for i in buraco:
        P[i] = ({"Hand": 0.75, "Thumb1": 0.25}, "pele")
    # anéis do polegar: hexágono orientado para casar com o laço do buraco
    est = [(0, 0.0), (0, 0.45), (0, 0.74), (0, 1.0), (1, 0.27), (1, 0.5), (1, 0.73), (1, 1.0), (2, 0.3), (2, 0.6), (2, 0.86)]
    anterior = None
    for (k, t) in est:
        c = juntas[k] + dirs[k] * (POL_L[k] * t)
        dk = dirs[k] if t < 1.0 else (dirs[k] + dirs[min(k + 1, 2)]).normalized()
        u = eixo_pol - dk * eixo_pol.dot(dk); u.normalize()
        w = dk.cross(u).normalized()
        s = sum(POL_L[:k]) + POL_L[k] * t
        r = POL_R * (1.0 - 0.25 * s / sum(POL_L)) * (0.78 if (k, t) == (0, 0.0) else 1.0)
        nome_k = f"Thumb{k + 1}"
        if t >= 1.0:
            pesos = {nome_k: 0.5, f"Thumb{k + 2}": 0.5}
        elif t >= 0.7:
            pesos = {nome_k: 0.9, f"Thumb{k + 2}": 0.1}
        elif t <= 0.3 and k > 0:
            pesos = {nome_k: 0.9, f"Thumb{k}": 0.1}
        elif k == 0 and t <= 0.0:
            pesos = {nome_k: 0.7, "Hand": 0.3}
        else:
            pesos = {nome_k: 1.0}
        anel = [vert(c + u * (r * math.cos(math.radians(60 * i))) + w * (r * 0.92 * math.sin(math.radians(60 * i))), pesos) for i in range(6)]
        ref = c - dk * 0.006
        if anterior is None:
            anterior = alinhar(V, buraco, anel, c, dk)
            ref = cb - n_out * 0.02            # encaixe: o lado de dentro é a palma
        for i in range(6):
            j = (i + 1) % 6
            face([anterior[i], anterior[j], anel[j], anel[i]], ref)
        anterior = anel
    ponta = vert(juntas[3] + dirs[2] * 0.003, {"Thumb3": 1.0})
    for i in range(6):
        face([anterior[i], anterior[(i + 1) % 6], ponta], juntas[3] - dirs[2] * 0.01)
    return V, P, F, aneis, esq


def angulo_em(p, c, eixo):
    u = Vector((1, 0, 0)) if abs(eixo.x) < 0.9 else Vector((0, 0, 1))
    u = (u - eixo * u.dot(eixo)).normalized(); w = eixo.cross(u)
    q = p - c
    return math.atan2(q.dot(w), q.dot(u))


def alinhar(V, laco, anel, c, eixo):
    """Ordena o laço (mesmo tamanho do anel) no mesmo sentido de giro do anel e com o melhor início."""
    ord_l = sorted(laco, key=lambda i: angulo_em(V[i], c, eixo))
    ang_a = [angulo_em(V[i], c, eixo) for i in anel]
    sentido = 1 if (ang_a[1] - ang_a[0]) % (2 * math.pi) < math.pi else -1
    if sentido < 0:
        ord_l = list(reversed(ord_l))
    melhor = min(range(6), key=lambda s: sum((V[ord_l[(i + s) % 6]] - V[anel[i]]).length for i in range(6)))
    return [ord_l[(i + melhor) % 6] for i in range(6)]


# ---------------------------------------------------------------- aplicação na malha
def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=ENTRADA)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    me = [o for o in bpy.data.objects if o.type == "MESH"][0]
    img = [n.image for n in me.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and "baseColor" in n.image.name][0]
    import numpy as np
    W, Hh = img.size
    pix = np.array(img.pixels[:]).reshape(Hh, W, 4)
    def cor(u, v):
        return pix[int(v * (Hh - 1)) % Hh, int(u * (W - 1)) % W, :3]
    V0, P0, F0, aneis0, esq0 = projeto_mao()
    relat = {}
    ossos_novos = {}
    bm = bmesh.new(); bm.from_mesh(me.data)
    dl = bm.verts.layers.deform.verify()
    uvl = bm.loops.layers.uv.active
    gi = {g.name: g.index for g in me.vertex_groups}
    for lado in ["Left", "Right"]:
        sx = 1.0 if lado == "Left" else -1.0
        B = arm.matrix_world @ arm.data.bones[f"mixamorig:{lado}Hand"].matrix_local
        T = me.matrix_world.inverted() @ B
        Ti = T.inverted()
        braco = {gi[f"mixamorig:{lado}{o}"] for o in ("Hand", "ForeArm")}
        def loc(v):
            return Ti @ v.co
        def na_regiao(v):
            p = loc(v)
            if not (-0.12 < p.y < 0.35):
                return False
            w = sum(x for g, x in v[dl].items() if g in braco)
            if p.y < 0.06:
                return math.hypot(p.x, p.z - 0.005) < 0.085 and w > 0.5
            return math.hypot(p.x, p.z - 0.03) < 0.16 and w > 0.3
        # 1. corte do punho e remoção da mão antiga
        reg = [f for f in bm.faces if all(na_regiao(v) for v in f.verts)]
        geo = list({v for f in reg for v in f.verts}) + list({e for f in reg for e in f.edges}) + reg
        bmesh.ops.bisect_plane(bm, geom=geo, plane_co=T @ Vector((0, CORTE, 0)),
                               plane_no=(T.to_3x3() @ Vector((0, 1, 0))).normalized())
        velhas = [f for f in bm.faces if all(na_regiao(v) for v in f.verts) and all(loc(v).y >= CORTE - 1e-6 for v in f.verts)]
        n_velhas = len(velhas)
        bmesh.ops.delete(bm, geom=velhas, context="FACES")
        Hg = gi[f"mixamorig:{lado}Hand"]
        restos = [f for f in bm.faces if any(loc(v).y > CORTE + 1e-4 and v[dl].get(Hg, 0.0) > 0.3 for v in f.verts)]
        n_velhas += len(restos)
        bmesh.ops.delete(bm, geom=restos, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        no_plano = [v for v in bm.verts if abs(loc(v).y - CORTE) < 1e-5 and na_regiao(v)]
        bmesh.ops.remove_doubles(bm, verts=no_plano, dist=1e-5)
        bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
        bord = [e for e in bm.edges if e.is_boundary and all(abs(loc(v).y - CORTE) < 1e-5 for v in e.verts)]
        # encadeia o laço do corte
        adj = {}
        for e in bord:
            for v in e.verts:
                adj.setdefault(v, []).append(e)
        laco = [bord[0].verts[0]]; usadas = set()
        while True:
            prox = [e for e in adj[laco[-1]] if e not in usadas]
            if not prox:
                break
            usadas.add(prox[0]); nv = prox[0].other_vert(laco[-1])
            if nv is laco[0]:
                break
            laco.append(nv)
        # cores de referência: bege do punho (laços junto ao corte)
        uv_bege = None
        for v in laco:
            for l in v.link_loops:
                u_, v_ = l[uvl].uv
                c = cor(u_, v_)
                if c[1] > 0.62 * c[0] and c[0] > 0.6:
                    uv_bege = (u_, v_); break
            if uv_bege:
                break
        uv_bege = uv_bege or (0.5, 0.5)
        suave = any(f.smooth for v in laco for f in v.link_faces)
        # centro e contorno do corte
        pts = [loc(v) for v in laco]
        cc = sum(pts, Vector()) / len(pts)
        # 2. geometria nova (mão esquerda espelhada para a direita)
        def L2M(p):
            return T @ Vector((p.x * sx, p.y, p.z))
        novos = []
        mapa = {}
        def peso_de(pesos):
            out = {}
            for n, w in pesos.items():
                nome = f"mixamorig:{lado}Hand" if n == "Hand" else (f"mixamorig:{lado}ForeArm" if n == "ForeArm" else f"mixamorig:{lado}Hand{n}")
                if nome not in gi:
                    me.vertex_groups.new(name=nome)
                    gi[nome] = me.vertex_groups[nome].index
                out[gi[nome]] = w
            return out
        for i, p in enumerate(V0):
            v = bm.verts.new(L2M(p))
            for g, w in peso_de(P0[i][0]).items():
                v[dl][g] = w
            mapa[i] = v; novos.append(v)
        # punho reconstruído: anéis no ângulo dos vértices do 1º anel da palma, raio do contorno do corte
        def raio_corte(ang):
            melhor = min(pts, key=lambda p: abs(math.atan2(math.sin(math.atan2(p.z - cc.z, p.x - cc.x) - ang), math.cos(math.atan2(p.z - cc.z, p.x - cc.x) - ang))))
            return math.hypot(melhor.x - cc.x, melhor.z - cc.z)
        palma0 = [mapa[i] for i in aneis0[0]]
        ang_p = [math.atan2(loc(v).z - cc.z, loc(v).x - cc.x) for v in palma0]
        def peso_corte(ang):
            v = min(laco, key=lambda q: abs(math.atan2(math.sin(math.atan2(loc(q).z - cc.z, loc(q).x - cc.x) - ang), math.cos(math.atan2(loc(q).z - cc.z, loc(q).x - cc.x) - ang))))
            return {g: w for g, w in v[dl].items() if g in braco}
        aneis_punho = []
        for (y, esc) in PUNHO:
            t = (y - CORTE) / (PUNHO[-1][0] - CORTE)
            anel = []
            for ang in ang_p:
                r = raio_corte(ang) * esc
                v = bm.verts.new(T @ Vector((cc.x + r * math.cos(ang), y, cc.z + r * math.sin(ang))))
                pc = peso_corte(ang); s = sum(pc.values()) or 1.0
                H = gi[f"mixamorig:{lado}Hand"]
                for g, w in pc.items():
                    v[dl][g] = (w / s) * (1 - t) + (t if g == H else 0.0)
                if H not in pc:
                    v[dl][H] = t
                anel.append(v); novos.append(v)
            aneis_punho.append(anel)
        faces_novas = []
        def nova_face(vs, ref_local, uv):
            try:
                f = bm.faces.new(vs)
            except ValueError:
                return None
            f.smooth = suave
            f.material_index = 0
            f.normal_update()
            ref = T @ Vector((ref_local.x * sx, ref_local.y, ref_local.z)) if ref_local is not None else None
            faces_novas.append((f, ref, uv))
            return f
        # faces da mão
        for (idx, ref, uv) in F0:
            nova_face([mapa[i] for i in idx], ref, uv)
        # punho: corte → anéis → 1º anel da palma
        seq = aneis_punho + [palma0]
        for r in range(len(seq) - 1):
            a, b = seq[r], seq[r + 1]
            yr = (loc(a[0]).y + loc(b[0]).y) * 0.5
            n = len(a)
            for i in range(n):
                j = (i + 1) % n
                uv = "bege" if r < len(seq) - 2 else "pele"
                nova_face([a[i], a[j], b[j], b[i]], Vector((cc.x * sx, yr, cc.z)), uv)
        # ziper: laço do corte (n vértices) ↔ 1º anel do punho (18), por ângulo
        A = sorted(laco, key=lambda v: math.atan2(loc(v).z - cc.z, loc(v).x - cc.x))
        Bn = sorted(aneis_punho[0], key=lambda v: math.atan2(loc(v).z - cc.z, loc(v).x - cc.x))
        angA = [math.atan2(loc(v).z - cc.z, loc(v).x - cc.x) for v in A]
        angB = [math.atan2(loc(v).z - cc.z, loc(v).x - cc.x) for v in Bn]
        i = j = 0; nA, nB = len(A), len(Bn)
        ref_z = Vector((cc.x * sx, (CORTE + PUNHO[0][0]) * 0.5, cc.z))
        while i < nA or j < nB:
            a0, a1 = A[i % nA], A[(i + 1) % nA]
            b0_, b1 = Bn[j % nB], Bn[(j + 1) % nB]
            ta = angA[(i + 1) % nA] + (2 * math.pi if i + 1 >= nA else 0)
            tb = angB[(j + 1) % nB] + (2 * math.pi if j + 1 >= nB else 0)
            if j >= nB or (i < nA and ta <= tb):
                nova_face([a0, a1, b0_], ref_z, "bege"); i += 1
            else:
                nova_face([a0, b1, b0_], ref_z, "bege"); j += 1
        # normais para fora e UVs
        for (f, ref, uv) in faces_novas:
            if ref is not None:
                c = f.calc_center_median()
                if f.normal.dot(c - ref) < 0:
                    f.normal_flip()
            for l in f.loops:
                l[uvl].uv = UV_PELE if uv == "pele" else uv_bege
        # 3. ossos dos dedos (no espaço da armadura)
        A2 = arm.matrix_world.inverted() @ B
        ossos_novos[lado] = []
        for nome, (juntas, dirs, eixo) in esq0.items():
            for k in range(3):
                h = Vector((juntas[k].x * sx, juntas[k].y, juntas[k].z))
                t_ = Vector((juntas[k + 1].x * sx, juntas[k + 1].y, juntas[k + 1].z))
                ex = Vector((eixo.x, eixo.y * sx, eixo.z * sx)) if sx < 0 else eixo
                ossos_novos[lado].append((f"mixamorig:{lado}Hand{nome}{k + 1}", A2 @ h, A2 @ t_, (A2.to_3x3() @ ex).normalized(), k))
        relat[lado] = {"faces_antigas_removidas": n_velhas, "laco_corte": len(laco), "faces_novas": len(faces_novas), "vertices_novos": len(novos)}
    bm.to_mesh(me.data); bm.free()
    me.data.update()
    # ossos
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for lado, lista in ossos_novos.items():
        pai = None
        for (nome, h, t_, ex, k) in lista:
            b = eb.new(nome); b.head = h; b.tail = t_
            b.parent = eb[f"mixamorig:{lado}Hand"] if k == 0 else pai
            b.use_connect = k > 0
            d = (t_ - h).normalized()
            flex = (ex - d * ex.dot(d)).normalized()
            b.align_roll(flex.cross(d))
            pai = b
    bpy.ops.object.mode_set(mode="OBJECT")
    for lado, r in relat.items():
        print(lado, r)
    if BLEND:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    bpy.ops.export_scene.fbx(filepath=SAIDA, use_selection=False, object_types={"ARMATURE", "MESH"},
        add_leaf_bones=False, bake_anim=False, path_mode="COPY", embed_textures=True,
        axis_forward="-Z", axis_up="Y", primary_bone_axis="Y", secondary_bone_axis="X",
        use_armature_deform_only=False, mesh_smooth_type="FACE", apply_scale_options="FBX_SCALE_ALL")
    print("exportado", SAIDA)


main()
