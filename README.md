# Dodge The Infinite Walls — Android nativo

Este repositório contém o projeto Android do jogo, implementado com `Activity`,
`View` e desenho em `Canvas` nativos. Não usa WebView, AndroidX WebKit nem
dependências de interface externas. A arte do ícone adaptativo usa o pacote de
ícones fornecido.

O app inclui os quatro níveis de dificuldade, seleção de fases, modo infinito,
obstáculos, controles por toque/deslize, sensor de inclinação, pausa, vibração,
som, recorde e gravação local do progresso. A renderização e a interface foram
portadas para Android nativo; por isso, o desenho é uma recriação nativa da
versão web, não uma reprodução pixel a pixel do Canvas do navegador.

## Compilar

Abra a raiz do repositório no Android Studio com Android SDK 36 instalado e
selecione **Build > Build APK(s)**. O arquivo gerado ficará em
`app/build/outputs/apk/debug/app-debug.apk`. Também é possível compilar com
Gradle instalado usando `gradle assembleDebug`.

O projeto define `minSdk 23` e `targetSdk 36`; não há um APK pré-compilado neste
repositório.