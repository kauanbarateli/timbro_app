# Evidências do ticket 25 · Distribuição para outras pessoas

Feito em 02/12/2026 num Apple M5, macOS 27.2.1 e Xcode 27.2. A extensão não foi assinada (é do Kauan), nada foi instalado em `/Applications` e nenhum som tocou.

| Arquivo | O que é |
|---|---|
| [make-release.txt](make-release.txt) | Saída do `make release` sem o XPI assinado. |
| [codesign.txt](codesign.txt) | `codesign -dvv` do app e dos dois auxiliares que saem do `Timbro.zip`, a lista do zip e o SHA-256. |
| [test-release.txt](test-release.txt) | Saída do `make test-release`. |
| [do-zero/resultado.txt](do-zero/resultado.txt) | O app aberto do zero, com os estados em JSON e as capturas em `do-zero/telas/`. |
| [make-test.txt](make-test.txt), [make-lint.txt](make-lint.txt), [make-build.txt](make-build.txt) | A suíte: 828 testes Swift em 104 suítes, 310 do vitest, os scripts do host, lint e build. |

## O `make release`

Gera em `site/downloads/` o `Timbro.zip` (8 979 335 bytes, perto de 9 MB), o `versao.json` e, quando existir, o `Timbro-Firefox.xpi`. Hoje sai com `"extensao": null`.

- **Assinatura ad hoc só nele.** Compila numa pasta própria (`build/release/`; desde 03/12, `build/release.noindex/`, fora do Spotlight) com `CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO` na linha do `xcodebuild`. O `Signing.xcconfig` e o `Signing.local.xcconfig` não mudam; o worktree tinha o `Signing.local.xcconfig` (`make signing`), então a troca foi provada contra ele.
- **Os símbolos levavam a pasta pessoal.** Um Release sem tratamento guarda nos símbolos de depuração centenas de caminhos completos, com o nome do usuário (cerca de 2 000 nos três executáveis; `strings` não os mostra). O `release.sh` os tira com `strip -S -x` e refaz a assinatura ad hoc, de dentro para fora, com identificadores fixos e sem `get-task-allow`.
- **Conferência de dados pessoais** (`App/Scripts/release-tool.py`). Lê na hora o team ID do `Signing.local.xcconfig` (deste worktree e do checkout principal) e o que o `security` diz do certificado (e-mail, nome, identificadores), mais o caminho da pasta pessoal e do repositório. Procura em UTF-8 e UTF-16, sem distinguir maiúsculas, no zip, em cada entrada, no app extraído e no XPI. Nunca escreve os valores, e **recusa** se não tiver com o que comparar. Recusado, `site/downloads/` fica como estava.
- **XPI.** Copia o `timbro-<versão>-assinada.xpi` só se tiver a assinatura da AMO e o ID e a versão da extensão. Sem ele em `build/extension/` (o `make clean` apaga, e a AMO não assina a mesma versão duas vezes), mantém o já publicado da mesma versão e apaga o de uma versão antiga.

O `make test-release` confere a estrutura do zip, a assinatura ad hoc dos três executáveis, a falta de `get-task-allow` e de caminhos locais, os campos e o SHA-256 do `versao.json`, que a saída não escreve nada do certificado, e os casos do XPI (assinado de mentira, mantido, antigo, sem assinatura) e das recusas (team ID no app, e-mail no app, nada com que comparar). Fica fora do `make test` porque compila em Release.

## Do zero

```bash
docs/evidencias/25/verificar-do-zero.sh
```

O app de verdade (build Debug, sem `--fake-session`) numa cópia isolada, com pasta pessoal descartável (`HOME` e `CFFIXED_USER_HOME`), preferências num conjunto novo e socket próprio. Um manifesto de marca na pasta descartável prova que o app a lê antes de o roteiro tocar na ponte. As janelas são desenhadas sem vir para a frente. No fim, o manifesto da ponte e as preferências do Timbro de verdade estão iguais.

| Cenário | O que se viu |
|---|---|
| A · aberto de Downloads | destino `Documentos / Reuniões`, nome e termos vazios, **Organizar com o Claude** desligado e sem preferência gravada; Integrações com **Instalar ponte**, o conector e o aviso para mover para Aplicativos ([captura](do-zero/telas/1-integracoes-de-downloads.png), [Arquivos](do-zero/telas/1-arquivos-do-zero.png)) |
| B · escolha guardada | ligada, continua ligada ao reabrir; desligada, continua desligada |
| C · cópia isolada pelo macOS | **Instalar ponte** desligado, e a instalação recusada com o motivo ([captura](do-zero/telas/6-integracoes-copia-isolada.png)). A isolação é **imitada** por um caminho com `AppTranslocation`; a de verdade pede um download com quarentena aberto pelo Finder |
| D · o app do zip | o executável que vai para a página fica aberto, atende a ponte no socket do teste e não registra nada sozinho |

Fora de Aplicativos mas sem isolação (uma pasta qualquer, como num build de desenvolvimento), o aviso aparece e **Instalar ponte** continua ligado: o instalador copia a ponte para `Application Support`, como já fazia.

## Nada de quem fez o app

No app publicado, o nome do Kauan só aparece em dois identificadores: `com.kauanbarateli.timbro` (o app e o host do Firefox) e `timbro@kauanbarateli` (a extensão). Trocá-los quebraria as permissões, as preferências e a ponte de quem já usa. O `NSHumanReadableCopyright` com o nome dele saiu do `Info.plist`.

## Organizar com o Claude desligado

O padrão de `files.organizeWithClaude` passou a `false`; a escolha guardada vale como antes (testes em `PreferencesTests` e o cenário B). `docs/evidencias/24/verificar-fluxo.sh` e `verificar-real.sh` passaram a gravar a preferência no conjunto de teste antes de abrir o app. **Não rodei esses dois de novo**: abrem a janela de Ajustes na frente e reescreveriam a evidência do 24.

## O que falta

0. **Integração:** o `Timbro.zip` commitado saiu desta branch, que nasceu antes da correção do exportador que está na `main` (`fde403c`, corte da leitura em letra acentuada). A junção não tem conflito. Depois de integrar, rode `make release` na `main` e commite `site/downloads/` antes de publicar a página.
1. **Kauan:** assinar a extensão e gerar de novo, e commitar `site/downloads/`:

   ```bash
   make ext-sign
   ```

   ```bash
   make release
   ```

2. **Integração:** ligar **Organizar com o Claude** no Mac do Kauan (a sessão orquestradora grava a preferência). Sem isso, o próximo build dele abre com a organização desligada, se ele nunca tiver mexido no interruptor.
3. **Outro Mac, não verificado aqui:** baixar pela página, **Abrir mesmo assim**, mover para Aplicativos, permissões, **Instalar ponte**, a extensão e o conector. Em especial: o app não é notarizado, e não se sabe se o macOS bloqueia o `timbro-bridge` e o `timbro-mcp` quando o Firefox ou o Claude os abrem depois de liberado o app. Testar aqui abriria diálogos e mexeria na segurança do Mac. Se bloquear, a página precisa de mais um passo.
4. **Página:** servir o `.xpi` com `Content-Type: application/x-xpinstall`, para o Firefox oferecer a instalação; pôr o endereço publicado no README quando existir.
5. **Fora do recorte:** em Configurações › Geral, um Timbro aberto fora de Aplicativos ainda se diz "de desenvolvimento" e fala em `make install`, o que não ajuda quem baixou o app.
