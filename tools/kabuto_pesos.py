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
top = np.argsort(-acc, axis=1)[:, :4]
w = np.take_along_axis(acc, top, 1)
w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
P.tofile(D + 'al_v.bin'); Nn.tofile(D + 'al_n.bin')
top.astype(np.int32).tofile(D + 'al_b.bin'); w.astype(np.float32).tofile(D + 'al_w.bin')
