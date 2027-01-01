# Dodge The Infinite Walls — Android nativo 3D

Esta pasta contém a reconstrução nativa em Godot. O jogo não usa WebView, HTML, CSS ou JavaScript em tempo de execução.

## Estado

Primeiro protótipo 3D: corredor e jogador 3D, obstáculos geométricos, quatro ações, quatro fases, banco de 100 padrões infinitos, quatro dificuldades, HUD/menu, pausa, salvamento local, áudio gerado e partículas CPU.

O protótipo ainda precisa de validação visual e de jogabilidade em dispositivos físicos. Não trate esta etapa como versão final.

## Ferramentas fixadas

- Godot Engine 4.8-stable.
- Renderizador Compatibility (OpenGL ES 3.0 no Android).
- Android SDK API 37 / Build Tools 37.0.0 / NDK 29.0.14206865. API 36 também entra na matriz de compatibilidade.
- JDK 17.
- LibGDX fica fora do APK e só será usado em testes Java isolados se houver necessidade concreta.

## Preparar o ícone original

Na raiz do repositório, execute:

```sh
python tools/prepare_android_assets.py
```

Isso extrai o PNG de loja original, usa `godot/assets/dodge_icon_ai_source.png` como arte modernizada e gera os ícones adaptativos Android. O original não é sobrescrito; os mipmaps antigos ficam preservados em `assets/android_original/`.

## Abrir o projeto

Abra a pasta `godot/` no Godot 4.8-stable. A primeira cena está em `scenes/main.tscn`.

## Controles

- Esquerda / A: desviar à esquerda.
- Direita / D: desviar à direita.
- Cima / W / Espaço: pular.
- Baixo / S: abaixar.
- Tela: botões, gestos e sensores opcionais.

## Testes locais

Na raiz:

```sh
python -m unittest discover -s tests -v
```

Com Godot instalado:

```sh
godot --headless --path godot --editor --import
godot --headless --path godot --script res://tests/smoke_test.gd
```

## Exportação Android

A configuração inicial está em `godot/export_presets.cfg`. No servidor, o workflow instala as versões fixadas de Godot, JDK e Android SDK, valida o projeto e tenta exportar um APK debug como artefato de CI. Nenhuma publicação automática em GitHub Releases está ativada nesta fase.

O APK do CI só deve ser distribuído após testes em aparelho físico, revisão de controles, desempenho, ícone e assinatura.
