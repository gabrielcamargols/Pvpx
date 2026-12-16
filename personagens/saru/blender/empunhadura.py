# Pose de empunhadura do Saru (Blender 5.3), sobre a mão reconstruída (reconstroi_maos.py):
#   python (módulo bpy) personagens/saru/blender/empunhadura.py -- <saru_maos.blend> <saida.json>
# No quadro do osso da mão (Y do pulso às pontas, palma em +Z), a haste (raio 0,033 m no modelo = 0,028 m no
# jogo ÷ escala 1,6/1,9) atravessa a palma ao longo de X, encostada nela (folga FOLGA) junto à base dos dedos.
# Cada dedo e o polegar fecham por subida de coordenadas: tenta dobrar mais a base, o meio e a ponta, de 2,5°
# em 2,5°, enquanto nenhum vértice do dedo entra na madeira; para quando nenhuma junta consegue fechar mais.
import bpy, sys, math, json
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BLEND = argv[0] if argv else "/tmp/m2/saru_maos.blend"
SAIDA = argv[1] if len(argv) > 1 else "/tmp/m2/empunhadura.json"
R = 0.033
FOLGA = 0.003
PASSO = 2.5
LIMITE = {"Thumb": (60.0, 80.0, 75.0), "Index": (85.0, 95.0, 75.0), "Middle": (85.0, 95.0, 75.0),
          "Ring": (85.0, 95.0, 75.0), "Pinky": (85.0, 95.0, 75.0)}
DEDOS = list(LIMITE)
Y_HASTES = (0.150, 0.160, 0.170, 0.180, 0.190)   # ao longo da dobra da base dos dedos (fim da palma em y = 0,150)
INCLINA = 0.18                   # a haste cruza a palma na diagonal: mais alta do lado do indicador

bpy.ops.wm.open_mainfile(filepath=BLEND)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
me = [o for o in bpy.data.objects if o.type == "MESH"][0]
gi = {g.index: g.name for g in me.vertex_groups}
dom = [gi[max(v.groups, key=lambda g: g.weight).group] if v.groups else "" for v in me.data.vertices]


def vertices():
    dg = bpy.context.evaluated_depsgraph_get()
    ev = me.evaluated_get(dg)
    m = ev.to_mesh()
    V = np.array([(me.matrix_world @ v.co)[:] for v in m.vertices])
    ev.to_mesh_clear()
    return V


def zerar():
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0, 0, 0)


def dobrar(lado, f, ang):
    for k, a in enumerate(ang):
        arm.pose.bones[f"mixamorig:{lado}Hand{f}{k + 1}"].rotation_euler = (math.radians(a), 0, 0)


def no_quadro(V, B):
    Bi = np.array(B.inverted())
    return (Bi @ np.c_[V, np.ones(len(V))].T).T[:, :3]


EIXO = np.array([1.0, 0.0, 0.0])


def dist_eixo(P, c):
    q = P - np.array([0.0, c[0], c[1]])
    return np.linalg.norm(q - np.outer(q @ EIXO, EIXO), axis=1)


resultado = {}
for lado in ["Left", "Right"]:
    B = arm.matrix_world @ arm.data.bones[f"mixamorig:{lado}Hand"].matrix_local
    # mão esquerda: indicador em -X → a haste sobe (+Y) para -X; na direita (espelhada), para +X
    EIXO = np.array([1.0, -INCLINA if lado == "Left" else INCLINA, 0.0]); EIXO /= np.linalg.norm(EIXO)
    zerar(); bpy.context.view_layer.update()
    V = no_quadro(vertices(), B)
    # palma: osso da mão e a base dos dedos (não se mexe muito com a empunhadura)
    palma = np.array([dom[i] == f"mixamorig:{lado}Hand" for i in range(len(V))])
    Pp = V[palma & (np.abs(V[:, 0]) < 0.07) & (V[:, 1] > 0.06)]
    idx = {f: np.array([dom[i].startswith(f"mixamorig:{lado}Hand{f}") for i in range(len(V))]) for f in DEDOS}
    u = np.array([0.0, -1.0, 0.0]); u = u - EIXO * (u @ EIXO); u /= np.linalg.norm(u)
    w = np.cross(EIXO, u)
    poses = {}

    def pose_dedo(f, ang):
        chave = (f, tuple(ang))
        if chave not in poses:
            zerar(); dobrar(lado, f, ang); bpy.context.view_layer.update()
            W = no_quadro(vertices(), B)[idx[f]]
            poses[chave] = W[np.abs(W[:, 0]) < 0.2]
        return poses[chave]

    def cobertura(W, c):
        q = W - np.array([0.0, c[0], c[1]])
        d = np.linalg.norm(q - np.outer(q @ EIXO, EIXO), axis=1) - R
        perto = q[d < 0.009]
        if len(perto) == 0:
            return 0, d.min()
        ang = np.degrees(np.arctan2(perto @ w, perto @ u))
        return len(set((ang // 15).astype(int))) * 15, d.min()

    escolha = None
    # apoio da haste: palma e a primeira falange dos dedos em repouso (a haste deita sobre elas)
    base1 = np.array([dom[i].startswith(f"mixamorig:{lado}Hand") and dom[i].endswith("1") and "Thumb" not in dom[i]
                      for i in range(len(V))])
    Pa = np.vstack([Pp, V[base1]])
    for y in Y_HASTES:
        z = 0.0
        while dist_eixo(Pa, (y, z)).min() < R + FOLGA + 0.001:
            z += 0.0005
        c = (float(y), float(z))
        angulos = {}; total = 0; vaos = {}
        for f in DEDOS:
            lim = LIMITE[f]; melhor = None
            for a1 in np.arange(0.0, lim[0] + 0.1, 7.5):
                for a2 in np.arange(0.0, lim[1] + 0.1, 7.5):
                    for a3 in np.arange(0.0, lim[2] + 0.1, 7.5):
                        W = pose_dedo(f, (a1, a2, a3))
                        cob, dmin = cobertura(W, c)
                        if dmin < FOLGA:
                            continue
                        nota = cob + 0.05 * (a1 + a2 + a3)
                        if melhor is None or nota > melhor[0]:
                            melhor = (nota, [float(a1), float(a2), float(a3)], cob, dmin)
            if melhor is None:            # o dedo atravessa a haste em qualquer pose: posição inválida
                total = -1e9; angulos[f] = [0.0, 0.0, 0.0]; vaos[f] = (0, -1.0)
                continue
            angulos[f] = melhor[1]; total += melhor[2]; vaos[f] = (melhor[2], melhor[3])
        print(f"  {lado} haste y={c[0]:.3f} z={c[1]:.3f}: cobertura total {total}°", {f: vaos[f][0] for f in DEDOS})
        if escolha is None or total > escolha[0]:
            escolha = (total, c, angulos, vaos)
    total, c, angulos, vaos = escolha
    for f in DEDOS:
        print(f"  {lado} {f:6s} -> {angulos[f]}  (envolve {vaos[f][0]}° da haste, a {vaos[f][1] * 1000:.1f} mm da madeira)")
    zerar(); bpy.context.view_layer.update()
    print(lado, "haste em y=%.3f z=%.3f (palma a %.1f mm)" % (c[0], c[1], (dist_eixo(Pp, c).min() - R) * 1000))
    resultado[lado] = {"centro": [0.0, c[0], c[1]], "eixo": [round(float(x), 4) for x in EIXO], "raio": R, "dedos": angulos}
json.dump(resultado, open(SAIDA, "w"), indent=1)
print("salvo", SAIDA)
