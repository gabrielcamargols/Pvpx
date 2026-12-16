# Pose de empunhadura do Saru (Blender 5.3), calculada sobre a malha pesada pelo rig_dedos.py:
#   python -c "import bpy" / blender -b -P personagens/saru/blender/empunhadura.py -- <saru_dedos.blend> <saida.json>
# No quadro do osso da mão (Y do pulso às pontas, palma em +Z), a haste do bastão (raio 0,033 m no modelo:
# 0,028 m no jogo ÷ escala 1,6/1,9) corre ao longo de X. Primeiro acha a posição da haste encostada na palma
# sem atravessá-la; depois, para cada dedo, o maior fechamento que ainda não entra na madeira (folga de 3 mm).
# Os três segmentos de cada dedo dobram na proporção PROP (base, meio, ponta).
import bpy, sys, math, json
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BLEND = argv[0] if argv else "/tmp/rig/saru_dedos.blend"
SAIDA = argv[1] if len(argv) > 1 else "/tmp/rig/empunhadura.json"
R = 0.033
FOLGA = 0.003
PROP = {"Thumb": (0.5, 0.9, 0.8), "Index": (0.6, 1.0, 0.8), "Middle": (0.6, 1.0, 0.8),
        "Ring": (0.6, 1.0, 0.8), "Pinky": (0.6, 1.0, 0.8)}
DEDOS = list(PROP)
T_MAX = 55.0
CENTRO = (0.149, 0.091)           # (y, z) do eixo da haste no quadro da mão                      # além disso os dedos (modelados já curvados) amassam contra a palma

bpy.ops.wm.open_mainfile(filepath=BLEND)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
me = [o for o in bpy.data.objects if o.type == "MESH"][0]
gi = {g.index: g.name for g in me.vertex_groups}
dom = [gi[max(v.groups, key=lambda g: g.weight).group] if v.groups else "" for v in me.data.vertices]


def vertices():
    dg = bpy.context.evaluated_depsgraph_get()
    ev = me.evaluated_get(dg)
    return np.array([(me.matrix_world @ v.co)[:] for v in ev.data.vertices])


def zerar():
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0, 0, 0)


def dobrar(lado, f, t):
    for k, p in enumerate(PROP[f]):
        arm.pose.bones[f"mixamorig:{lado}Hand{f}{k + 1}"].rotation_euler = (math.radians(t * p), 0, 0)


def no_quadro(V, B):
    Bi = np.array(B.inverted())
    return (Bi @ np.c_[V, np.ones(len(V))].T).T[:, :3]


def dist_eixo(P, c):
    return np.hypot(P[:, 1] - c[0], P[:, 2] - c[1])


resultado = {}
for lado in ["Left", "Right"]:
    B = arm.matrix_world @ arm.data.bones[f"mixamorig:{lado}Hand"].matrix_local
    zerar(); bpy.context.view_layer.update()
    V = no_quadro(vertices(), B)
    palma = np.array([dom[i] in (f"mixamorig:{lado}Hand", f"mixamorig:{lado}ForeArm") for i in range(len(V))])
    faixa = (np.abs(V[:, 0]) < 0.08)
    Pp = V[palma & faixa]
    # superfície da palma: mão + base dos quatro dedos (o polegar fica de fora), na faixa dos dedos
    base = np.array([dom[i] in (f"mixamorig:{lado}Hand",) or (dom[i].startswith(f"mixamorig:{lado}Hand")
                     and dom[i].endswith("1") and "Thumb" not in dom[i]) for i in range(len(V))])
    Pb = V[base & (np.abs(V[:, 0]) < 0.06)]
    # vértices de cada dedo para cada ângulo de fechamento (avaliados uma vez)
    TS = np.arange(-40.0, T_MAX + 0.1, 2.5)
    poses = {}
    for f in DEDOS:
        idx = np.array([dom[i].startswith(f"mixamorig:{lado}Hand{f}") for i in range(len(V))])
        poses[f] = []
        for t in TS:
            zerar(); dobrar(lado, f, t); bpy.context.view_layer.update()
            W = no_quadro(vertices(), B)[idx]
            poses[f].append(W[np.abs(W[:, 0]) < 0.16])
    # posição da haste: todos os dedos cabem sem atravessar; palma o mais perto possível; dedos fechados
    melhor = None
    for y in np.arange(0.12, 0.175, 0.003):
        for z in np.arange(0.05, 0.14, 0.003):
            dp = dist_eixo(Pp, (y, z)).min()
            if dp < R + FOLGA:
                continue
            ts = {}
            for f in DEDOS:
                ok = [t for t, W in zip(TS, poses[f]) if dist_eixo(W, (y, z)).min() >= R + FOLGA]
                if not ok:
                    break
                ts[f] = max(ok)
            if len(ts) < len(DEDOS):
                continue
            # quanto cada dedo fica longe da madeira no ângulo escolhido (quer encostar)
            vaos = [dist_eixo(poses[f][list(TS).index(ts[f])], (y, z)).min() - R for f in DEDOS]
            nota = (dp - R) * 3.0 + sum(vaos) + 0.002 * sum(max(0.0, -ts[f]) for f in DEDOS)
            if melhor is None or nota < melhor[0]:
                melhor = (nota, (float(y), float(z)), ts, dp, vaos)
    c = melhor[1]
    print(lado, "haste em y=%.3f z=%.3f; palma a %.1f mm da madeira" % (c[0], c[1], (melhor[3] - R) * 1000))
    angulos = {}
    for k, f in enumerate(DEDOS):
        t = float(melhor[2][f])
        angulos[f] = [round(t * p, 1) for p in PROP[f]]
        print("  %-6s fecha %5.1f -> %s, a %.1f mm da madeira" % (f, t, angulos[f], melhor[4][k] * 1000))
    zerar(); bpy.context.view_layer.update()
    resultado[lado] = {"centro": [0.0, c[0], c[1]], "eixo": [1.0, 0.0, 0.0], "raio": R, "dedos": angulos}
json.dump(resultado, open(SAIDA, "w"), indent=1)
print("salvo", SAIDA)
