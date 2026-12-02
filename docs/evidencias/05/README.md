# Evidências do ticket 05 · Gravar o microfone e salvar um Markdown

O agente que fez o ticket trabalhou com o Kauan dormindo: sem aceitar diálogo de permissão do macOS (microfone, Documentos, Reconhecimento de Fala), sem gravação de tela e sem acessibilidade. Por isso **a evidência que o ticket pede, o `.md` de 1 minuto de fala real, ainda não existe e é a primeira coisa da seção "Para o Kauan conferir de manhã"**. Todo o resto foi verificado sem permissões, pelos arquivos desta pasta.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| `make-test.txt` | Saída do `make test`, exit 0: 90 testes do `TimbroKit` (Swift Testing) e 14 da extensão (vitest). |
| `assinatura.txt` | `codesign -dvv` do `Timbro.app` gerado: assinado com Apple Development (e-mail e team omitidos), e as quatro frases de privacidade do `Info.plist`. |
| `telas/` | As telas do painel desenhadas fora da tela em 2x (`Timbro --render-states`): `01-controles`, `02-gravando`, `03-preparando`, `04-salvo`, `05-permissao`, `06-falha` e `07-icone-gravando` (ícone branco com o ponto). |
| `comparacao-gravando.png`, `comparacao-preparando.png`, `comparacao-salvo.png` | Quadro 03 (Figma 6-97, 6-101 e 6-103), render e diferença, lado a lado em 3x. |
| `verificar-fluxo.sh` e `fluxo-com-falsos/` | O fluxo inteiro com falsos no lugar do microfone, da permissão, do motor e das pastas: `saida.txt` (estados, tamanhos do painel e item da barra de menus em cada passo), um JSON de estado por passo, `manifesto.json` e `exemplo-gerado.md`. |
| `MOTOR-PROVISORIO.md` | O motor de transcrição provisório, o que foi conferido na máquina e o que ficou sem rodar. |

O `exemplo-gerado.md` vem do transcritor combinado (duas falas sintéticas). **Não é fala real.**

## O que a verificação sem permissões prova

- **Sessão → Markdown** pelos testes (`SessionTests`): do **Iniciar** ao arquivo salvo, com fonte, relógio, permissões, transcritor e pasta de destino falsos; manifesto gravado a cada transição; progresso que nunca recua; falha do motor e da exportação com **Tentar novamente** (sem transcrever de novo quando só a exportação falhou); permissão negada e não decidida; conflito de nome virando "(2)"; arquivo-ouro do Markdown com acentos, front matter e linha em branco entre falas.
- **O app inteiro** pelo `verificar-fluxo.sh`: com `--fake-session`, o painel passa de `controls` (317×182) a `recording` (346×197), `preparing` (346×153) e `saved` (346×182), a janela cresce ancorada no ícone, o item da barra de menus troca para **Encerrar gravação**, o `.md` aparece em `Documentos/Reuniões`, e **Fechar** devolve o painel aos controles e apaga a faixa de áudio da sessão (o Markdown fica).
- **Aparência** por `telas/` e pelas comparações com o quadro: posições medidas em pixels dentro de 1 a 2 pt.

### Diferenças em relação ao quadro, de propósito

- **Fonte.** O quadro usa uma fonte de letras um pouco mais largas (cerca de 7% a 10% nos títulos). O app usa SF Pro e SF Mono, as fontes do sistema. O contador `00:12:48` bate com o quadro em 1 pt de largura.
- **Subtítulo do Gravando:** "Microfone ativo". O quadro diz "Microfone e áudio da reunião ativos"; o áudio da reunião chega nos tickets seguintes.
- **Pausa:** o botão aparece, como no quadro, mas desligado (40% de opacidade) até o ticket 07.
- **Preparando:** o subtítulo mostra a etapa de verdade: "Transcrevendo a sua voz no Mac." e depois "Salvando a reunião como Markdown." A barra é o progresso real do motor (0 a 90%) e do salvamento (90 a 100%).
- **Salvo:** mostra o nome real do arquivo, e a pasta como "Documentos / Reuniões" (o quadro usa "Revisão de produto.md" como exemplo).
- **Permissão:** o quadro 02 mostra "Permitir áudio da reunião". Esta fatia só tem o microfone, então o título é "Permitir microfone", com um link "Abrir Ajustes do Mac" a mais (por isso 198 pt de altura, contra 182).
- **Falha:** não há quadro. Segue o mesmo desenho, com título e mensagem do erro e **Tentar novamente** quando dá para repetir.
- **O chip Microfone** (menu com os dispositivos) não pode ser desenhado fora da tela: o `ImageRenderer` do SwiftUI não desenha o `Menu` do AppKit. O render `01-controles` usa um chip igual no lugar. O menu de verdade só se confere clicando.

## Para o Kauan conferir de manhã

Tudo na pasta do worktree. A primeira gravação real **vai abrir diálogos do macOS**, e só você pode aceitá-los.

```bash
make run
```

1. **Prepare a fala.** Leia em voz alta, em português, por cerca de 1 minuto, um texto neutro (um parágrafo de notícia serve). Evite assunto de trabalho: o `.md` vai para o git como evidência.
2. **Escolha o microfone.** Clique no ícone do Timbro: abre **Gravar reunião**. Clique no chip **Microfone** e escolha o dispositivo (ou deixe o padrão). Confira que o menu lista os microfones do Mac.
3. **Clique em Iniciar gravação.** O macOS pede **Microfone** para o Timbro: **Permitir**. O painel vira **Gravando**, com o contador correndo, o ícone fica branco com um ponto e o item da barra de menus mostra o ponto. Confira que, com o Firefox na frente, ele continua com o foco.
4. **Fale por 1 minuto** e clique em **Encerrar gravação**. Aparece **Preparando transcrição**, com a barra andando.
5. Na primeira exportação, o macOS pode pedir acesso à pasta **Documentos**: **Permitir**. Pode pedir também **Reconhecimento de Fala** (veja `MOTOR-PROVISORIO.md`).
6. O painel vira **Transcrição salva**, com o nome do arquivo e "Documentos / Reuniões". Clique em **Ver destino**: o Finder abre com o arquivo selecionado.
7. **Confira o arquivo**:

   ```bash
   cat "$(ls -t ~/Documents/Reuniões/*.md | head -1)"
   ```

   Procure: front matter entre `---` com `timbro`, `sessao`, `data`, `duracao`, `origem: Microfone`, `falantes: [Você]`; o título `# Reunião de DD-MM-AAAA HHhMM`; uma linha por fala no formato `**00:00:07 · Você** texto`, com uma linha em branco entre falas; acentos e cedilhas corretos; a duração perto de 1 minuto.
8. **Guarde a evidência**, se o conteúdo puder ir para o git:

   ```bash
   cp "$(ls -t ~/Documents/Reuniões/*.md | head -1)" docs/evidencias/05/fala-real-1min.md
   ```

9. **Capturas** (o agente não tem gravação de tela): ⇧⌘5, e salve em `docs/evidencias/05/` o painel **Gravando**, **Preparando transcrição** e **Transcrição salva**.
10. **Microfone negado.** Zere a permissão e tente de novo:

    ```bash
    tccutil reset Microphone com.kauanbarateli.timbro
    ```

    Clique em **Iniciar gravação** e responda **Não permitir**: o painel vira **Permitir microfone**. **Abrir Ajustes do Mac** abre Privacidade e Segurança → Microfone. Ligue o Timbro lá e clique em **Tentar novamente**: a gravação começa.
11. **Se a transcrição falhar**, o painel mostra a causa e **Tentar novamente**; a faixa fica guardada em `~/Library/Application Support/Timbro/Sessoes/`. Anote a mensagem exata. Para ver o detalhe técnico (textos e caminhos são privados no log):

    ```bash
    log stream --level debug --predicate 'subsystem == "com.kauanbarateli.timbro"'
    ```

Ao terminar, pode apagar o que sobrou de teste em `~/Library/Application Support/Timbro/Sessoes/`.

## Reproduzir o que o agente rodou

```bash
make test
make lint
make build
docs/evidencias/05/verificar-fluxo.sh        # o fluxo inteiro com falsos, uns 20 s; feche o Timbro antes
build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro --render-states /tmp/telas 2
```

## O que a verificação sem permissões não cobre

- **Microfone de verdade dentro do Timbro.app.** O caminho de captura (AVAudioEngine, conversão para 16 kHz mono, arquivo CAF) foi exercitado pela linha de comando, onde a permissão já estava concedida, e pelos testes do conversor e do escritor de faixa. O diálogo e o fluxo de permissão do **app** só você vê.
- **O motor `SpeechTranscriber` com fala real**, e se ele pede Reconhecimento de Fala. Ver `MOTOR-PROVISORIO.md`.
- **O diálogo de Documentos** na primeira exportação.
- **Cliques reais do mouse**, em especial o menu do chip Microfone (o painel nunca vira janela principal) e o foco do Firefox durante a gravação. O caminho simulado é o mesmo código, mas não é o evento real.
- **Atalhos de teclado e Esc no painel**: são do ticket 19.
