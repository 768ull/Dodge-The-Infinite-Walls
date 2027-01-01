# Dodge The Infinite Walls — Android nativo

Este repositório contém o projeto Android do jogo. A cena 3D é renderizada com
OpenGL ES 2.0 em um `GLSurfaceView`, com malhas, z-buffer, perspectiva,
iluminação difusa/especular, fog, materiais sobrepostos, rachaduras emissivas,
tochas em camadas e obstáculos com volume. O `Canvas` é usado somente como
camada de HUD e controles nativos. Não usa WebView, AndroidX WebKit nem
dependências gráficas externas. A arte do ícone adaptativo usa o pacote de
ícones fornecido.

O app inclui os quatro níveis de dificuldade, seleção de fases, modo infinito,
obstáculos, controles por toque/deslize, sensor de inclinação, pausa, vibração,
som, recorde e gravação local do progresso. A cena e a interface foram
portadas para Android nativo; o resultado é uma recriação 3D, não uma
reprodução pixel a pixel da versão web.

## Compilar

Abra a raiz do repositório no Android Studio com Android SDK 36 instalado e
selecione **Build > Build APK(s)**. O arquivo gerado ficará em
`app/build/outputs/apk/debug/app-debug.apk`. Também é possível compilar com
Gradle instalado usando `gradle assembleDebug`.

O projeto define `minSdk 23` e `targetSdk 36`; não há um APK pré-compilado neste
repositório.