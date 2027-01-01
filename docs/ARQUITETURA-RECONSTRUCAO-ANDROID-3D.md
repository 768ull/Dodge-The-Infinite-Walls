# Plano de reconstrução nativa 3D — Dodge The Infinite Walls

**Estado:** especificação técnica inicial, em uma branch separada.  
**Ainda não existe projeto Godot neste repositório e nenhum APK foi compilado ou publicado.**  
**Branch:** `rebuild/android-3d-native`

## 1. Objetivo

Reconstruir o jogo como um aplicativo Android nativo, com cenas e geometria 3D reais, mantendo a identidade e as regras centrais do jogo original. O HTML/JavaScript será usado somente como referência de comportamento e conteúdo; não será incorporado ao aplicativo final, não haverá WebView e o jogo não será executado em navegador.

A reconstrução deve melhorar modelos, materiais, iluminação, partículas, cenários, obstáculos, interface e ícone sem transformar o jogo em outro produto.

## 2. Auditoria inicial do repositório

Na branch `main`, a raiz contém três arquivos:

- `Dodge The Infinite Walls.txt`: fonte HTML/CSS/JavaScript, aproximadamente 122 KB e 3.561 linhas.
- `dodge_infinite_walls_adaptive_icons_jogo.zip`: pacote de aproximadamente 1,05 MB com 24 entradas, incluindo ícones de loja, ícones PWA e recursos Android em `res/mipmap-*`, XML de adaptive icon e foreground/background.
- `README.md`: arquivo mínimo.

O código original usa um elemento `canvas` 2D e uma projeção em perspectiva feita em JavaScript. Há extrusão e sombreamento desenhados à mão, mas não há uma cena 3D real com meshes, câmera, materiais e luzes 3D. O código também gera algumas texturas proceduralmente em canvas. O pacote de ícones já contém variações destinadas ao Android; elas devem ser inspecionadas visualmente antes da atualização para evitar substituir a identidade original por um ícone genérico.

### Regras e conteúdo a preservar

- Menu principal, seleção de fases, painel de obstáculos, configurações, pausa, vitória e game over.
- Quatro fases principais: paredes 1–11, 12–22, 23–32 e 33–50.
- Modo infinito a partir da parede 51, com 100 padrões de obstáculos e variação progressiva de velocidade, intervalo e tema.
- Quatro dificuldades: muito fácil, fácil, normal e insano.
- Quatro vidas nos modos aplicáveis; regras especiais do modo muito fácil.
- Contagem de paredes desviadas, recorde, continuação e salvamento de progresso.
- Obstáculos existentes: totens/blocos, espinhos laterais, espinhos superiores, lasers, serras móveis, obstáculos baixos e variantes deslizantes.
- Ações de esquerda, direita, pulo e abaixar; controles de toque, gestos, teclado e giroscópio.
- Áudio, vibração, pausa, avisos de fase, partículas de impacto e celebração.

O salvamento atual usa `localStorage`; na versão nativa deverá ser migrado para armazenamento local do Godot em `user://`, preservando configurações, recorde e progresso.

## 3. Responsabilidade de cada tecnologia

### Godot Engine 4.8-stable — motor principal

Versão estável de referência nesta especificação: **Godot 4.8-stable**. A série 4.9 ainda está em desenvolvimento e não deve ser usada como base de produção enquanto não for estável.

Responsabilidades:

- Recriar o jogo como projeto 3D nativo com `Node3D`, `Camera3D`, meshes, materiais e luzes.
- Gerenciar fases, obstáculos, colisões, dificuldade, progressão, salvamento, áudio, animações e efeitos.
- Criar cenários de corredor em 3D e conjuntos de obstáculos reutilizáveis.
- Substituir os desenhos 2D por modelos 3D de pedra, metal, lâminas, serras, lasers, portões, pilares e elementos ambientais.
- Criar materiais PBR e iluminação compatível com dispositivos móveis; usar texturas comprimidas e níveis de detalhe quando necessários.
- Implementar partículas para brasas, poeira, faíscas, fragmentos, impactos e confetes.
- Reconstruir a interface com nós `Control` nativos do Godot, adaptada a telas de diferentes proporções.
- Manter a lógica de jogo separada da apresentação 3D para permitir testes determinísticos.

**Renderizador inicial:** Compatibility, usando OpenGL ES 3.0 no Android, para priorizar a maior compatibilidade de hardware. Isso ainda permite geometria 3D real; não significa voltar a desenhar o jogo em Canvas 2D.

Um teste comparativo opcional poderá avaliar o renderizador Mobile do Godot, que usa Vulkan, em aparelhos mais novos. Ele só será adotado como variante de alto desempenho se os testes mostrarem ganho claro; não será misturado ao renderizador OpenGL ES na mesma cena.

### Android SDK — integração e pacote Android

Responsabilidades:

- Exportar o projeto Godot como APK instalável.
- Configurar identificador do pacote, versão, orientação, permissões estritamente necessárias, assinatura e arquitetura.
- Validar inicialização, ciclo de vida, áudio, sensores, vibração, foco, pausa e retomada do aplicativo.
- Manter compatibilidade com Android recente e testar mudanças de comportamento do sistema.
- Produzir APK de instalação direta. Um AAB poderá ser gerado separadamente caso a distribuição pela Play Store seja desejada.

Baseline de SDK para a primeira configuração: Android 17 / API 37 estável. A documentação da Godot 4.8 indica OpenJDK 17 como opção recomendada e lista ferramentas Android SDK, Build Tools 37.0.0, plataforma Android 36 e NDK 29.0.14206865. As versões efetivamente instaladas deverão ficar fixadas no workflow para que a compilação seja reproduzível.

O alvo de API será atualizado quando houver uma nova versão estável apropriada. APIs de prévia/beta serão usadas para testes de compatibilidade, não como alvo de publicação antes da estabilidade e do suporte do ecossistema.

### OpenGL ES — renderização

Responsabilidade: executar a renderização 3D pelo renderizador Compatibility do Godot, com foco em OpenGL ES 3.0. Não será criado um segundo motor gráfico paralelo nem um `GLSurfaceView` independente dentro do jogo.

### LibGDX — ferramenta auxiliar, não segundo motor do APK

LibGDX não deve ser incorporado ao mesmo ciclo de renderização do Godot. Ter dois motores disputando câmera, cena, recursos e renderização aumentaria a complexidade sem benefício demonstrado.

Seu papel fica limitado a um laboratório Java independente, caso surja uma necessidade real de comparar uma simulação, validar uma fórmula de movimento ou testar uma rotina isolada. Esse laboratório não será dependência do APK e não duplicará os cenários, modelos ou a lógica oficial. Se não houver uma vantagem mensurável, LibGDX ficará fora da entrega final.

### GitHub Actions — construção e avaliação no servidor

Responsabilidades quando o projeto Godot for criado:

1. Baixar versões fixadas do Godot, templates de exportação, JDK e Android SDK.
2. Importar os recursos e validar a estrutura do projeto em modo headless.
3. Executar verificações estáticas, testes de lógica e testes de cenas.
4. Rodar simulações determinísticas para cada dificuldade e padrão de obstáculo.
5. Exportar uma compilação de teste quando essa etapa for habilitada.
6. Executar testes em emulador Android quando a infraestrutura permitir.
7. Guardar relatórios, logs, capturas de tela e vídeos como artefatos da execução.
8. Bloquear publicação quando houver falhas críticas.

O workflow inicial não publicará APK em Releases. A publicação será uma etapa posterior, depois da aprovação da qualidade e da autorização para gerar a versão instalável.

## 4. Reconstrução visual 3D

A mudança não será um filtro ou uma simples conversão de sprites. O corredor, os blocos e os obstáculos serão reconstruídos com geometria 3D, perspectiva de câmera, materiais, iluminação e animação espacial.

Direção visual:

- Corredor tridimensional com profundidade, paredes, piso, teto, pilares e elementos ambientais.
- Materiais de pedra, metal e superfícies energizadas, com relevo e desgaste moderados.
- Quatro identidades visuais de fase, preservando as paletas e sinais do original.
- Obstáculos com volume e silhueta legíveis, incluindo movimento real das serras e dos elementos deslizantes.
- Efeitos de partículas com limites de emissão e tempo de vida configurados para não prejudicar o desempenho.
- Interface redesenhada, com botões maiores, áreas de toque claras, feedback visual, estados pressionado/desabilitado e leitura adequada em telas pequenas.
- Qualidade adaptável: distância de desenho, partículas, sombras, resolução de texturas e detalhes poderão diminuir em aparelhos fracos.

A prioridade será legibilidade e resposta do jogo. Efeitos visuais não poderão esconder a abertura segura dos obstáculos ou atrasar a leitura do próximo movimento.

## 5. Avaliação automática — “juiz” do projeto

A avaliação será feita por etapas, sem considerar uma compilação bem-sucedida como prova de que o jogo está pronto.

### A. Verificação estrutural

- Projeto abre no Godot sem erros de importação.
- Cenas, scripts, texturas, modelos e recursos referenciados existem.
- Não há dependência de navegador, HTML, JavaScript ou WebView no aplicativo nativo.
- Não há arquivos ou recursos não utilizados sendo empacotados sem necessidade.

### B. Juiz de jogabilidade

- Simular cada fase e cada dificuldade com sementes aleatórias registradas.
- Cobrir todos os tipos de obstáculos e transições do modo infinito.
- Verificar que cada padrão oferece uma resposta possível e tempo suficiente para reagir.
- Verificar colisões, vidas, contagem, vitória, game over, pausa, retomada e continuação.
- Repetir testes com comandos de esquerda, direita, pulo e abaixar.
- Detectar situações impossíveis, colisões falsas, travamentos e progresso inconsistente.

### C. Juiz visual

- Gerar capturas de tela em resoluções e proporções diferentes.
- Verificar enquadramento, perspectiva, recortes, sobreposição da interface e legibilidade.
- Comparar capturas com imagens de referência aprovadas para detectar regressões.
- Inspecionar partículas, materiais, iluminação e obstáculos em cada fase.
- Guardar imagens e vídeos para revisão visual; uma avaliação automática não substitui a aprovação humana da aparência e da sensação de controle.

### D. Desempenho e estabilidade

- Medir tempo de quadro, FPS, memória, carregamento e travamentos.
- Testar redução automática de qualidade em hardware limitado.
- Verificar se o áudio, o sensor de orientação e a vibração não interrompem o jogo.
- Testar instalação, abertura, pausa, retomada e encerramento em aparelhos Android reais.

### E. Matriz Android

- Android 16 estável / API 37 como alvo principal; API 36 na matriz de compatibilidade.
- Próxima versão pública em beta para testes de compatibilidade, sem depender de APIs experimentais.
- Pelo menos um aparelho físico com GPU OpenGL ES 3.0.
- Emulador para fluxos automatizados; giroscópio, vibração, latência de toque e comportamento térmico ainda exigem validação em aparelho físico.

Cada execução do juiz deverá produzir um relatório com itens aprovados, falhas, gravidade, passos para reproduzir e capturas relevantes. Falhas críticas bloqueiam a etapa seguinte.

## 6. Ícone Android

O ZIP existente inclui recursos Android em diferentes densidades e arquivos de adaptive icon, além de imagens próprias de PWA. A variante moderna foi redesenhada a partir do rosto original e será usada como arte principal; a imagem original e os mipmaps antigos permanecem guardados para comparação. O trabalho é:

- Identificar visualmente a arte original e preservá-la como base.
- Melhorar acabamento, contraste, contorno, luz e pequenos detalhes sem trocar o símbolo principal.
- Gerar foreground e background separados para adaptive icons.
- Gerar ícone monocromático para ícones temáticos do Android.
- Gerar o ícone clássico e a imagem de loja em alta resolução.
- Instalar somente os recursos Android adequados no projeto; os ícones PWA não serão usados como ícone do APK.

Nenhuma alteração visual do ícone será aprovada sem comparar lado a lado com o original.

## 7. Etapas e critérios para avançar

1. **Base e inventário:** iniciar o projeto Godot 4.8, catalogar recursos originais e definir identificador do pacote.
2. **Protótipo 3D jogável:** corredor, câmera, movimento, um obstáculo de cada classe e colisão.
3. **Reconstrução completa:** quatro fases, modo infinito, dificuldades, progressão, menus e salvamento.
4. **Arte e áudio:** materiais, modelos, partículas, cenários, sons e interface atualizada.
5. **Juiz automatizado:** testes determinísticos, capturas, relatório e testes Android.
6. **Polimento:** corrigir falhas, desempenho, compatibilidade e ícone.
7. **Exportação Android:** gerar APK instalável e validar a assinatura e a instalação em dispositivos reais.

**Critério de conclusão:** nenhuma funcionalidade essencial do original pode ser descartada silenciosamente; o jogo deve ser realmente 3D, nativo, sem WebView, passar pelos testes críticos e ter sua qualidade visual aprovada antes da publicação.
