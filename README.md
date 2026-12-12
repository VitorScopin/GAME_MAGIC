# Magia Sandbox

Jogo 3D de magia com liberdade total: tudo no cenário tem física, as magias se combinam
e reagem aos materiais, e o mundo é aberto para explorar. Feito em **Godot 4.7** (grátis).

![O mago](docs/img/mago-blender.png)

## Como jogar

1. Baixe o Godot 4.7 (versão padrão, não precisa da .NET): https://godotengine.org/download
2. Abra o Godot, clique em **Importar** e escolha o arquivo `project.godot` desta pasta.
3. Aperte **F5** (ou o botão ▶) para jogar.

## Controles

| Tecla | Ação |
|---|---|
| WASD / Shift / Espaço | Andar / correr / pular (e nadar). Espaço no ar = pulo duplo mágico |
| E ou Ctrl | Esquiva mágica (impulso rápido) |
| Mouse | Mirar |
| Clique esquerdo | Lançar a magia da mistura atual |
| 1 / 2 / 3 | Adicionar Fogo / Gelo / Vento à mistura (até 2) |
| Q | Limpar a mistura |
| Botão direito (segurar) | Telecinese: pegar objetos. Roda do mouse muda a distância, clique esquerdo arremessa |
| T | Avançar 1 hora (ciclo de dia e noite) |
| V | Alternar entre câmera em 3ª pessoa e 1ª pessoa |
| Roda do mouse | Zoom da câmera em 3ª pessoa (aproximando tudo vira 1ª pessoa) |
| C | Trocar o ombro da câmera em 3ª pessoa |
| F1 | Mostrar/esconder ajuda |
| Esc | Soltar o mouse |

## Magias

| Mistura | Magia | O que faz |
|---|---|---|
| Fogo | Bola de Fogo | Incendeia madeira, esquenta metal, derrete gelo |
| Gelo | Estilhaço de Gelo | Congela objetos no ar, apaga fogo |
| Vento | Rajada | Empurra tudo em cone. Mire no chão para um super pulo |
| Fogo + Fogo | Meteoro | Explosão grande que incendeia tudo em volta |
| Gelo + Gelo | Pilar de Gelo | Pilar que sobe do chão e arremessa o que estiver em cima |
| Vento + Vento | Tornado | Anda sozinho, puxa e levanta objetos |
| Fogo + Gelo | Explosão de Vapor | Explosão forte que apaga fogo e descongela |
| Fogo + Vento | Tempestade de Fogo | Cone de fogo que empurra e incendeia |
| Gelo + Vento | Nevasca | Cone que congela tudo |

## Estrutura

- `scenes/main.tscn`: cena principal (o mundo é gerado por código).
- `scripts/main.gd`: terreno, lago, floresta, área de testes e ruínas.
- `scripts/player.gd`: controle do mago, câmera, mira, pulo duplo, esquiva e telecinese.
- `scripts/wizard_model.gd`: carrega o modelo do mago e escolhe a animação certa.
- `assets/characters/wizard/wizard.glb`: modelo 3D do mago (malha, texturas, esqueleto e 9 animações).
- `tools/blender/build_wizard.py`: script do Blender que gera o `wizard.glb`.
- `tools/blender/build_nature.py`: gera árvores, arbustos e pedras (`assets/nature/`).
- `tools/textures/make_textures.py`: gera as texturas (`assets/textures/`).
- `shaders/`: terreno, água, grama, folhas e casca (com vento e efeitos de magia).
- `scripts/atmosphere.gd`: dia e noite, vento, partículas e sons do ambiente.
- `scripts/grass_field.gd`: grama e flores.

## Editar o mago no Blender

O mago é gerado por script, então dá para mudar cores, formas e animações no código:

```
blender --background --python tools/blender/build_wizard.py
```

Isso recria `assets/characters/wizard/wizard.glb`. Para ver prévias renderizadas:
`blender --background --python tools/blender/preview.py -- /tmp/previa` (ou rode com `python` se tiver o módulo `bpy`).
Você também pode abrir o `.glb` no Blender (Arquivo > Importar > glTF) e editar à mão.
- `scripts/spells.gd`: tabela de combinações e efeitos das magias.
- `scripts/magic_prop.gd`: objetos com física e materiais (madeira, pedra, metal, gelo).
- `scripts/magic_tree.gd`: árvores que queimam e caem.
- `docs/DESIGN.md`: documento de design.

## Teste automático

```
godot --headless --script res://tests/smoke_test.gd
```
Carrega o mundo, lança todas as magias e confere que nada dá erro.

`tests/screenshots.gd` tira prints do personagem (precisa de tela).
