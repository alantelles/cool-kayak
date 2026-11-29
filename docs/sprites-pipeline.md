# Como os modelos FBX viraram sprites

Os modelos 3D low poly do pacote da Alstra Infinite (`_assets_src/*.fbx` + `PolyPackBoats.png`) são convertidos em sprites 2D pelo próprio Godot, sem Blender. O script é [`tools/bake_sprites.gd`](../tools/bake_sprites.gd).

## Visão geral

```
_assets_src/*.fbx ──(importação do Godot)──> cena 3D num SubViewport
        └─ câmera ortográfica + luz fixa ──> foto por ângulo ──> limpeza ──> sprites/*.png
                                                                         └─> usados em scripts/main3d.gd
```

## Passo a passo

1. **Importar os FBX.** Rodar `godot --headless --path . --import`. O Godot 4 lê `.fbx` direto e aplica a textura `PolyPackBoats.png` automaticamente. `_assets_src/` está no `.gitignore` (a licença proíbe redistribuir os modelos).

2. **Montar um estúdio de fotografia** (função `_setup`):
   - um `SubViewport` com fundo transparente, sem antialiasing (para manter o pixel nítido) e mundo 3D próprio;
   - luz ambiente suave e uma luz direcional fixa, igual em todos os quadros;
   - uma `Camera3D` ortográfica (sem perspectiva), com inclinação (pitch) e tamanho de enquadramento fixos. Como o tamanho é igual para todos os modelos, **a escala relativa entre barcos é preservada** (o barco grande sai maior que o caiaque).

3. **Posicionar cada modelo.** O modelo é centralizado em x/z pela sua caixa delimitadora (AABB). Em y, a "linha d'água" fica a 15% da altura acima do fundo do casco, assim o casco aparece um pouco afundado. Todos os modelos têm a proa em +Z.

4. **Girar e fotografar.** Para cada ângulo, o modelo gira em torno do eixo Y e o script captura a imagem do viewport (`_capture`). Duas esperas de `frame_post_draw` garantem que o quadro já foi desenhado.

5. **Limpar a imagem** (função `_clean`), para ficar com cara de 16 bits:
   - o alfa vira binário (0 ou 1), eliminando as bordas suaves;
   - cada pixel transparente vizinho de um opaco recebe um **contorno escuro de 1 px**.

6. **Salvar** em `sprites/` como PNG.

## Os dois modos

| Modo | Comando | Saída |
|---|---|---|
| `world` | `godot --path . --resolution 200x200 -s tools/bake_sprites.gd -- world <pasta_absoluta>` | `Nome_00.png` … `Nome_15.png` para cada modelo: 16 direções, célula de 64 px, câmera a 12° |
| `player` | `godot --path . --resolution 200x200 -s tools/bake_sprites.gd -- player <pasta_absoluta>` | `Player_y{0..4}_p{0..4}.png`: caiaque visto de trás com remo, 5 giros × 5 poses de remada, célula de 96 px, câmera a 30° |

A janela precisa existir (o modo `--headless` não renderiza), mas é bem pequena e fecha sozinha. Roda na Intel HD 2000 em modo Compatibility.

### Modo `world`
- **Modelos:** `KayakV1`, `KayakV2`, `JetskiV1`, `Fisher_Boat`, `Scout_Boat`, `Speed_Boat`, `Wood_BoatV1`, `Wood_BoatV2`.
- **Quadro 0:** proa virada para a câmera. O índice cresce girando a proa para a direita da tela (4 = para a direita, 8 = de costas, 12 = para a esquerda).
- **Escala:** enquadramento ortográfico de 9,14 m por 64 px, ou seja, cerca de 7 px por metro.

### Modo `player`
- **Cena:** `KayakV1` mais o `Paddle.fbx`, atravessado sobre o casco.
- **Giro (y):** o casco gira ±10° por passo, visto de trás (popa). Na tela, isso inclina o caiaque ao virar.
- **Pose (p):** o remo inclina ±14° por passo, para simular a remada.
- **Enquadramento:** 6,1 m por 96 px, ou cerca de 15,7 px por metro.

## Como o jogo usa os sprites

Em [`scripts/main3d.gd`](../scripts/main3d.gd):

- **Escolha do quadro** (`_sprite_frame`): o ângulo é `atan2(vr, -vf)`, onde `vf` e `vr` são a velocidade do obstáculo ao longo da câmera (frente e direita). O resultado é dividido em 16 fatias. Parado, o obstáculo usa uma direção aleatória fixa (`facing`).
- **Tamanho na tela** (`_draw_sprite_obstacle`): `64 * UNITS_PER_PIXEL * escala_da_projeção`. O ponto de ancoragem é `SPRITE_ANCHOR_Y`, a linha d'água dentro da célula.
- **Jogador** (`_player_tex`): o giro (`turn_vel`) escolhe `y`, e `paddle_anim` escolhe `p`.
- **Virada do caiaque** (`_draw_capsized`): reaproveita o sprite do jogador, achatando em x e escurecendo quando está de cabeça para baixo.
- **Pixel art:** o nó principal usa `TEXTURE_FILTER_NEAREST`.

## Constantes que precisam ficar iguais nos dois lados

| No script de geração (`bake_sprites.gd`) | No jogo (`main3d.gd`) |
|---|---|
| célula 64 px / 96 px | `SPRITE_CELL` / `PLAYER_CELL` |
| posição da linha d'água (câmera a 12°, y central 1,5 m) | `SPRITE_ANCHOR_Y` |
| posição da linha d'água (câmera a 30°, y central 0,8 m) | `PLAYER_ANCHOR_Y` |
| 16 ângulos | `SPRITE_ANGLES` |

Se mudar a resolução, a inclinação da câmera ou o enquadramento, recalcule a âncora: `centro_da_célula + y_central × cos(pitch) × pixels_por_metro`. Depois rode `godot --headless --path . --import` e gere os sprites de novo.

## Como adicionar um novo modelo

1. Coloque o `.fbx` em `_assets_src/`.
2. Inclua o nome em `WORLD_MODELS` (em `bake_sprites.gd`) e rode o modo `world`.
3. Registre o nome em `SPRITES` (em `main3d.gd`), sob o tipo de obstáculo correspondente.
4. Rode `godot --headless --path . --import`.

## Teste visual

[`tools/screenshot.gd`](../tools/screenshot.gd) abre a fase, posiciona alguns obstáculos à frente e salva capturas, incluindo uma da virada do caiaque:

```
godot --path . --resolution 512x448 -s tools/screenshot.gd -- <pasta_absoluta>
```

## Licença

Os modelos são de uso livre, inclusive comercial, **com crédito** (ver [CREDITS.md](../CREDITS.md)). Revenda e redistribuição são proibidas, por isso `_assets_src/` não vai para o Git. Apenas os sprites gerados ficam no projeto.
