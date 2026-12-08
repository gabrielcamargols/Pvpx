#!/usr/bin/env python3
"""Verifica referências de um projeto Godot 4 sem abrir o Godot.

Uso:  python3 tools/verificar_projeto.py [pasta_do_projeto] [--json]

Checagens (seguem o passo 7 da skill godot-nodes-scenes):
  ERRO   cena principal ou autoload apontando para arquivo inexistente
  ERRO   caminho res:// inexistente ou com maiúsculas/minúsculas diferentes (Android/Linux diferenciam)
  ERRO   ExtResource("id") / SubResource("id") usado sem declaração no arquivo
  ERRO   [node ... parent="X"] apontando para um nó que não existe na cena
  ERRO   load()/preload() em .gd com caminho res:// inexistente
  AVISO  uid de um ext_resource diferente do uid real do arquivo (Godot ainda acha pelo caminho)
  AVISO  script .gd sem o arquivo .uid ao lado
Sai com código 1 se houver ERRO.
"""
import json
import os
import re
import sys

raiz = os.path.abspath(next((a for a in sys.argv[1:] if not a.startswith("--")), "."))
como_json = "--json" in sys.argv
erros, avisos = [], []
IGNORAR = {".godot", ".git", ".agent_out"}


def rel(p):
    return os.path.relpath(p, raiz).replace(os.sep, "/")


def existe_exato(res_path):
    """True se o caminho existe com a mesma grafia (maiúsculas incluídas)."""
    partes = res_path[len("res://"):].split("/")
    atual = raiz
    for parte in partes:
        if parte == "":
            continue
        try:
            nomes = os.listdir(atual)
        except OSError:
            return False, False
        if parte in nomes:
            atual = os.path.join(atual, parte)
        elif parte.lower() in [n.lower() for n in nomes]:
            return False, True   # existe, mas com outra grafia
        else:
            return False, False
    return True, False


def checar_caminho(res_path, onde):
    ok, grafia = existe_exato(res_path)
    if not ok:
        erros.append(f"{onde}: '{res_path}' " + ("existe com outra grafia de maiúsculas" if grafia else "não existe"))
    return ok


def uid_de(res_path):
    arq = os.path.join(raiz, res_path[len("res://"):])
    for lateral in (arq + ".uid",):
        if os.path.exists(lateral):
            return open(lateral, encoding="utf8").read().strip()
    if os.path.exists(arq + ".import"):
        m = re.search(r'^uid="([^"]+)"', open(arq + ".import", encoding="utf8").read(), re.M)
        if m:
            return m.group(1)
    if arq.endswith((".tscn", ".tres")) and os.path.exists(arq):
        m = re.search(r'^\[gd_(?:scene|resource)[^\]]*uid="([^"]+)"', open(arq, encoding="utf8").read(), re.M)
        if m:
            return m.group(1)
    return None


arquivos = []
for d, pastas, nomes in os.walk(raiz):
    pastas[:] = [p for p in pastas if p not in IGNORAR]
    for n in nomes:
        arquivos.append(os.path.join(d, n))

# project.godot
proj = os.path.join(raiz, "project.godot")
if not os.path.exists(proj):
    erros.append("project.godot não encontrado")
else:
    txt = open(proj, encoding="utf8").read()
    m = re.search(r'^run/main_scene="([^"]+)"', txt, re.M)
    if not m:
        erros.append("project.godot: cena principal não definida")
    else:
        checar_caminho(m.group(1), "project.godot (cena principal)")
    sec = re.search(r"^\[autoload\]\n(.*?)(?=^\[|\Z)", txt, re.M | re.S)
    if sec:
        for nome, caminho in re.findall(r'^(\w+)="\*?([^"]+)"', sec.group(1), re.M):
            checar_caminho(caminho, f"project.godot (autoload {nome})")

# cenas e recursos
for arq in arquivos:
    if not arq.endswith((".tscn", ".tres")):
        continue
    onde = rel(arq)
    txt = open(arq, encoding="utf8").read()
    ext = {}
    for linha in re.findall(r"^\[ext_resource [^\]]*\]", txt, re.M):
        id_ = re.search(r'id="([^"]+)"', linha)
        path = re.search(r'path="([^"]+)"', linha)
        uid = re.search(r'uid="([^"]+)"', linha)
        if id_:
            ext[id_.group(1)] = True
        if path and checar_caminho(path.group(1), onde) and uid:
            real = uid_de(path.group(1))
            if real and real != uid.group(1):
                avisos.append(f"{onde}: uid de '{path.group(1)}' é {real}, o arquivo diz {uid.group(1)}")
    sub = set(re.findall(r'^\[sub_resource [^\]]*id="([^"]+)"', txt, re.M))
    for id_ in re.findall(r'ExtResource\("([^"]+)"\)', txt):
        if id_ not in ext:
            erros.append(f"{onde}: ExtResource(\"{id_}\") sem [ext_resource] declarado")
    for id_ in re.findall(r'SubResource\("([^"]+)"\)', txt):
        if id_ not in sub:
            erros.append(f"{onde}: SubResource(\"{id_}\") sem [sub_resource] declarado")
    if arq.endswith(".tscn"):
        caminhos = set()
        for linha in re.findall(r"^\[node [^\]]*\]", txt, re.M):
            nome = re.search(r'name="([^"]+)"', linha).group(1)
            pai = re.search(r'parent="([^"]*)"', linha)
            if pai is None:
                caminhos.add(".")
                continue
            p = pai.group(1)
            if p != "." and p not in caminhos:
                erros.append(f"{onde}: nó '{nome}' tem parent=\"{p}\", que não existe na cena")
            caminhos.add(nome if p == "." else f"{p}/{nome}")

# scripts
for arq in arquivos:
    if not arq.endswith(".gd"):
        continue
    onde = rel(arq)
    if not os.path.exists(arq + ".uid"):
        avisos.append(f"{onde}: sem arquivo .uid (o Godot cria ao importar)")
    txt = open(arq, encoding="utf8").read()
    for c in re.findall(r'(?:pre)?load\("(res://[^"%]+)"\)', txt):
        checar_caminho(c, onde)

res = {"projeto": raiz, "erros": erros, "avisos": avisos,
       "arquivos": {"tscn": sum(a.endswith(".tscn") for a in arquivos), "tres": sum(a.endswith(".tres") for a in arquivos),
                    "gd": sum(a.endswith(".gd") for a in arquivos)}}
if como_json:
    print(json.dumps(res, ensure_ascii=False, indent=2))
else:
    for e in erros:
        print("ERRO  ", e)
    for a in avisos:
        print("AVISO ", a)
    print(f"{len(erros)} erro(s), {len(avisos)} aviso(s) — {res['arquivos']}")
sys.exit(1 if erros else 0)
