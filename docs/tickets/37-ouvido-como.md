# 37 · "Ouvido como": apelidos dos nomes e termos preferidos

**Status:** feito.

Contexto: [estudo do VoxtMini](../estudos/voxtmini.md) (seção 2.5) · [especificação](../ESPECIFICACAO.md) (seção 7) · [ticket 29](29-orientacoes-para-o-claude.md) · [ticket 31](31-parakeet-ultra-com-termos-preferidos.md) · [ticket 36](36-avaliacao-de-transcricao.md) · [backlog](../BACKLOG.md)

**Por quê.** Os motores erram os nomes de um jeito repetido: o mesmo produto sai como duas ou três grafias. O ticket 31 reforça o vocabulário no Ultra, mas não alcança a Apple, o v3 nem tudo o que o Ultra erra. O VoxtMini resolve o resto com um dicionário que troca a grafia errada pela certa depois do motor (estudo, seção 2.5). É determinístico, é do jeito que a pessoa escreveu e vale para qualquer motor.

**O que entrega.** Em **Configurações › Transcrição**, o campo **Nomes e termos preferidos** aceita, em cada termo, como ele costuma sair errado:

```text
Auralink (ouvido como Or Link, Aura Link)
Rennan Queiroga (ouvido como Renan Queiroga)
Quixaba
```

Depois de qualquer motor, o texto do documento e do `.md` sai com o termo certo no lugar da grafia ouvida, e a revisão de falantes mostra o que foi trocado.

## Desenho

- **Sintaxe.** Um termo por linha, como hoje (vírgula e ponto e vírgula continuam separando, menos dentro dos parênteses). `termo (ouvido como a, b)` liga os apelidos ao termo; "ouvida como" também vale. Parênteses sem "ouvido como" continuam parte do termo. Só o termo segue para o motor, para a nuvem e para o Claude que organiza: os apelidos nunca vão.
- **Quando.** Depois de qualquer motor (Apple por arquivo e ao vivo, Parakeet v3 e Ultra, nuvem, recuperação e, desde a integração do ticket 43, transcrever de novo) e antes de o documento ir para o disco e virar Markdown. O que o motor devolveu continua inteiro no `transcricao-bruta.json`.
- **Regras.** Só palavra inteira (nada dentro de outra palavra, de um composto com hífen, de um endereço ou de um número); sem diferença de maiúsculas; os acentos contam; qualquer quantidade de espaços entre as palavras do apelido; o apelido mais longo ganha; um termo já escrito certo não muda; um apelido repetido em dois termos fica no primeiro; apelido igual ao termo não faz nada.
- **Palavra comum.** Um apelido de uma palavra só que o corretor do Mac conhece no idioma, em minúsculas, não troca nada, e o campo avisa. A regra veio da medida: aprendida como erro de "Caracará", a grafia "cara" trocaria a palavra comum. Nomes próprios só passam no corretor com maiúscula, e as palavras ensinadas pela pessoa ficam de fora. Uma expressão de várias palavras continua valendo, mesmo que seja do dia a dia ("cara a cara"): é escolha da pessoa, e a revisão mostra cada troca.
- **Registro.** Cada fala guarda no `documento.json` o que foi trocado (como ouvido e o termo). A **Revisar falantes** mostra a troca embaixo da fala e quantas foram no rodapé, sem marcar nada no `.md`.
- **Congelado ao iniciar**, com as outras instruções locais (ticket 29): os apelidos moram na própria lista de termos do manifesto.

**Bloqueado por.** 36 (feito). **Trilha 2 · AFK · 1 dia.** **Toca:** `TimbroKit/Settings/LocalInstructions`, uma unidade nova para os apelidos, `Session` (uma linha no processamento), `Document` (o registro na fala), `SettingsModel` e a seção **Transcrição** das Configurações, a linha da fala em **Revisar falantes**, os ganchos de depuração, a especificação, o glossário, o AGENTS.md e a evidência.

## Critérios de aceite

- [x] A medição antes de construir está registrada: termos certos por motor com a lista, as grafias erradas, o ganho de apelidos aprendidos numa voz e aplicados em outra, e as trocas indevidas num texto sem termos.
- [x] O campo aceita `termo (ouvido como a, b)`; a lista que vai ao motor tem só os termos.
- [x] A troca vale para qualquer motor e para a recuperação, antes do documento e do `.md`, e o `transcricao-bruta.json` guarda o que o motor devolveu.
- [x] As regras (palavra inteira, maiúsculas, espaços, o mais longo, termo já certo, apelido repetido) têm testes na costura Sessão → Markdown.
- [x] O `documento.json` guarda as trocas, e a **Revisar falantes** as mostra, com rótulo para o VoiceOver.
- [x] Os apelidos são congelados ao iniciar a gravação, também no **Tentar novamente** e depois de um `kill -9`.
- [x] Há gancho de depuração, campo no `dump-state` e captura no `--render-settings`.
- [x] Zero troca indevida no texto sem termos com os apelidos medidos; senão, regras mais apertadas até zero.
- [x] `make test` e `make lint` passam.

## Evidência

`docs/evidencias/37/`: [medicoes.md](../evidencias/37/medicoes.md) (a medida e a decisão), `verificar-fluxo.sh` com a saída em `fluxo-com-falsos/` (27 itens numa cópia isolada do app) e as capturas em `telas/`. A medida se refaz com o teste opcional `TermAliasStudyTests`. Nenhum áudio no git, nenhuma reunião real.

**Não verificado:** vozes e reuniões de verdade (o corpus é sintético) e o primeiro uso com uma lista do Kauan.
