# 34 · Motor na nuvem, opcional

**Status:** a fazer.

Contexto: [especificação](../ESPECIFICACAO.md) (seções 4.1 e 11) · [ticket 21](21-modo-api.md) (o mesmo jeito de guardar chave e de testar sem rede) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [ticket 31](31-parakeet-ultra-com-termos-preferidos.md) · [ticket 33](33-separacao-de-vozes-durante-a-gravacao.md) · [ticket 35](35-configuracoes-com-barra-lateral.md) · [backlog](../BACKLOG.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Os motores locais (Apple e Parakeet) rodam sem rede e de graça. Um serviço de transcrição na nuvem acerta mais em pt-BR com várias vozes e já devolve quem falou cada trecho, a centavos por hora de áudio. Preço de tabela em 12/2026, por hora:

| Serviço | Transcrição | Separação de vozes |
|---|---:|---:|
| AssemblyAI | cerca de US$ 0,15 | mais US$ 0,02 |
| Soniox | cerca de US$ 0,10 | — |
| ElevenLabs Scribe | US$ 0,20 | — |
| Deepgram Nova-3 | cerca de US$ 0,26 | à parte |

O Kauan quer o motor pronto e configurado, mas **não vai usá-lo agora**. Ele vem desligado, e nenhum teste nem roteiro chama o serviço de verdade.

**O que entrega.** Em Configurações › Transcrição, um interruptor **Transcrever na nuvem**, desligado por padrão, com o serviço, a chave e um aviso claro de que o áudio sai do Mac. Ligado, a reunião é transcrita e separada por vozes na nuvem ao parar. O motor local continua rodando durante a gravação como reserva: se a nuvem falhar, a reunião sai do motor local, com aviso, sem perder nada.

## Desenho

- **Serviço atrás de um protocolo** (`CloudTranscriber` ou nome do glossário): envia as faixas e devolve as falas com tempo e, na faixa remota, os grupos de voz. O primeiro, e único neste ticket, é a **AssemblyAI**, por ter pt-BR, separação de vozes e lista de termos no mesmo pedido.

  Confira na documentação atual (WebFetch das páginas oficiais):
  - envio do arquivo;
  - criação da transcrição, com idioma, `speaker_labels` e lista de termos;
  - consulta do estado;
  - **exclusão da transcrição depois de baixar o resultado**;
  - endpoint da UE, se houver.

  O Soniox e os outros ficam para depois, pelo mesmo protocolo.
- **Faixas.**
  - O microfone é sempre **Você** e vai sem separação de vozes.
  - A faixa remota vai com separação de vozes, e os grupos da nuvem viram `VoiceTurn`, no lugar da diarização local.
  - A montagem (**Participante N**), as sugestões de nome (ticket 14) e a revisão (ticket 10) não mudam.
  - Os **Nomes e termos preferidos** vão como lista de termos, e o idioma de Instruções vai como idioma do pedido.
- **Envio compactado.** As faixas viram áudio compactado antes de subir (AAC mono, ou o que o serviço aceitar melhor), para uma reunião de 1 h caber em poucos MB. O arquivo temporário fica na pasta da sessão e some depois.
- **Reserva local.** Com a nuvem ligada, a transcrição ao vivo local (ticket 28) e a separação ao vivo (ticket 33) continuam rodando. Ao parar:
  - se a nuvem responde, o resultado dela vale;
  - se falha (sem rede, chave recusada, limite, tempo esgotado, resposta ruim), vale o local, e o painel avisa "A nuvem não respondeu; a transcrição saiu do motor local", com o motivo.
- **Congelado na sessão.** O interruptor, o serviço e o modelo ficam no manifesto da sessão, como o motor local. Se o app fecha ou leva `kill -9` com um pedido em andamento, o identificador do pedido salvo na pasta da sessão faz a recuperação consultar o mesmo pedido, sem subir o áudio de novo.
- **Chave.**
  - Fica no Keychain, num item próprio (por exemplo `com.kauanbarateli.timbro.assemblyai-api`), com o mesmo cofre do ticket 21 e um cofre em memória no modo falso.
  - **Testar** confere a chave sem enviar áudio, com uma chamada que não cobra, se o serviço tiver. Se não tiver, o botão diz que a chave fica guardada e só é conferida na primeira reunião.
  - Agentes nunca pedem a chave no chat nem leem esse item.
- **Privacidade.**
  - O aviso de que o áudio sai do Mac fica junto do interruptor, e aparece de novo na primeira vez que ele é ligado, com confirmação.
  - A transcrição é apagada no serviço depois de baixada.
  - O log público só leva metadados: duração, tamanho, tempo de cada etapa e o código do erro. Nada de texto, nome, caminho ou chave.
- **Modo falso**, como o `DebugAPI.swift` do ticket 21:
  - um `URLProtocol` sem rede, com `TIMBRO_FAKE_CLOUD=ok|slow|unauthorized|limit|timeout|bad|offline` na abertura;
  - `session cloud-<modo>` em tempo real;
  - ações de `settings` para ligar, salvar uma chave de teste, apagar e testar;
  - o `dump-state` ganha o bloco da nuvem, sem a chave.
- **Gasto real é do Kauan.** Um teste opcional `RealCloudTests` (com `TIMBRO_REAL_CLOUD=<pasta>` e só áudio sintético) e um `verificar-real.sh --gastar-a-nuvem` ficam prontos para ele rodar.

**Bloqueado por.** 31, 33 e 35. **Trilha 1 · AFK · 2 dias.** **Toca:** um módulo novo em `TimbroKit` (`Processing/Cloud` ou parecido), `Session.swift` (o caminho de parar e de recuperar), `Preferences`, o cofre de chaves do ticket 21, a seção Transcrição das Configurações (já no desenho do ticket 35), `DebugFakes.swift` ou um `DebugCloud.swift` novo, e o `dump-state`.

## Critérios de aceite

- [ ] Desligado por padrão. Com ele desligado, nada muda, e os testes dos tickets 28, 31 e 33 continuam passando.
- [ ] Com o serviço falso em `ok`, a reunião sai com as falas e os grupos da nuvem. O microfone é **Você** e a faixa remota tem **Participante N**, com as sugestões de nome do ticket 14.
- [ ] Em `unauthorized`, `limit`, `timeout`, `bad` e `offline`, a reunião sai do motor local, com o aviso e o motivo, sem perder fala.
- [ ] `kill -9` com o pedido em andamento: ao reabrir, a recuperação consulta o mesmo pedido, sem novo envio.
- [ ] A transcrição é apagada no serviço depois do resultado: o falso registra o pedido de exclusão.
- [ ] A chave vive no Keychain (o cofre em memória no modo falso), nunca vai para o `dump-state`, o log ou um arquivo, e **Remover** a apaga.
- [ ] O aviso de privacidade aparece junto do interruptor e na primeira vez que ele é ligado.
- [ ] O tamanho do áudio enviado de uma reunião sintética de 30 min fica registrado.
- [ ] `make test` e `make lint` passam.
- [ ] **A primeira chamada de verdade gasta dinheiro do Kauan e é dele.**

## Evidência

`docs/evidencias/34/`: o roteiro com o serviço falso (sucesso, cada falha, `kill -9`, exclusão), as capturas da seção em claro e escuro, o tamanho do envio e `make test` e `make lint`. Nenhuma chamada real, nenhum áudio de reunião real.
