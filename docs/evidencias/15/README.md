# Evidências do ticket 15 · Instalação persistente

O agente que fez o ticket não copia nada para `/Applications`, não troca o host instalado na máquina do Kauan, não cria conta nem chave da AMO, não assina a extensão e não registra item de início de sessão. Por isso o ticket está **pronto para você**: tudo o que não depende de você foi feito e testado num destino descartável, e o que depende está num roteiro de nove passos aqui embaixo.

**O que ainda é seu:** as chaves da AMO, a assinatura, instalar o XPI no seu Firefox, rodar `make install`, reiniciar o Firefox e o Mac e a captura do `about:addons`. O último critério do ticket só fecha com isso (veja a [lista](#critérios-do-ticket)).

## O que ficou pronto

| Peça | Onde | O que faz |
|---|---|---|
| `make install` | [`Makefile`](../../../Makefile), [`App/Scripts/install-app.sh`](../../../App/Scripts/install-app.sh) | Compila em Release, copia o `Timbro.app` para `/Applications` (por uma cópia ao lado, trocada de uma vez) e grava o manifesto da ponte apontando para `/Applications/Timbro.app/Contents/Helpers/timbro-bridge`. |
| `make uninstall` | [`App/Scripts/uninstall-app.sh`](../../../App/Scripts/uninstall-app.sh) | Apaga o app de `/Applications` e o manifesto que aponta para ele. Não toca em sessões, preferências nem nos Markdown das reuniões. |
| `make ext-package` | [`Extension/scripts/package.mjs`](../../../Extension/scripts/package.mjs) | `web-ext build` do `dist/`: gera `build/extension/timbro-<versão>-sem-assinatura.xpi`. Serve para conferir o conteúdo; o Firefox normal não instala XPI sem assinatura. |
| `make ext-sign` | [`Extension/scripts/sign.mjs`](../../../Extension/scripts/sign.mjs) | `web-ext sign --channel=unlisted`: gera `build/extension/timbro-<versão>-assinada.xpi`. Lê as chaves só de `AMO_JWT_ISSUER` e `AMO_JWT_SECRET`. Sem elas, para antes de compilar, dizendo qual falta. |
| Configurações › Integrações | `BridgeInstaller` (`TimbroKit`), `IntegrationsModel` | **Instalar ponte**, **Testar** e **Remover** reconhecem a instalação em `/Applications`. Instalar com o app em `/Applications` aponta para o executável do próprio app e apaga a cópia de desenvolvimento que ficou sem uso. |

O que o `make install` faz com o que já existe na sua máquina:

- Troca o manifesto de desenvolvimento (o do `make install-host`, que aponta para `~/Library/Application Support/Timbro/bin/timbro-bridge`) e apaga essa cópia. A pasta `bin` e a do app só somem se ficaram vazias: as sessões ficam.
- Troca também o manifesto do host de **teste** do ticket 12 e reinstala por cima do que ele mesmo instalou.
- **Recusa** sobrescrever qualquer outro manifesto `com.kauanbarateli.timbro.json` (pode ser uma ponte que não é a do Timbro) e recusa instalar com o Timbro aberto em `/Applications`. Tudo o que pode recusar é conferido **antes** de copiar qualquer coisa.
- Depois do `make install`, o `make install-host` (desenvolvimento) volta a funcionar e troca o manifesto de novo para a cópia em `bin`. Os dois não convivem: vale o último que rodou.

## Roteiro para você

Tudo pela raiz do repositório, na pasta que tem o seu `App/Signing.local.xcconfig`. Se não tiver (num worktree novo), rode `make signing` antes: sem isso o app sai assinado ad-hoc e o macOS pede de novo as permissões de microfone e áudio.

### 1. Criar as chaves da AMO (uma vez)

1. Entre em <https://addons.mozilla.org/developers/> com a sua Conta Firefox. Se pedir, aceite o acordo de distribuição para desenvolvedores.
2. Abra <https://addons.mozilla.org/developers/addon/api/key/> e gere as credenciais. A página mostra a **chave JWT** (começa com `user:`) e o **segredo JWT**.
3. **Não** cole nenhum dos dois em arquivo do repositório, `.env` ou mensagem de commit. Duas formas de guardá-los fora do git:

   No terminal onde você vai assinar (some quando fechar a aba):

   ```bash
   export AMO_JWT_ISSUER='user:...'
   ```

   ```bash
   read -rs AMO_JWT_SECRET && export AMO_JWT_SECRET
   ```

   Ou no Keychain, guardando uma vez e lendo sempre que for assinar:

   ```bash
   security add-generic-password -a "$USER" -s timbro-amo-jwt-secret -w
   ```

   ```bash
   export AMO_JWT_SECRET="$(security find-generic-password -a "$USER" -s timbro-amo-jwt-secret -w)"
   ```

### 2. Assinar a extensão

```bash
make ext-sign
```

Leva de alguns segundos a alguns minutos (a AMO valida sozinha o canal não listado). O resultado é `build/extension/timbro-0.1.0-assinada.xpi`. As chaves vão ao `web-ext` pelo ambiente dele e nunca pela linha de comando; o que o `web-ext` escreve passa por um filtro que troca as chaves por `***`.

Se a AMO disser que a versão já existe, aumente `version` em `Extension/manifests/firefox.json` e rode de novo: a AMO nunca reaproveita um número.

### 3. Instalar o XPI no seu Firefox

No Firefox de uso diário: abra `about:addons`, clique na engrenagem ⚙ › **Instalar complemento a partir de arquivo…** e escolha o `.xpi` assinado (ou arraste o arquivo para a janela). Confirme com **Adicionar**. O Timbro aparece em **Extensões**, ativado.

### 4. Instalar o Timbro em /Applications

Feche o Timbro (⌘Q) se estiver aberto e rode:

```bash
make install
```

O resultado termina com o caminho do app, do manifesto e da ponte. Para desfazer: `make uninstall`.

### 5. Abrir o Timbro de /Applications

```bash
open /Applications/Timbro.app
```

### 6. Conferir a ponte, dentro do app

Em **Configurações** (⌘,) › **Integrações**, o bloco **Extensão do navegador** deve mostrar **Ponte: Instalada**. Clique em **Testar**: as três verificações (manifesto, executável e socket) passam. Se aparecer **Instalada (cópia de desenvolvimento)**, o manifesto ainda aponta para a cópia de `bin`: clique em **Instalar ponte**, que aponta para o app e apaga a cópia.

### 7. Reiniciar o Firefox

Feche o Firefox (⌘Q) e abra de novo. Com o Timbro aberto, o popup da extensão não deve pedir nenhum passo: **Extensão: Conectada · Firefox** em Integrações. Abra uma aba do Meet, inicie uma gravação no painel e confira o **Vínculo** (a aba aparece vinculada).

### 8. Reiniciar o Mac

Reinicie o Mac, abra o Timbro e o Firefox e repita a conferência do passo 7. O que o critério pede: **nenhum passo de instalação ou de registro** (nada de `make`, de **Instalar ponte** nem de recarregar a extensão). O Timbro instalado agora abre sozinho no login: **Abrir ao iniciar sessão** entrou depois deste ticket (Configurações › Geral, veja os [limites](#limites-desta-entrega)). Se o Firefox abrir antes do Timbro, o popup mostra o estado de ponte sem app e basta **Reconectar** depois de abrir o app (especificação, 8.5).

### 9. Capturar o `about:addons`

Salve em `docs/evidencias/15/about-addons.png` a captura de `about:addons › Extensões` mostrando o Timbro instalado e ativado (depois do passo 8, de preferência). Marque o último critério no [ticket](../../tickets/15-instalacao-persistente.md) e mude o status para **feito**.

## Se algo der errado

| O que você vê | O que fazer |
|---|---|
| `make ext-sign`: "Faltam as chaves da AMO" | Exporte `AMO_JWT_ISSUER` e `AMO_JWT_SECRET` no mesmo terminal e rode de novo. |
| `make ext-sign`: "A AMO já tem a versão" | Aumente `version` em `Extension/manifests/firefox.json`. |
| `make ext-sign`: "Unauthorized" ou "Signature verification failed" | Chave ou segredo errados, ou o segredo foi regerado: gere de novo na página das chaves. |
| `make install`: "já existe e não é do host de teste…" | Há outro `com.kauanbarateli.timbro.json` em `~/Library/Application Support/Mozilla/NativeMessagingHosts/`. Veja o `path` dele; se for resto de teste, apague-o à mão e rode de novo. |
| `make install`: "o Timbro está aberto" | ⌘Q no Timbro e rode de novo. |
| `make install`: "sem permissão de escrita em /Applications" | O seu usuário precisa ser administrador do Mac. O script nunca usa `sudo`. |
| O macOS pede de novo microfone e áudio | O app foi assinado ad-hoc. Rode `make signing` e `make install` de novo. |
| **Testar** reprova o socket | O Timbro não está aberto, ou está aberto em outro caminho. Abra o de `/Applications`. |
| O Firefox não conecta depois do `make install` | Feche e abra o Firefox: ele só relê o manifesto ao iniciar. |

## Critérios do ticket

- [x] **As chaves AMO ficam em variáveis de ambiente locais, fora do git e dos logs.** O script só lê `AMO_JWT_ISSUER` e `AMO_JWT_SECRET` do ambiente, passa-as ao `web-ext` por variáveis de ambiente (não por argumento) e filtra a saída. Testado com um servidor local no lugar da AMO (`Extension/test/release-scripts.test.ts`): a chave chega como JWT assinado com o segredo do ambiente, **não aparece na lista de processos** enquanto o `web-ext` fala com a AMO, e **não aparece no terminal nem quando o servidor a devolve na resposta**. O que fica com você: criar as chaves e colocá-las no ambiente.
- [ ] **Teste depois de reiniciar o Mac: vínculo funciona sem nenhum passo manual.** Depende de você (passos 3 a 8). O que dá para provar sem você está provado: o manifesto aponta para o executável dentro do app (que não muda ao reiniciar), a instalação não registra nada que dependa da sessão, e o vínculo roda de ponta a ponta no e2e da ponte com o host registrado.

## O que foi provado nesta máquina

Sem tocar no `/Applications`, no host instalado nem na AMO.

| Arquivo | O que prova |
|---|---|
| [`test-install-scripts.txt`](test-install-scripts.txt) | `App/Scripts/test-install-scripts.sh`: `install-app.sh` e `uninstall-app.sh` num `HOME` e numa pasta de aplicativos descartáveis (`TIMBRO_APPLICATIONS_DIR`). Instala, reinstala, troca o manifesto de desenvolvimento (inclusive no formato do app) e apaga a cópia sem uso, troca o de teste do ticket 12, **recusa** manifesto de outra origem sem copiar nada, recusa app que não é o Timbro, pasta sem escrita e Timbro aberto, e desfaz sem tocar em sessões. No fim confere que o manifesto e o `/Applications/Timbro.app` de verdade ficaram como estavam. |
| [`release-install-descartavel.txt`](release-install-descartavel.txt) | O `Timbro.app` **de verdade**, compilado em Release (`make build CONFIG=Release`), instalado e desinstalado com esses scripts num destino descartável: identificador certo, ponte executável dentro do app, assinatura da cópia íntegra (`codesign --verify --deep --strict`) e manifesto igual ao da especificação, 8.7. |
| [`ext-package.txt`](ext-package.txt) | `make ext-package`: o XPI sem assinatura e a lista do que ele contém (manifesto, scripts, popup e ícones; nada de fonte, teste, mapa ou `META-INF`). |
| `make-test.txt`, `make-lint.txt`, `make-build.txt` | `make test` (testes do `TimbroKit`, da extensão e dos scripts do host e da instalação), `make lint` e `make build`. |
| `host-dev-e2e/` | Depois de tudo, `make install-host` reinstalou o host de desenvolvimento e o e2e da ponte (`node App/Scripts/e2e/run-ponte.mjs`) passou: o host desta máquina continua instalado e funcionando. |

Os testes em si:

- `Packages/TimbroKit/Tests/TimbroKitTests/Bridge/BridgeInstallerTests.swift`: o app em `/Applications` aponta para o executável dele; um manifesto que ainda aponta para a cópia de desenvolvimento vira **Instalada (cópia de desenvolvimento)** e **Instalar ponte** o troca e apaga a cópia (sem tocar nas sessões); **Remover** em `/Applications` apaga só o manifesto e **Testar** reconhece a instalação.
- `Extension/test/release-scripts.test.ts`: o XPI (conteúdo, manifesto, repetição), as chaves ausentes, e a chave que não vaza (processos e terminal), com um servidor local no lugar da AMO.
- `App/Scripts/test-install-scripts.sh`, já parte do `make test` (`make test-host`).

## Limites desta entrega

- **Início de sessão:** este ticket não registrava item de início de sessão. Em 02/12 o Kauan pediu a opção: o Timbro de `/Applications` se registra na primeira abertura, e **Abrir ao iniciar sessão** fica em Configurações › Geral (evidência em [docs/evidencias/18/](../18/README.md#abrir-ao-iniciar-sessão)). O `make uninstall` não mexe nesse registro: desligue o interruptor antes.
- **Atualizar o Timbro:** `make install` de novo troca o app por inteiro. Com o Timbro aberto ele recusa; feche antes.
- **Extensão e Firefox:** a extensão assinada vale para o Firefox em que você a instalou. Outro perfil ou outro Mac pede o mesmo XPI instalado de novo. Cada mudança no código da extensão pede uma versão nova no manifesto e uma nova assinatura.
- **Sem notarização:** o app continua assinado com o seu Personal Team (ou ad-hoc), não notarizado. Num Mac que baixe o app de fora, o Gatekeeper reclama; para o seu uso, instalado por `make install`, não.
