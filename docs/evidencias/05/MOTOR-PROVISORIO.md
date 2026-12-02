# Motor de transcrição provisório (ticket 05)

O ticket 04 escolhe o motor definitivo. Até lá, o Timbro usa o `SpeechTranscriber` da Apple, atrás do protocolo `Transcriber` do `TimbroKit` (`Packages/TimbroKit/Sources/TimbroKit/Processing/`). Trocar de motor é trocar uma implementação; a `Session`, o `DocumentBuilder` e o Markdown não mudam.

## O que foi conferido nesta máquina (macOS 27.2.1), sem abrir diálogo

Um programa curto lê só o estado do motor (as mesmas chamadas que o `AppleSpeechTranscriber` faz antes de transcrever). Ele não pede permissão nem baixa nada:

| Pergunta | Resposta |
|---|---|
| `SpeechTranscriber.isAvailable` | `true` |
| `supportedLocales` inclui pt-BR? | Sim: `pt-BR` e `pt-PT` (45 idiomas no total) |
| `supportedLocale(equivalentTo: pt-BR)` | `pt-BR` |
| `installedLocales` | `pt-BR`, `pt-PT`: o modelo já está no Mac |
| `AssetInventory.status` para pt-BR | `supported` (o modelo existe; a reserva do módulo ainda não foi feita) |
| `SFSpeechRecognizer.authorizationStatus()` | `notDetermined` |

Por isso o **WhisperKit não entrou** nesta etapa. A regra do ticket (Apple se `supportedLocales` inclui pt-BR, comparando por BCP 47; senão WhisperKit) escolhe a Apple aqui. A comparação está em `LocaleMatching.firstMatch`, com testes.

## O que o motor faz

- Confere `isAvailable`, o idioma suportado e o modelo instalado. **Não baixa modelo**: se faltar, a sessão vai para `failed` com a mensagem "O modelo de fala para pt-BR não está instalado.", recuperável com **Tentar novamente**, e a faixa fica guardada.
- Lê o `.caf` do microfone (PCM 16-bit, mono, 16 kHz) e devolve `Segment` com início, fim e texto, usando `audioTimeRange` de cada resultado.
- O progresso é real: fim do último segmento dividido pela duração da faixa. Ele nunca recua (a `Session` descarta valores menores) e vai de 0 a 90% da barra; os 10% finais são o Markdown sendo salvo.

## O que **não** foi feito esta noite

- **O motor real não rodou.** Não sei confirmar pela API se o `SpeechTranscriber` abre o diálogo "Reconhecimento de Fala" ao primeiro uso (o `SFSpeechRecognizer` antigo abre, e está em `notDetermined`). Rodar o motor num áudio sintético (`say -v Luciana`) poderia disparar esse diálogo com o Kauan dormindo, então ficou para a manhã. Por precaução o `Info.plist` já traz `NSSpeechRecognitionUsageDescription`.
- O `AssetInventory.status` ser `supported` e não `installed`, com `installedLocales` listando pt-BR, é uma pergunta aberta: o código de hoje não chama `AssetInventory.reserve` nem baixa nada. Se o primeiro uso exigir isso, a sessão falha com "A transcrição falhou: …" (ou com a mensagem de modelo ausente) e a faixa fica guardada para **Tentar novamente**. Baixar modelo sem avisar não é decisão do ticket 05; a razão técnica vai para o log como dado privado.
- A qualidade da transcrição em pt-BR com fala real não foi medida. É o assunto do ticket 04.

## Para o Kauan, na primeira gravação real

1. Ao clicar em **Iniciar gravação**, o macOS pode pedir **Microfone** para o Timbro e **Documentos** na primeira exportação. Pode ser que peça também **Reconhecimento de Fala**.
2. Se a transcrição falhar com "modelo não instalado", anote a mensagem exata do painel: ela diz o que o ticket 04 precisa resolver.
3. Para ver a razão técnica de qualquer falha (os textos de fala e de caminho são privados no log):

```bash
log stream --level debug --predicate 'subsystem == "com.kauanbarateli.timbro"'
```
