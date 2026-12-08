# Verificadores de terceiros

Copiados sem alteração de https://github.com/gamedev-skills/awesome-gamedev-agent-skills
(commit 38c4a02, licença Apache 2.0; ver `LICENSE` e `NOTICE` nesta pasta).
A pasta tem `.gdignore`, então o Godot não importa nem exporta estes arquivos.

| Arquivo | Skill | O que faz |
|---|---|---|
| `check_godot_project.py` | godot-nodes-scenes | Referências quebradas: caminhos `res://`, maiúsculas, uids, ExtResource/SubResource, `parent=`, conexões, cena principal, autoloads |
| `check_scripts_compile.gd` | godot-gdscript | Todo `.gd` do projeto compila (com autoloads e `class_name` registrados) |
| `check_3d_scene.gd` | godot-3d-essentials | Câmera atual, luzes, ambiente e malhas visíveis numa cena 3D |

Como rodar (da pasta do projeto; num clone novo, rode o `--import` antes):

```
python3 tools/terceiros/check_godot_project.py .
godot --headless --path . --import
godot --headless --path . --script res://tools/terceiros/check_scripts_compile.gd
godot --headless --path . --script res://tools/terceiros/check_3d_scene.gd -- res://cenas/main.tscn --auto=treino --p1=pantera --p2=golem --bot1
```

Sobre o `check_3d_scene.gd` no PvPx: ele aponta como problema toda malha que está "atrás da
câmera" no instante da checagem. Na arena em terceira pessoa a câmera gira 360°, então o muro
e as árvores atrás do jogador aparecem nessa lista sem ser defeito. Os demais itens (câmera,
luz, ambiente, malha vazia, cull_mask, alcance) precisam passar.
