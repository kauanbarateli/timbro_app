# 32 · Build Release no uso diário

**Status:** feito, menos o uso real em `/Applications`, que é do Kauan (último critério). Evidência em [docs/evidencias/32/README.md](../evidencias/32/README.md).

Contexto: [ticket 18](18-configuracoes-arquivos-instrucoes-e-integracoes.md) (Abrir ao iniciar sessão) · [ticket 25](25-distribuicao-para-outras-pessoas.md) (`make release`) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [backlog](../BACKLOG.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** O Timbro que o Kauan usa todo dia é o build **Debug** de `build/DerivedData/Build/Products/Debug/Timbro.app`. No Debug, o código Swift roda sem otimização, inclusive o do `TimbroKit` e o do FluidAudio que roda fora dos modelos CoreML: o agrupamento das vozes (VBx), a montagem dos trechos, a decodificação do Parakeet e a fila ao vivo do ticket 28. Duas consequências:

- **Medida.** Depois de parar uma reunião de 30 min, a espera de 23,5 s é quase toda a separação de vozes (cerca de 23,4 s, ticket 28). Parte disso pode ser só falta de otimização.
- **Uso.** Fora de `/Applications`, **Abrir ao iniciar sessão** não funciona. A tela do Kauan mostra o interruptor ligado com o aviso "Fora de Aplicativos, o Timbro não abre ao iniciar sessão."

O `make install` já compila em Release, copia para `/Applications` e troca a ponte. Ele é do Kauan pelas regras.

**O que entrega.** A medida de quanto o Release ganha, por etapa, e um caminho seguro para o uso diário passar a ser o Timbro Release em `/Applications`:

- o mesmo app depois de cada integração;
- **Abrir ao iniciar sessão** funcionando;
- nenhuma gravação interrompida por uma atualização.

## Desenho

- **Medida Debug contra Release**, nos mesmos áudios sintéticos (`~/TimbroProvas/A2/sintetico`), em pares, um logo depois do outro, com a carga da máquina anotada (outras sessões rodam testes ao mesmo tempo):
  - **separação de vozes**, por etapa: carga do áudio, segmentação, embeddings e agrupamento, numa faixa longa;
  - **Parakeet por arquivo**;
  - **motor ao vivo** (a CPU do `medir-cpu.sh` do ticket 28);
  - **espera depois de parar** (`RealLive`).

  `swift test -c release` serve para o `TimbroKit`. Para o app inteiro, use o build Release do `make release` ou do `make build CONFIG=Release`, numa cópia isolada e com áudio sintético. O que for CoreML puro deve mudar pouco: registre assim mesmo.
- **Atualização segura do app instalado.** Um alvo novo (por exemplo `make update`) faz, nesta ordem:
  1. Compila em Release.
  2. Confere que o Timbro instalado não está gravando nem processando, pelos manifestos das sessões em `~/Library/Application Support/Timbro/Sessoes`, porque o `dump-state` não existe no Release. Se estiver, recusa e diz por quê.
  3. Fecha o Timbro instalado pelo PID, troca o `/Applications/Timbro.app` e o reabre pelo LaunchServices.

  A ponte segue a regra do `make install` (manifesto apontando para o executável de dentro do app). Teste com `TIMBRO_APPLICATIONS_DIR` e `HOME` descartáveis, como o `make test-host`.
- **Assinatura.** O Release instalado usa o `Signing.local.xcconfig` (Personal Team), para as permissões de microfone e de áudio do sistema ficarem associadas a um app só. Confira com `codesign` sem colar o team ID em lugar nenhum.
- **Documentação.** O AGENTS.md diz qual é o app do dia a dia, como atualizar e como conferir o estado sem o `dump-state`. Os ganchos de depuração continuam só no Debug, para os roteiros. Diga também como ficam o Debug e o Release convivendo: um bundle ID só, as preferências compartilhadas, o socket da ponte.
- **Rodar o `make install` ou o `make update` de verdade é do Kauan.** Os agentes testam só em pastas descartáveis. O orquestrador pergunta a ele, no fim, se pode rodar a atualização depois de cada integração.

**Bloqueado por.** 25 (feito). **Trilha 1 · AFK · 1 dia.** **Toca:** `Makefile`, `App/Scripts/`, os testes do `make test-host`, `project.yml` e os xcconfig, se a medida pedir um ajuste de otimização do Release, e a seção de comandos do AGENTS.md. **Não toca** o código de `TimbroKit/Processing` nem `Session.swift`: os tickets 31 e 33 andam ao mesmo tempo. Se a medida mostrar um ajuste de código, registre-o para o ticket certo.

## Critérios de aceite

- [x] A tabela Debug contra Release, por etapa, fica registrada: separação de vozes, Parakeet, CPU ao vivo e espera depois de parar. Em pares: separação de vozes de 1 h, 63 s em Debug e 22 s em Release; Parakeet, 19 s e 15 s; espera depois de parar 30 min, 52 s e 18 s; CPU gravando, igual nos dois.
- [x] `make update` (ou o nome escolhido) compila, troca e reabre o app num `TIMBRO_APPLICATIONS_DIR` descartável. Ele recusa quando um manifesto de sessão diz gravando ou processando, e quando o app em `/Applications` não é um Timbro. Também recusa pausada e, com o instalado aberto, revisão de falantes e o Claude organizando. A reabertura pelo LaunchServices foi provada com uma cópia do Release de outro identificador; o app com a identidade de verdade não foi aberto.
- [x] A ponte fica apontando para o executável de dentro do app instalado, e o `make install-host` continua recusando o manifesto do instalado.
- [x] O Release instalado (na pasta descartável) é assinado com o mesmo team do Debug quando há `Signing.local.xcconfig`, e ad hoc com aviso quando não há.
- [x] O AGENTS.md explica o app do dia a dia, a atualização e a conferência do estado no Release (`make status`).
- [x] `make test`, `make test-host` e `make lint` passam.
- [ ] **Rodar de verdade em `/Applications` é do Kauan.**

## Evidência

`docs/evidencias/32/`: a tabela de medidas com a carga da máquina, a saída dos testes da atualização na pasta descartável e `make test` e `make lint`.

**Além do pedido.** O `make run` passou a recusar com o Timbro instalado aberto: o `pkill` dele fecharia o do dia a dia, talvez no meio de uma gravação.
