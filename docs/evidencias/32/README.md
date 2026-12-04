# Ticket 32 · Build Release no uso diário

Evidência de 04/12/2026, num MacBook Pro com Apple M5 (10 núcleos, 16 GB), macOS 27.2.1, Xcode
27.2. Nenhum som foi tocado, nenhum microfone aberto e nenhuma sessão real lida ou alterada. Nada
foi escrito em `/Applications`, na pasta de sessões, nas preferências ou na ponte do Timbro de
verdade, e o Timbro Debug de quem usa o Mac ficou aberto o tempo todo; os conjuntos de preferências
das cópias de teste foram apagados ao fim. O áudio é sintético (`~/TimbroProvas/A2/sintetico`, fora
do git).

## Debug contra Release

Medianas de pares (a rodada em Debug e, logo depois, a mesma em Release). A máquina estava
disputada por outras sessões: a primeira passada pegou carga média de 5 a 29, a segunda, de 3 a 6.
O Debug chega a dobrar sob carga, então vale a razão dentro do par, não a comparação entre dias.
Tudo em [medidas/resumo.md](medidas/resumo.md); as rodadas, com carga, CPU em uso e testes de
outras sessões no ar, em [etapas-1](medidas/etapas-1.txt), [etapas-2](medidas/etapas-2.txt),
[espera-1](medidas/espera-1.txt), [espera-2](medidas/espera-2.txt) e [cpu](medidas/cpu.txt).

| Etapa (mediana) | Debug | Release | Debug ÷ Release | Pares com o Release mais rápido |
|---|---:|---:|---:|---:|
| **Separação de vozes, 1 h** | 63,4 s | **22,1 s** | 3,3× | 6 de 6 |
| · carga do áudio | 0,05 s | 0,07 s | 0,8× | 1 de 6 |
| · carga dos modelos | 0,12 s | 0,14 s | 1,0× | 3 de 6 |
| · segmentação ¹ | 23,2 s | 20,7 s | 1,3× | 5 de 6 |
| · embeddings ¹ | 60,3 s | 20,9 s | 3,4× | 6 de 6 |
| · agrupamento (AHC e VBx) | 1,9 s | 0,91 s | 2,2× | 6 de 6 |
| · reconstrução | 1,2 s | 0,14 s | 8,5× | 6 de 6 |
| Separação de vozes, 625 s | 10,5 s | 3,9 s | 3,0× | 6 de 6 |
| Parakeet por arquivo, 1 h | 19,4 s | 15,0 s | 1,3× | 5 de 6 |
| Parakeet por arquivo, 625 s | 3,4 s | 2,6 s | 1,4× | 5 de 6 |
| **Espera depois de parar, 30 min, ao vivo (padrão)** | 52,1 s | **17,5 s** | 3,0× | 3 de 3 |
| Espera, só ao parar (sem o ao vivo) | 77,5 s | 47,9 s | 1,4× | 3 de 3 |
| · a transcrição dela (motor da Apple, serviço do sistema) | 38,4 s | 35,2 s | 1,0× | 1 de 3 |

¹ Os dois andam ao mesmo tempo no FluidAudio, e os embeddings consomem o que a segmentação entrega.
Em Debug, os embeddings são o gargalo; em Release, terminam quase junto com a segmentação.

- **O que ganha** é o Swift em volta dos modelos: embeddings (3,4×), reconstrução (8,5×) e
  agrupamento (2,2×). O que é quase todo CoreML ou serviço do sistema muda pouco: segmentação e
  Parakeet (1,3×), transcrição da Apple e carga dos modelos (igual).
- **A espera depois de parar**, que no ao vivo é quase só a separação de vozes, cai a cerca de um
  terço. O ticket 28 mediu 23,5 s em Debug com a máquina mais quieta; hoje, a mesma medida deu 36 a
  64 s em Debug e 9 a 19 s em Release.
- **Mesmo texto:** o WER do Parakeet é idêntico nos dois (5,62% na faixa de 625 s, 5,40% na de 1 h),
  e a separação deu os mesmos grupos e turnos.
- Numa rodada em Debug sob carga, o teste opcional do ticket 28 estourou o limite dele (63,9 s
  contra 60 s). Em Release, nunca passou de 19 s.

### CPU gravando (motor ao vivo)

`medir-cpu.sh` é o roteiro do ticket 28 em pares: cópias isoladas do app com o motor da Apple de
verdade, duas faixas sintéticas com fala o tempo todo, tempo de CPU numa janela de 60 s, em % de um
núcleo. Como o Release não tem o `--fake-session`, a cópia "Release" é compilada só para a medida,
com a otimização do Release **e** os ganchos, numa pasta `.noindex` que nunca é instalada. Uma
janela em que apareceu ou sumiu serviço de fala de outra sessão foi repetida (uma vez).

| Gravação, 1ª e 2ª rodadas | Debug | Release |
|---|---:|---:|
| Ao vivo desligado, app | 4,7% e 4,2% | 3,3% e 4,1% |
| Ao vivo (padrão), app | 2,7% e 4,6% | 2,6% e 4,5% |
| Ao vivo (padrão), serviço de fala do sistema | 2,5% e 3,2% | 2,5% e 3,1% |
| **Ao vivo (padrão), juntos** | **5,2% e 7,8%** | **5,1% e 7,7%** |

**A CPU gravando não muda com o Release.** O reconhecimento roda num serviço do sistema, e o que o
app faz enquanto grava é pouco nos dois builds; as diferenças são do tamanho do ruído entre
rodadas. O ganho do Release está depois de parar.

**Como foi medido.** `medir.sh` clona os modelos (APFS) numa pasta temporária, copia
`medida/MedidaReleaseTests.swift` para os testes, roda em `swift test` (debug) e
`swift test -c release`, depois o `waitAfterStopping` do ticket 28, e apaga a cópia. Nada é
baixado. `resumir.py` gera o resumo.

## A atualização

`make update` (`App/Scripts/update-app.sh`, com `App/Scripts/app-state.py` para o que dá para saber
de fora), nesta ordem:

1. `--conferir`: recusa antes de gastar a compilação;
2. `make build CONFIG=Release`, e a compilação sai do LaunchServices;
3. confere o app instalado (existe e é o Timbro), o novo (Release, sem os ganchos de depuração,
   assinatura válida e sem perder o team do instalado) e o que o `install-app.sh` recusaria (ponte
   de outra origem, escrita), sem copiar nada;
4. confere as sessões outra vez, logo antes de fechar;
5. fecha o instalado pelo PID (`SIGTERM`; se não fechar em 15 s, desiste sem trocar);
6. troca o app e registra a ponte no executável de dentro dele (`install-app.sh`, o do
   `make install`; se falhar, reabre o antigo);
7. reabre com `open -n -g`. Se o instalado estava fechado e há outro Timbro aberto (o Debug), não
   abre um segundo e diz o que fazer.

| Recusa | Quando |
|---|---|
| Sessão gravando, pausada ou processando | sempre (`manifesto.json`) |
| Manifesto ilegível, ou pasta de sessão nova (menos de 5 min) sem ele | sempre |
| Revisão de falantes aberta | com o instalado aberto, se o manifesto mudou depois que ele abriu |
| Claude organizando (`organizacao.json` em `pending`) | com o instalado aberto; fechado, ela é retomada na abertura |
| Nada instalado, ou o que está lá não é o Timbro | sempre |
| Build com os ganchos de depuração | sempre |
| Perderia o team da assinatura (ad hoc ou outro team) | quando o instalado tem team |
| Ponte registrada que não é a do Timbro | sempre |

Sessões salvas, guardadas, com falha ou esperando a pasta de destino não impedem. Para a salva que
ainda está na tela, o script avisa que **Revisar falantes** não volta para ela depois de reabrir.

`make status` (`App/Scripts/app-status.sh`) só lê: o instalado, a assinatura (sem escrever o team),
os Timbros abertos, os estados das sessões, o veredito da atualização, para onde cada ponte aponta e
quem serve o socket.

**`make run` deixou de alcançar o instalado.** Ele reinicia o Debug com `pkill -x Timbro`, que
fecharia também o instalado, talvez no meio de uma gravação. Agora recusa com o instalado aberto,
antes de compilar e antes do `pkill`.

## Verificação

- **Testes dos scripts** ([test-host.txt](test-host.txt)): `App/Scripts/test-update-scripts.sh`,
  no `make test-host`, com um "Timbro" de mentira, pasta pessoal e `Aplicativos` descartáveis, e a
  lista de processos só dos dele. Cobre cada recusa da tabela, a atualização com o instalado aberto e
  fechado, outro Timbro aberto, um app que ignora o `SIGTERM`, a assinatura (com um `codesign` de
  mentira, sem escrever o team), o `make status`, a recusa do `make run` e que o `/Applications` e
  os manifestos de verdade não mudaram.
- **Ponta a ponta** ([verificar-atualizacao.sh](verificar-atualizacao.sh), saída em
  [atualizacao.txt](atualizacao.txt)), tudo passou:

| Parte | O que ficou provado |
|---|---|
| A · o próprio app | Uma cópia isolada do Debug, no papel do instalado, grava, pausa, processa, organiza (Claude falso), revisa e leva um `kill -9`; o `--conferir` recusa em cada estado com a mensagem certa e deixa passar depois |
| B · dois Timbros | Um segundo Timbro na mesma pasta de sessões oferece a gravação do primeiro, ainda gravando, como **Gravação interrompida**: por isso não rodar o Debug e o instalado juntos |
| C · `make update` inteiro | Release compilado, trocado num `Aplicativos` descartável; o instalado tem o mesmo team do Debug (comparado, não impresso); ponte no executável de dentro do app; o `install-host` recusa o manifesto; um build Debug é recusado; com o Debug de quem usa o Mac aberto, troca e não abre um segundo |
| D · sem o `Signing.local.xcconfig` | O build avisa, sai ad hoc, é recusado por cima do instalado com team e instala numa pasta nova com aviso |
| E · LaunchServices | Cópia do Release de outro identificador, executável e pasta pessoal: o instalado aberto é fechado pelo PID, trocado e reaberto com `open -n -g`, e o novo serve a ponte |

**O que não foi verificado:** o `make install` e o `make update` de verdade em `/Applications`, o
item de início de sessão, as permissões do macOS depois da troca do Debug para o Release, e uma
reunião real no instalado. Em E, a cópia reaberta é ad hoc e de outro identificador: o Release com a
identidade de verdade não foi aberto, porque leria as preferências e as sessões de quem usa o Mac.

- **Suíte:** [make-test.txt](make-test.txt) e [make-lint.txt](make-lint.txt).

## Para os outros tickets

Nada aqui pede mudança de código neste ticket. O Release já sai otimizado com o `project.yml` de
hoje, e os xcconfig não mudaram.

- **Ticket 33 (vozes durante a gravação):** em Release, o preparo (segmentação e embeddings, em
  paralelo) é quase tudo: cerca de 21 s por hora de faixa, contra perto de 1 s de agrupamento mais
  reconstrução. Antecipar o preparo é o que paga, e o agrupamento pode continuar ao parar. O gargalo
  do preparo passa dos embeddings (em Debug) para a segmentação (em Release): as medidas do 33
  precisam ser em Release, porque o Debug distorce a proporção entre as etapas. O arquivo desta
  medida, [medida/MedidaReleaseTests.swift](medida/MedidaReleaseTests.swift), serve para isso.
- **Ticket 31 (Parakeet Ultra):** a medida do Parakeet aqui é do `parakeet-tdt-0.6b-v3`. Em
  Release, a decodificação por arquivo ganhou pouco (a maior parte é CoreML), e o WER foi idêntico
  nos dois builds.

## O que é do Kauan

1. **A primeira instalação**, na pasta principal, com este ticket na `main`: sair do Timbro Debug
   (ícone na barra de menus › Sair) e rodar o `make install`; depois, abrir o Timbro de
   **Aplicativos**. Na primeira abertura ele se registra para abrir ao iniciar sessão (o Debug nunca
   marcou essa escolha como aplicada). Assinado com o mesmo team do Debug, o macOS **deve** manter
   as permissões; se pedir de novo, é uma vez. Não verificado, porque agente não vê o TCC.
2. Se o conector do Claude foi instalado pelo Debug, **Instalar** de novo em
   **Configurações › Integrações**.
3. Daí em diante, `make update` depois de cada integração (e `make status` para ver o estado). Falta
   decidir se o orquestrador pode rodar o `make update` sozinho.
4. O uso real: gravar uma reunião no Timbro de Aplicativos.
