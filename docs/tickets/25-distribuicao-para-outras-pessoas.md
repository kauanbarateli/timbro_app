# 25 · Distribuição para outras pessoas

**Status:** feito

Contexto: [especificação](../ESPECIFICACAO.md) (D1, D2, D19, D20, seção 12) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Até aqui o Timbro foi feito para o Mac do Kauan. Ele quer uma página, publicada na Vercel a partir deste repositório (pasta `site/`), para outra pessoa baixar e instalar o app e a extensão. Decisões dele em 02/12 (D20): o app vai em `.zip` com assinatura ad hoc e sem notarização; a extensão vai como XPI assinado pela AMO sem listagem; os arquivos ficam versionados em `site/downloads/`; **Organizar com o Claude** vem desligado para quem instala.

**O que entrega.** Um comando que gera os downloads da página, e um Timbro que funciona do zero no Mac de outra pessoa.

**Bloqueado por.** 15, 22 e 24 (este pela parte da organização). **Trilha 2 · AFK · 1 dia.** **Toca:** `Makefile` e um script novo de versão, `site/downloads/` (só os arquivos gerados; a página em `site/` é feita pelo orquestrador), o padrão de `files.organizeWithClaude` em `Preferences`, o aviso de app fora de `/Applications` em Configurações › Integrações, `README.md`. Não toca `App/Sources/Timbro/Controls` nem `Review`.

**Contrato com a página.** O comando escreve sempre os mesmos nomes, para a página não mudar a cada versão:

- `site/downloads/Timbro.zip`: o `Timbro.app` em Release, compactado com `ditto -c -k --keepParent`.
- `site/downloads/Timbro-Firefox.xpi`: a cópia do `build/extension/timbro-<versão>-assinada.xpi`, se ele existir.
- `site/downloads/versao.json`:

  ```json
  {
    "versao": "0.1.0",
    "macos": "26",
    "gerado": "2026-12-02",
    "app": { "arquivo": "Timbro.zip", "bytes": 0, "sha256": "…" },
    "extensao": { "arquivo": "Timbro-Firefox.xpi", "bytes": 0, "sha256": "…", "navegador": "Firefox" }
  }
  ```

  `extensao` é `null` enquanto o XPI assinado não existir. A página lê esse arquivo para mostrar a versão, o tamanho e o SHA-256.

- [x] `make release` compila em Release com assinatura ad hoc e gera os três arquivos acima. `codesign -dvv` no app gerado mostra `Signature=adhoc`, sem `TeamIdentifier` nem nome de certificado. O comando recusa terminar se achar o team ID ou o e-mail do certificado do Kauan dentro do `.zip`, sem escrever nenhum dos dois na saída.
- [x] Sem o XPI assinado, `make release` gera o app, deixa `extensao: null` e diz que o Kauan precisa rodar `make ext-sign`. O agente não assina nem cria chave.
- [x] **Organizar com o Claude** vem desligado quando a preferência não existe. Quem já tem a preferência guardada não muda. O Kauan liga a dele uma vez, e a sessão orquestradora grava a dele ao integrar.
- [x] Do zero, com um conjunto de preferências e uma pasta pessoal descartáveis: o app abre sem nada do Kauan (nenhum caminho, nome ou pasta dele no código nem nos padrões), a pasta padrão é Documentos/Reuniões, Integrações oferece **Instalar ponte** e o conector, e a organização aparece desligada.
- [x] Aberto fora de `/Applications` (por exemplo, direto de Downloads, onde o macOS isola o app), Configurações › Integrações diz para mover o Timbro para Aplicativos antes de instalar a ponte.
- [x] Um teste para o `make release` (estrutura do `.zip`, assinatura ad hoc, campos e SHA-256 do `versao.json`) que roda separado do `make test`, porque compila em Release.
- [x] `README.md` ganha uma seção curta "Instalar em outro Mac", que aponta para a página, e `AGENTS.md` ganha o comando novo.

**Evidência.** Em `docs/evidencias/25/`: a saída do `make release` sem o XPI assinado, o `codesign -dvv` do app gerado e o fluxo do zero com o app recém-aberto.

**Entrega (02/12).** [Evidência](../evidencias/25/README.md).

- O XPI assinado ainda não existe: `site/downloads/` tem o `Timbro.zip` e o `versao.json` com `extensao: null`. Falta o Kauan rodar `make ext-sign` e `make release`.
- O nome do Kauan continua só nos identificadores `com.kauanbarateli.timbro` e `timbro@kauanbarateli`, que não mudam sem quebrar permissões e ponte.
- Numa cópia isolada pelo macOS, **Instalar ponte** fica desligado. Fora de Aplicativos sem isolação, o aviso aparece e o botão continua ligado.
- O `Timbro.zip` saiu antes de a correção do exportador (`fde403c`) entrar nesta branch: rodar `make release` de novo depois de integrar.
- Não verificado: a instalação num outro Mac, em especial se o macOS deixa o Firefox e o Claude abrirem os auxiliares de um app não notarizado.
