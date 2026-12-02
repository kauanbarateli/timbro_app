# Roteiro da manhã · 02/12/2026

O que os construtores deixaram pronto durante a noite e o que só você consegue conferir. Siga na ordem: primeiro as checagens rápidas no Mac, depois as calls.

## Estado da `main`

| Ticket | Situação |
|---|---|
| 01 · Esqueleto do app | Integrado. Falta conferir com o mouse e a tela de verdade. |
| 02 · Prova de captura | Integrado com medições sem call. Faltam os cenários A1, A2, A5, A7 e A8. |
| 03 · Prova do Meet | Integrado com o B1. Faltam os cenários B2 a B9. |
| 05 · Microfone para Markdown | Integrado. Falta gravar 1 minuto de fala real. |
| 12 · Extensão do Firefox | Integrado, testado contra o host de prova. Falta conferir na barra do seu Firefox. |
| 06, 11 e 04 | Em construção durante a noite. Este roteiro ganha uma seção quando cada um for integrado. |

## 1. Permissões que você vai aceitar

Os agentes nunca aceitaram diálogos por você. Hoje eles aparecem na primeira vez:

- **Timbro.app:** Microfone, acesso à pasta Documentos na primeira exportação e, talvez, Reconhecimento de Fala. Depois do ticket 06, também Gravação de Áudio do Sistema.
- **Terminal, para as provas:** Microfone, Gravação de Áudio do Sistema e Gravação de Tela (esta só para o método `sck`).

Como o app é assinado com a sua identidade Apple Development, cada permissão é pedida uma vez e continua valendo nos próximos builds.

## 2. Checagens rápidas no Mac (cerca de 15 min)

Na pasta do projeto:

```bash
cd /Users/kauanbarateli/Desktop/Aplicativos/Timbro
```

```bash
make run
```

1. **Ícone e painel (ticket 01).** Siga a seção "Para o Kauan conferir de manhã" de [docs/evidencias/01/README.md](evidencias/01/README.md): ícone sobre o Firefox em tela cheia, clique real abrindo o painel sem tirar o foco do Firefox, e as duas capturas com ⇧⌘5.
2. **Primeira gravação (ticket 05).** Siga [docs/evidencias/05/README.md](evidencias/05/README.md): grave 1 minuto falando, encerre e confira o `.md` em Documentos/Reuniões, com as falas como **Você**.
3. **Extensão (ticket 12).** Siga [docs/evidencias/12/README.md](evidencias/12/README.md): carregue a extensão pelo `about:debugging`, fixe o ícone, confira o tema claro e o escuro e os estados do popup.

## 3. Calls do dia

Uma call de 15 minutos com 3 pessoas lendo o roteiro de [docs/PROVAS.md](PROVAS.md#roteiro-falado) cobre as duas provas ao mesmo tempo. Avise os participantes de que a call será gravada.

1. **Prova de captura (ticket 02).** [spikes/capture/ROTEIRO.md](../spikes/capture/ROTEIRO.md) começa pelas permissões e pelo teste sem call, depois traz os comandos de A1 a A8.
2. **Prova do Meet (ticket 03).** [spikes/meet-signals/ROTEIRO.md](../spikes/meet-signals/ROTEIRO.md) explica como carregar a extensão de prova no seu Firefox e rodar B2 a B9.
3. **Depois da call.** Abra as sessões dos tickets 02 e 03 e diga que as gravações estão em `~/TimbroProvas/`. Elas rodam a análise, ajustam os seletores e completam os resultados.

## 4. Decisões que podem esperar

- Formato do modo API (Q5) e contrato do Harness (Q6), antes dos tickets 21 e 22.
- Chaves da AMO para assinar a extensão, no ticket 15.
