# 43 · Transcrever de novo com outro motor

**Status:** feito.

Contexto: [especificação](../ESPECIFICACAO.md) (seções 5, 7, 10 e 12) · [ticket 08](08-pausas-recuperacao-retencao.md) · [ticket 10](10-revisao-de-falantes.md) · [ticket 23](23-motor-parakeet.md) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [ticket 31](31-parakeet-ultra-com-termos-preferidos.md) · [ticket 33](33-separacao-de-vozes-durante-a-gravacao.md) · [ticket 34](34-motor-na-nuvem-opcional.md) · [estudo do VoxtMini](../estudos/voxtmini.md) (seção 4, item 8) · [backlog](../BACKLOG.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** O motor de uma reunião é congelado no início da gravação (ticket 23), e o texto que saiu ruim fica assim. Enquanto o áudio ainda está no disco (o arquivo salvo na tela, a revisão aberta), outro motor pode ouvir a mesma reunião: o Parakeet Ultra, que lê o arquivo inteiro, a nuvem, ou a Apple por arquivo.

**O que entrega.** **Transcrever de novo…** no painel do arquivo salvo e na janela **Revisar falantes**, com a escolha do motor e quanto deve demorar. O texto novo vira a próxima versão do `.md`, com as mesmas vozes, os nomes dados e as falas movidas à mão. Dá para cancelar, e uma queda no meio não perde a transcrição anterior.

## Desenho

- **Onde aparece.** No painel salvo e na revisão, **só com as faixas no disco**. Sem áudio, a ação não existe. Não aparece em **Pasta indisponível** nem nas falhas (lá há **Tentar de novo**). Uma sessão fechada não tem tela, mesmo com **Manter áudio**.
- **Motores oferecidos.** A Apple, sempre. O Parakeet, se há um modelo no disco (o Ultra, ou o v3 de quem só tem ele, com o nome certo). A **Nuvem** só com **Transcrever na nuvem** ligado, o aviso confirmado e a chave guardada: desligada, o áudio não sai do Mac, como o README promete.
- **Vozes e nomes.** A separação de vozes não depende do texto. Os turnos salvos (`turnos-de-voz.json`) são reaproveitados; sem eles, as vozes são separadas como no processamento normal. Cada grupo do texto novo herda o falante antigo com que mais coincide no tempo, com o nome confirmado. As falas que a pessoa moveu ou decidiu na revisão (`reassigned`) continuam com quem ela escolheu, cortadas na palavra. As sugestões do Meet são recalculadas sobre o texto novo.
- **O que fica e o que muda.** Ficam o título, a data, a duração, as lacunas, o formato, o idioma, o nome e os termos congelados na gravação. Muda o texto. A versão sobe, o arquivo é substituído (ou salvo ao lado, se foi editado por fora), o documento volta a **não revisado** e, com a organização ligada, o Claude reorganiza.
- **Motor congelado.** As instruções da gravação continuam congeladas no manifesto. Transcrever de novo é a **escolha explícita de outro motor**: um pedido à parte (`retranscription` no manifesto), que vale só para essa passada.
- **Falha.** Se o motor escolhido falha (ou a nuvem não responde), nada muda: a transcrição anterior continua salva, e o painel diz o motivo. Não há troca de motor às escondidas.
- **Cancelar.** O painel de progresso tem **Cancelar**: volta ao arquivo salvo anterior. O que a pessoa corrigiu na revisão antes de pedir a nova transcrição fica no documento.
- **Queda no meio.** O manifesto guarda o pedido. Ao reabrir, o painel **Transcrição interrompida** oferece **Continuar** (na nuvem, consultando o pedido já feito, sem subir de novo) ou **Manter a anterior**. Nada é apagado: a pasta segue a retenção de 7 dias. **Manter a anterior** deixa o `.md` como estava antes do pedido, organizado ou limpo; se a queda veio no meio da escrita do texto novo, ele volta byte a byte de uma cópia guardada logo antes (`antes-de-transcrever-de-novo.json`).
- **Diff isolado na `Session`.** O motor escolhido entra pelo mesmo caminho por arquivo (`transcribeTracks(of:with:)`), para o preparo do áudio dos tickets 39 a 41 valer sem mudança.

**Bloqueado por.** Nada para construir. O backlog lista o 36 (avaliação de transcrição), que roda em paralelo; as medidas deste ticket são próprias. **Trilha 3 · AFK · 1 dia.** **Toca:** `TimbroKit/Session` (`Session.swift`, `SessionManifest.swift`, `SessionStore.swift`, `SessionState.swift`, um arquivo novo), `TimbroKit/Review`, `ParakeetModels.version(forTrack:)`, `Controls/`, `Review/`, `AppDelegate.swift`, `DebugFakes.swift`, `DebugLaunchOptions.swift`. **Não toca** a seção Transcrição das Configurações nem os termos (36 a 38), o preparo do áudio (39 a 41) nem a seção Organização e `Organization/` (42), salvo a chamada para reorganizar.

## Critérios de aceite

- [x] As medidas (onde há áudio, tempo por motor, o que se mantém) estão em `docs/evidencias/43/medicoes.md`.
- [x] **Transcrever de novo…** aparece no painel salvo e na revisão só com as faixas no disco, e oferece só os motores que podem rodar.
- [x] A Apple, o Parakeet e a nuvem (falsa) transcrevem de novo pelo caminho por arquivo da sessão, com o progresso no painel, e o `.md` ganha a próxima versão.
- [x] As vozes salvas, os nomes confirmados e as falas movidas à mão passam para o texto novo; sem turnos salvos, as vozes são separadas.
- [x] Falha do motor e **Cancelar** deixam a transcrição anterior como estava, com o motivo no painel quando houve falha.
- [x] `kill -9` no meio é oferecido ao reabrir como **Transcrição interrompida**: **Continuar** termina (sem novo envio na nuvem), **Manter a anterior** volta ao arquivo salvo sem apagar nada.
- [x] Ganchos `session retranscribe:<motor>`, campos no `dump-state`, capturas em `--render-review` e `--render-states`, rótulos de acessibilidade e `docs/evidencias/43/verificar-fluxo.sh` numa cópia isolada.
- [x] `make test` e `make lint` verdes.

## Resultado (05/12)

- **Onde aparece:** no painel do arquivo salvo e na revisão, só com as faixas no disco. Uma sessão fechada não tem tela, mesmo com **Manter áudio**: oferecer a ação ali pediria uma lista de reuniões, que o Timbro não tem.
- **Tempo, num M5 com outras sessões medindo junto:** por hora de áudio, a Apple por arquivo leva 33 s, o Parakeet v3 e o Ultra 9 s, o Ultra com termos 14 s e a separação de vozes 24 s. A tela diz "menos de 1 min" ou "cerca de N min"; a nuvem não tem estimativa.
- **O que se mantém:** os turnos de voz salvos são reaproveitados, e cada grupo do texto novo herda o falante antigo com que mais coincide no tempo, com o nome. Nas quatro faixas sintéticas, isso nomeia o texto novo tão bem quanto nomeá-lo à mão, do zero (de 81,6% a 99,3% das palavras, conforme a separação de vozes), sem falante sem nome. As falas movidas na revisão continuam com quem a pessoa escolheu.
- **Motor congelado:** as instruções da gravação não mudam; o pedido (`retranscription` no manifesto) vale só para essa passada.
- **Falha, Cancelar e queda:** nada muda no arquivo; a falha diz o motivo, sem troca de motor às escondidas; depois de um `kill -9`, **Continuar** ou **Manter a anterior**, que não apaga nada.
- **Nuvem:** só ligada, confirmada e com chave. Nenhuma chamada real foi feita.
- **Conserto (05/12):** numa reunião organizada ou limpa no Mac, **Manter a anterior** regravava a transcrição simples por cima, porque a versão do registro de exportações passa à frente da do documento sem que a nova transcrição tenha gravado nada. Agora só se volta atrás do que ela gravou, a partir da cópia feita antes de escrever.
- **Fora daqui:** a integração com os "ouvido como" (ticket 37) e com a limpeza local (ticket 42) fica para quem integrar. É uma linha cada em `Session.listenAgain`: os termos sobre o texto já religado, antes das sugestões de nome, e a limpeza no lugar da chamada à organização.

## Evidência

`docs/evidencias/43/`: as medidas, o roteiro numa cópia isolada com os serviços falsos (motores, nomes, Cancelar, nuvem, áudio apagado, `kill -9`, organização, log), as capturas do painel e da revisão e `make test` e `make lint`. Nenhum áudio de reunião real, nenhuma chamada real.

