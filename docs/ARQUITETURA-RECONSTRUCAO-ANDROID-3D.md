# Dodge The Infinite Walls — arquitetura nativa em primeira pessoa

**Branch de trabalho:** `rebuild/android-3d-native`  
**Motor:** Godot 4.8-stable  
**Estado:** protótipo nativo em primeira pessoa, exportação Android validada em CI.

## 1. O que o original realmente faz

A fonte `Dodge The Infinite Walls.txt` foi executada no Chromium com Playwright. O teste abriu o menu, iniciou uma partida e acionou o desvio à esquerda. A execução terminou sem erros JavaScript.

[Ver execução automatizada do original](https://github.com/768ull/Dodge-The-Infinite-Walls/actions/runs/53198716697)

O original usa Canvas 2D e uma projeção pseudo-3D escrita em JavaScript. Não há um avatar visível correndo à frente da câmera. A tela representa o ponto de vista do jogador olhando para dentro de um corredor; os obstáculos vêm em direção à câmera, e os desvios movem, inclinam, abaixam ou elevam o próprio ponto de vista.

## 2. Decisão de reconstrução

A primeira tentativa com uma cena de meshes 3D, personagem visível e câmera atrás do jogador não correspondia à referência e foi substituída na cena principal.

A implementação atual reproduz a técnica visual do original com desenho nativo do Godot:

- Cena principal como `Control` / CanvasItem.
- Projeção em perspectiva que deriva de `getProj()` e `project()` do original.
- Corredor com teto, paredes, piso de pedra, juntas, canais de lava, pilares, tochas e brasas.
- Paredes de obstáculos desenhadas com faces de pedra e composição para passagem lateral, pulo ou abaixar.
- Câmera em primeira pessoa: sem corpo ou avatar visível.
- Deslocamento lateral, inclinação, abaixamento e arco de pulo aplicados ao ponto de vista.

Isto é renderização nativa do Godot. Não há WebView, navegador, HTML ou JavaScript no APK. Também não se usa uma cena de terceira pessoa.

## 3. Arquivos principais

- `godot/scenes/main.tscn`: cena inicial.
- `godot/scripts/first_person_game.gd`: desenho, projeção, câmera, controles, lógica e HUD.
- `godot/scripts/pattern_catalog.gd`: catálogo de fases e padrões.
- `godot/data/game_balance.json`: parâmetros e banco de 100 padrões infinitos.
- `godot/tests/smoke_test.gd`: inicialização e início de uma partida.
- `godot/tests/quality_judge.gd`: juiz automatizado de primeira pessoa e dos padrões.
- `tools/prepare_android_assets.py`: ícones Android adaptativos derivados do pacote original.

## 4. Regras do jogo preservadas

- Fases 1–11, 12–22, 23–32 e 33–50.
- Modo infinito a partir da parede 51, com 100 padrões.
- Dificuldades muito fácil, fácil, normal e insano.
- Quatro vidas nos modos aplicáveis e regra especial do muito fácil.
- Desviar à esquerda, à direita, pular e abaixar.
- Padrões móveis, lasers, espinhos, serras e totens.
- HUD, avisos de fase, pausa, recorde, continuação e salvamento local.
- Controles por tela, gesto, teclado e acelerômetro opcional.

## 5. Pipeline Android

O workflow fixa Godot 4.8, JDK 17, Android SDK API/target 37, Build Tools 37.0.0 e NDK 29.0.14206865. O APK gerado é ARM64 de depuração.

O CI executa testes Python, importa o projeto, roda o smoke test e o juiz de qualidade, exporta o APK e verifica sua assinatura, identificador do pacote e target SDK.

[Última execução aprovada do Native Android CI](https://github.com/768ull/Dodge-The-Infinite-Walls/actions/runs/53199466543)

## 6. Limites da validação

A execução original no Chromium foi observada e capturada. O projeto nativo passou no smoke test e no juiz automatizado, inclusive na verificação da câmera sem avatar e no deslocamento lateral.

Ainda é necessário testar o APK em aparelho físico. A aprovação do CI não é uma declaração de equivalência visual perfeita nem substitui a revisão de enquadramento, desempenho e controles em tela real.
