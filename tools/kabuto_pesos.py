"""Alinha a malha do Kabuto novo (fontes/Kabuto_novo.fbx, sem rig) ao esqueleto do Kabuto antigo e copia os pesos de pele.
Passos: 1) godot --headless --script res://tools/kabuto_dump.gd  (grava /tmp/kb/*.bin; precisa do FBX no projeto)
        2) python3 tools/kabuto_pesos.py                          (alinhamento + pesos → /tmp/kb/al_*.bin)
        3) godot --headless --script res://tools/montar_kabuto_novo.gd  (grava assets/kabuto/kabuto_novo.res)
Alinhamento: giro de +90° em Y (o modelo olha para +X; o jogo, para -Z), escala uniforme e deslocamentos escolhidos
por menor distância média até a carapaça antiga. Pesos: 10 vértices antigos mais próximos, ponderados por 1/d²."""
import numpy as np
from scipy.spatial import cKDTree
D = '/tmp/kb/'
V = np.fromfile(D + 'new_v.bin', dtype=np.float32).reshape(-1, 3)
N = np.fromfile(D + 'new_n.bin', dtype=np.float32).reshape(-1, 3)
old = [np.fromfile(D + f'old{k}_v.bin', dtype=np.float32).reshape(-1, 3) for k in range(4)]
OB = np.vstack([np.fromfile(D + f'old{k}_b.bin', dtype=np.int32).reshape(-1, 4) for k in range(4)])
OW = np.vstack([np.fromfile(D + f'old{k}_w.bin', dtype=np.float32).reshape(-1, 4) for k in range(4)])
R = np.stack([V[:, 2], V[:, 1], -V[:, 0]], 1)
tree = cKDTree(old[0])
idx = np.random.RandomState(1).choice(len(R), 4000, replace=False)
best = None
for s in np.linspace(2.8, 3.5, 15):
    for dz in np.linspace(-0.5, 0.5, 21):
        for dy in np.linspace(-0.2, 0.3, 11):
            P = R[idx] * s
            P[:, 1] += -R[:, 1].min() * s + dy
            P[:, 2] += dz
            c = np.mean(np.minimum(tree.query(P)[0], 0.5))
            if best is None or c < best[0]:
                best = (c, s, dz, dy)
_, s, dz, dy = best
P = (R * s).astype(np.float32)
P[:, 1] += -R[:, 1].min() * s + dy
P[:, 2] += dz
Nn = np.stack([N[:, 2], N[:, 1], -N[:, 0]], 1).astype(np.float32)
OV = np.vstack(old)
d, ix = cKDTree(OV).query(P, k=10)
acc = np.zeros((len(P), int(OB.max()) + 1), dtype=np.float32)
wd = 1.0 / (d + 0.03) ** 2
for j in range(10):
    for c in range(4):
        np.add.at(acc, (np.arange(len(P)), OB[ix[:, j], c]), wd[:, j] * OW[ix[:, j], c])
# um osso só influencia vértices perto dele (evita que o quadril puxe a mão e vice-versa): corta ossos a mais de
# RAIO do segmento osso→filhos. Corrige as "hastes" entre a mão e a coxa no A-pose.
sk = [l.split() for l in open(D + 'skel.txt').read().strip().split('\n')]
pos = {l[0]: np.array(l[2:5], dtype=np.float32) for l in sk}
filhos = {}
for l in sk:
    filhos.setdefault(l[1], []).append(l[0])
acc0 = acc.copy()
nomes0 = open(D + 'skin_names.txt').read().split('\n')
GRANDES = {'Raiz': 9.0, 'Quadril': 0.9, 'Coluna': 0.9, 'Peito': 0.9, 'Cabeca': 0.8}
for i, nm in enumerate(nomes0):
    a = pos[nm]
    fs = [pos[f] for f in filhos.get(nm, [])] or [a + np.array([0, -0.15, 0], dtype=np.float32)]
    dmin = np.full(len(P), 9e9, dtype=np.float32)
    for b in fs:
        ab = b - a
        t = np.clip(((P - a) @ ab) / max(float(ab @ ab), 1e-6), 0, 1)
        dmin = np.minimum(dmin, np.linalg.norm(P - (a + t[:, None] * ab), axis=1))
    acc[dmin > GRANDES.get(nm, 0.55), i] = 0
vazio = acc.sum(1) <= 0
# vértices longe de qualquer osso (garras compridas, pontas finas): herdam os pesos do vizinho mais próximo na malha
I = np.fromfile(D + 'new_i.bin', dtype=np.int32).reshape(-1, 3)
src = np.concatenate([I[:, 0], I[:, 1], I[:, 2], I[:, 1], I[:, 2], I[:, 0]])
dst = np.concatenate([I[:, 1], I[:, 2], I[:, 0], I[:, 0], I[:, 1], I[:, 2]])
pronto = ~vazio
for _ in range(400):
    m = pronto[src] & ~pronto[dst]
    if not m.any():
        break
    acc[dst[m]] = acc[src[m]]
    pronto[dst[m]] = True
acc[~pronto] = acc0[~pronto]
print('vértices sem osso perto:', int(vazio.sum()))
# vizinhança no esqueleto: só o osso dominante, o pai, os filhos e os irmãos podem dividir peso (sem puxões entre mão e quadril)
pai = {l[0]: l[1] for l in sk}
perm = np.zeros_like(acc, dtype=bool)
for i, nm in enumerate(nomes0):
    ok = {nm, pai[nm]} | set(filhos.get(nm, [])) | set(filhos.get(pai[nm], []))
    perm[:, i] = False
dom = acc.argmax(1)
for i, nm in enumerate(nomes0):
    ok = {nm, pai[nm]} | set(filhos.get(nm, [])) | set(filhos.get(pai[nm], []))
    linhas = dom == i
    for j, nj in enumerate(nomes0):
        if nj not in ok:
            acc[linhas, j] = 0
# mãos rígidas: as garras do modelo novo não têm dedos separados; os ossos dos dedos (que curvam nas animações) entram no osso da mão
nomes = open(D + 'skin_names.txt').read().split('\n')   # gerado por tools/kabuto_dump.gd (nomes do Skin)
for i, nm in enumerate(nomes):
    base, _, lado = nm.rpartition('.')
    if lado in ('L', 'R') and base.split('_')[0] in ('Anelar', 'Indicador', 'Medio', 'Minimo', 'Polegar'):
        acc[:, nomes.index('Mao.' + lado)] += acc[:, i]
        acc[:, i] = 0
top = np.argsort(-acc, axis=1)[:, :4]
w = np.take_along_axis(acc, top, 1)
w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
P.tofile(D + 'al_v.bin'); Nn.tofile(D + 'al_n.bin')
top.astype(np.int32).tofile(D + 'al_b.bin'); w.astype(np.float32).tofile(D + 'al_w.bin')

# o modelo novo tem os punhos encostados/soldados no quadril; com o braço se movendo esses triângulos esticam (hastes escuras).
# Remove triângulos que ligam mão/antebraço a quadril/coxa/coluna.
nm_dom = np.array([nomes[i] for i in top[:, 0]])
braco = np.isin(nm_dom, ['Mao.L', 'Mao.R', 'Antebraco.L', 'Antebraco.R'])
tronco = np.isin(nm_dom, ['Quadril', 'Raiz', 'Coluna', 'Coxa.L', 'Coxa.R', 'Canela.L', 'Canela.R', 'Tira_1', 'Tira_2', 'Tira_3'])
tb = braco[I].any(1) & tronco[I].any(1)
I = I[~tb]
# fragmentos pequenos que ficaram soltos viram peças rígidas presas ao osso dominante do fragmento
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
g = coo_matrix((np.ones(len(I) * 2), (np.concatenate([I[:, 0], I[:, 1]]), np.concatenate([I[:, 1], I[:, 2]]))), shape=(len(P), len(P)))
nc, lab = connected_components(g, directed=False)
usados = np.zeros(len(P), bool); usados[I.ravel()] = True
nm_all = np.array(nomes)
for c in range(nc):
    m = (lab == c) & usados
    if m.sum() == 0 or m.sum() > 60:
        continue
    cen = P[m].mean(0)
    dom_c = nm_all[top[m, 0]]
    # pecinhas das garras/punhos que ficaram com peso do quadril (soldadas a ele no modelo): vão para o osso da mão/antebraço do lado
    if abs(cen[0]) > 0.66 and cen[1] > 0.72 and (dom_c == 'Quadril').mean() > 0.5:
        lado = 'L' if cen[0] < 0 else 'R'
        osso = nomes.index(('Mao.' if cen[1] < 1.12 else 'Antebraco.') + lado)
        top[m] = 0; top[m, 0] = osso
        w[m] = 0; w[m, 0] = 1
top.astype(np.int32).tofile(D + 'al_b.bin'); w.astype(np.float32).tofile(D + 'al_w.bin')
I.astype(np.int32).tofile(D + 'al_i.bin')
print('triângulos removidos (mão soldada ao quadril):', int(tb.sum()), '; componentes:', nc)
