# Rig dos dedos do Saru (Blender 5.3).
#   blender -b -P personagens/saru/blender/rig_dedos.py -- <entrada.fbx> <saida.fbx> [<saida.blend>]
# (ou: python com o módulo bpy). Lê o Saru_rig.fbx original (Meshy, 22 ossos mixamorig), acrescenta 30 ossos de
# deformação nos dedos (indicador, médio, anelar e mínimo com 3 segmentos; polegar com 3: CMC, MCP e IP), filhos
# dos ossos das mãos, e pesa a malha das mãos para eles. Nomes e hierarquia dos 22 ossos originais não mudam.
#
# Coordenadas no quadro do osso da mão (metros do modelo, 1,9 m de altura): Y vai do pulso às pontas, a palma
# olha para +Z, o polegar fica em -X na mão esquerda (+X na direita, espelhada). Os dedos já vêm modelados
# meio fechados (curvam para +Z a partir de y ~ 0,19) e colados entre si, separados só por sulcos rasos;
# cada dedo ocupa uma faixa de ~3 cm em X. As cadeias abaixo seguem a linha média de cada faixa (medida nos
# cortes da malha).
import bpy, bmesh, mathutils, sys

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ENTRADA = argv[0] if len(argv) > 0 else "Saru_rig.fbx"
SAIDA = argv[1] if len(argv) > 1 else "Saru_rig_dedos.fbx"
BLEND = argv[2] if len(argv) > 2 else ""

# (x da faixa na mão esquerda, [MCP, PIP, DIP, ponta] em (y, z))
DEDOS = {
    "Index":  (-0.045, [(0.150, 0.030), (0.195, 0.050), (0.222, 0.095), (0.215, 0.145)]),
    "Middle": (-0.015, [(0.152, 0.030), (0.200, 0.050), (0.228, 0.100), (0.220, 0.155)]),
    "Ring":   (0.015,  [(0.150, 0.035), (0.195, 0.055), (0.222, 0.100), (0.212, 0.145)]),
    "Pinky":  (0.045,  [(0.145, 0.040), (0.182, 0.060), (0.203, 0.092), (0.198, 0.128)]),
}
# polegar (mão esquerda): base na palma perto do pulso, sai para -X e curva levemente para os dedos
POLEGAR = [(-0.050, 0.035, 0.025), (-0.085, 0.070, 0.035), (-0.115, 0.100, 0.045), (-0.145, 0.125, 0.055)]


def osso_mao(arm, lado):
    return arm.data.bones[f"mixamorig:{lado}Hand"]


def criar_ossos(arm):
    """Cria as cadeias dos dedos em modo de edição; devolve {lado: [nomes]}."""
    criados = {"Left": [], "Right": []}
    A = arm.matrix_world.inverted()
    quadros = {lado: arm.matrix_world @ osso_mao(arm, lado).matrix_local for lado in criados}
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for lado, B in quadros.items():
        sx = 1.0 if lado == "Left" else -1.0
        M = A @ B                                   # quadro da mão no espaço da armadura
        eixo_x = (M.to_3x3() @ mathutils.Vector((1, 0, 0))).normalized()   # eixo de flexão dos dedos
        eixo_z = (M.to_3x3() @ mathutils.Vector((0, 0, 1))).normalized()   # normal da palma
        cadeias = {f: [(sx * x, y, z) for (y, z) in pts] for f, (x, pts) in DEDOS.items()}
        cadeias["Thumb"] = [(sx * x, y, z) for (x, y, z) in POLEGAR]
        for f, pts in cadeias.items():
            pai = eb[f"mixamorig:{lado}Hand"]
            for k in range(3):
                nome = f"mixamorig:{lado}Hand{f}{k + 1}"
                b = eb.new(nome)
                b.head = M @ mathutils.Vector(pts[k])
                b.tail = M @ mathutils.Vector(pts[k + 1])
                b.parent = pai
                b.use_connect = k > 0
                b.use_deform = True
                d = (b.tail - b.head).normalized()
                if f == "Thumb":
                    flex = d.cross(eixo_z).normalized()      # o polegar fecha em direção à palma
                else:
                    flex = (eixo_x - d * eixo_x.dot(d)).normalized()
                # roll: eixo X local do osso = eixo de flexão (Blender: z = x × y)
                b.align_roll(flex.cross(d))
                pai = b
                criados[lado].append(nome)
    bpy.ops.object.mode_set(mode="OBJECT")
    return criados


def pesar_mao(arm, me, lado, nomes):
    """Pesos dos dedos por difusão de calor (pesos automáticos) só na região da mão: o peso que o vértice
    tinha no osso da mão é repartido entre a mão e os dedos; antebraço e o resto do corpo não mudam."""
    mao = f"mixamorig:{lado}Hand"
    gi = {g.name: g.index for g in me.vertex_groups}
    H = gi[mao]
    # cópia só com os vértices da mão (guarda o índice original)
    tmp = me.copy(); tmp.data = me.data.copy(); tmp.name = f"tmp_{lado}"
    bpy.context.collection.objects.link(tmp)
    tmp.modifiers.clear(); tmp.parent = None; tmp.matrix_world = me.matrix_world.copy()
    bm = bmesh.new(); bm.from_mesh(tmp.data)
    dl = bm.verts.layers.deform.active
    orig = bm.verts.layers.int.new("orig")
    for v in bm.verts:
        v[orig] = v.index
    # só a pele da mão: o osso da mão domina o vértice, ou é a transição do pulso (antebraço com bastante
    # peso de mão). Vértices de outras partes com resto de peso da mão (auto-rig) ficam como estavam.
    F = gi[f"mixamorig:{lado}ForeArm"]
    def da_mao(v):
        d = v[dl]
        if not d or d.get(H, 0.0) <= 0.0:
            return False
        dom = max(d.items(), key=lambda t: t[1])[0]
        return dom == H or (dom == F and d.get(H, 0.0) >= 0.2)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not da_mao(v)], context="VERTS")
    bm.to_mesh(tmp.data); bm.free()
    tmp.vertex_groups.clear()
    # armadura só com a mão e os dedos desse lado
    ta = arm.copy(); ta.data = arm.data.copy(); ta.name = f"tmp_arm_{lado}"
    bpy.context.collection.objects.link(ta)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ta
    bpy.ops.object.mode_set(mode="EDIT")
    manter = set(nomes) | {mao}
    for b in list(ta.data.edit_bones):
        if b.name not in manter:
            ta.data.edit_bones.remove(b)
    ta.data.edit_bones[mao].parent = None
    bpy.ops.object.mode_set(mode="OBJECT")
    tmp.select_set(True); ta.select_set(True)
    bpy.context.view_layer.objects.active = ta
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    tgi = {g.index: g.name for g in tmp.vertex_groups}
    camada = tmp.data.attributes["orig"]
    novos = {}
    for v in tmp.data.vertices:
        ws = {tgi[g.group]: g.weight for g in v.groups if g.weight > 1e-4}
        s = sum(ws.values())
        if s > 0:
            novos[camada.data[v.index].value] = {k: w / s for k, w in ws.items()}
    for n in nomes:
        if n not in gi:
            me.vertex_groups.new(name=n)
    gi = {g.name: g for g in me.vertex_groups}
    for vi, ws in novos.items():
        v = me.data.vertices[vi]
        wh = next((g.weight for g in v.groups if g.group == H), 0.0)
        if wh <= 0:
            continue
        for n, w in ws.items():
            if w * wh > 1e-3:
                gi[n].add([vi], w * wh, "REPLACE")
        if ws.get(mao, 0.0) * wh <= 1e-3:
            gi[mao].remove([vi])
    # resto de peso de outras partes (ex.: coxa, do auto-rig) na pele da mão: o gera_malha_limpa.gd já o
    # descartava porque a mão dominava o vértice; repartida a mão entre os dedos, a coxa passaria a dominar
    # e o vértice grudaria na perna. Fica só o que a limpeza mantinha (mão, dedos, antebraço, braço, ombro).
    permitidos = set(nomes) | {mao} | {f"mixamorig:{lado}{o}" for o in ("ForeArm", "Arm", "Shoulder")}
    gi2 = {g.index: g.name for g in me.vertex_groups}
    for vi in novos:
        v = me.data.vertices[vi]
        for g in list(v.groups):
            if gi2[g.group] not in permitidos:
                gi[gi2[g.group]].remove([vi])
        s = sum(g.weight for g in v.groups)
        if s > 0:
            for g in v.groups:
                g.weight /= s
    bpy.data.objects.remove(tmp); bpy.data.objects.remove(ta)
    return set(novos)


def soldar_pesos(me, so):
    """Vértices duplicados na mesma posição (costuras de UV da malha do Meshy) recebem os mesmos pesos;
    sem isso a difusão de calor trata cada cópia como uma ilha e a pele abre buracos ao dobrar o dedo."""
    gi = {g.index: g.name for g in me.vertex_groups}
    gn = {g.name: g for g in me.vertex_groups}
    grupos = {}
    for v in me.data.vertices:
        if v.index in so:
            grupos.setdefault(tuple(round(c, 5) for c in v.co), []).append(v.index)
    n = 0
    for idx in grupos.values():
        if len(idx) < 2:
            continue
        soma = {}
        for i in idx:
            for g in me.data.vertices[i].groups:
                soma[gi[g.group]] = soma.get(gi[g.group], 0.0) + g.weight / len(idx)
        for i in idx:
            for g in list(me.data.vertices[i].groups):
                if gi[g.group] not in soma:
                    gn[gi[g.group]].remove([i])
            for nome, w in soma.items():
                gn[nome].add([i], w, "REPLACE")
        n += 1
    return n


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=ENTRADA)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    me = [o for o in bpy.data.objects if o.type == "MESH"][0]
    criados = criar_ossos(arm)
    pele = set()
    for lado, nomes in criados.items():
        feitos = pesar_mao(arm, me, lado, nomes)
        pele |= feitos
        print(f"{lado}: {len(nomes)} ossos, {len(feitos)} vértices da mão repesados")
    n = soldar_pesos(me, pele)
    print(f"{n} posições com vértices duplicados soldadas")
    # sem limitar/normalizar o corpo todo: os pesos fora das mãos ficam exatamente como no original (o Godot
    # aceita até 8 influências); nas mãos o peso só foi repartido, então a soma já se mantém.
    if BLEND:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    bpy.ops.export_scene.fbx(filepath=SAIDA, use_selection=False, object_types={"ARMATURE", "MESH"},
        add_leaf_bones=False, bake_anim=False, path_mode="COPY", embed_textures=True,
        axis_forward="-Z", axis_up="Y", primary_bone_axis="Y", secondary_bone_axis="X",
        use_armature_deform_only=False, mesh_smooth_type="FACE", apply_scale_options="FBX_SCALE_ALL")
    print("exportado", SAIDA)


main()
