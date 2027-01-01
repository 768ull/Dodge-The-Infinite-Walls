# Dodge The Infinite Walls — Android nativo em primeira pessoa

A reconstrução Android usa Godot 4.8, sem WebView, sem HTML/JavaScript em tempo de execução e sem personagem visível à frente da câmera.

## Referência original executada

A fonte `Dodge The Infinite Walls.txt` foi aberta em Chromium com Playwright. O teste iniciou uma partida, registrou a visão durante o jogo e executou um desvio para a esquerda. A execução terminou sem erros JavaScript.

- [Execução original no GitHub Actions](https://github.com/768ull/Dodge-The-Infinite-Walls/actions/runs/53198716697)
- Artefato: `Dodge-The-Infinite-Walls-original-browser-reference`
- Capturas incluídas: menu, partida em primeira pessoa e câmera deslocada para a esquerda.

O jogo original desenha uma perspectiva pseudo-3D num Canvas 2D; ele não usa um personagem 3D visível nem uma câmera atrás do jogador. A reconstrução nativa mantém esse princípio visual usando o desenho CanvasItem do Godot e projeção em perspectiva.

## Implementação nativa

Cena principal: `godot/scenes/main.tscn`

Renderizador: `godot/scripts/first_person_game.gd`

A cena usa um `Control` do Godot com desenho nativo. A posição lateral, o abaixamento, o pulo e a inclinação são aplicados ao ponto de vista do jogador. As paredes se aproximam da câmera; o jogador não aparece na tela.

O corredor inclui paredes de pedra, teto, chão de lajotas, canais laterais de lava, pilares, tochas, brasas e efeitos de luz. Os obstáculos incluem rostos de pedra, espinhos, placas metálicas, lasers e serras. O objetivo é preservar a perspectiva e a composição do original, não transformá-lo num runner de terceira pessoa com meshes genéricos.

## Regras preservadas

- Quatro fases: paredes 1–11, 12–22, 23–32 e 33–50.
- Modo infinito com 100 padrões, a partir da parede 51.
- Quatro dificuldades: muito fácil, fácil, normal e insano.
- Quatro vidas nos modos aplicáveis e regra especial do modo muito fácil.
- Esquerda, direita, pular e abaixar.
- Controles por toque, gestos, teclado e acelerômetro opcional.
- HUD, pausa, recorde, continuação, salvamento local e efeitos.

## Ferramentas

- Godot Engine 4.8-stable.
- Renderização nativa de CanvasItem/Control com projeção em perspectiva.
- Android SDK / target SDK 37.
- Build Tools 37.0.0, NDK 29.0.14206865 e JDK 17.
- APK ARM64 de depuração.

LibGDX não está incorporado ao APK. Não há dois motores gráficos disputando a cena.

## Testes automatizados

O GitHub Actions executa:

1. Testes dos dados das fases e padrões.
2. Importação do projeto Godot.
3. Smoke test de inicialização e início da partida.
4. Juiz de primeira pessoa: 250 definições de parede, oito tipos de obstáculos, rotação das quatro fases, ausência de avatar visível e deslocamento da câmera.
5. Exportação do APK, verificação da assinatura, nome do pacote e target SDK.

Última validação: [Native Android CI](https://github.com/768ull/Dodge-The-Infinite-Walls/actions/runs/53199466543).

## Instalação e estado

O APK de depuração é para testes iniciais. Os testes automatizados não substituem a avaliação em aparelho físico, sobretudo de enquadramento, desempenho, toque e legibilidade da interface.
