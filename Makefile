# Timbro · comandos do dia a dia. Rode `make help`.
#
# O xcode-select desta máquina aponta para as Command Line Tools. O Makefile usa o Xcode inteiro,
# sem sudo, por DEVELOPER_DIR. Para outro Xcode:
#   make run DEVELOPER_DIR=/caminho/Xcode.app/Contents/Developer
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

SHELL := /bin/bash -o pipefail

KIT       := Packages/TimbroKit
EXT       := Extension
PROJECT   := App/Timbro.xcodeproj
DERIVED   := build/DerivedData
# Debug por padrão. `make install` compila em Release por conta própria (CONFIG=Release).
CONFIG    ?= Debug
APP       := $(DERIVED)/Build/Products/$(CONFIG)/Timbro.app
APP_RELEASE := $(DERIVED)/Build/Products/Release/Timbro.app
SIGNING   := App/Signing.local.xcconfig
SWIFT_SRC := $(KIT) App/Sources

.DEFAULT_GOAL := help
.PHONY: help test test-swift test-ext test-host test-release eval eval-rapido lint lint-swift lint-ext project build run check-installed-closed ext-run ext-package ext-sign signing seed-kit seed-app derived-dir install uninstall update status release install-host uninstall-host modelos-preparo clean

help: ## Lista os comandos
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  make %-14s %s\n", $$1, $$2}'

# --- Testes e lint ---------------------------------------------------------------------------

test: test-swift test-ext test-host ## Testes do pacote Swift, da extensão e dos scripts do host

test-swift: seed-kit ## Testes do pacote TimbroKit
	swift test --package-path $(KIT)

test-ext: $(EXT)/node_modules ## Testes da extensão (vitest)
	pnpm --dir $(EXT) test

test-host: ## Testes do install-host, install-app, update e status, num HOME descartável
	App/Scripts/test-host-scripts.sh
	App/Scripts/test-install-scripts.sh
	App/Scripts/test-update-scripts.sh

lint: lint-swift lint-ext ## swift-format, tsc e web-ext lint

lint-swift:
	swift format lint --strict --recursive $(SWIFT_SRC)

lint-ext: $(EXT)/node_modules
	pnpm --dir $(EXT) run lint

# --- Avaliação de transcrição (ticket 36) ------------------------------------------------------

# Fora do make test: precisa dos modelos no Mac (cache do FluidAudio e os da Apple) e o completo leva
# dezenas de minutos. O corpus sintético é gerado fora do git, em ~/TimbroProvas/36. Ver Eval/README.md.
eval: seed-kit ## Mede os motores no corpus sintético e escreve docs/evidencias/36/resultados.md e .json
	Eval/rodar.sh completo

eval-rapido: seed-kit ## Um clipe de cada conjunto, uma vez, conferido contra os pisos de Eval/pisos.json
	Eval/rodar.sh rapido

# --- App -------------------------------------------------------------------------------------

project: ## Gera App/Timbro.xcodeproj a partir de App/project.yml
	@command -v xcodegen >/dev/null || { echo "Falta o XcodeGen: brew install xcodegen" >&2; exit 1; }
	cd App && xcodegen generate --spec project.yml

build: project seed-app ## Compila o app em build/DerivedData
	@if [ ! -f $(SIGNING) ]; then \
	  echo "AVISO: $(SIGNING) não existe. O app vai ser assinado ad-hoc e o macOS vai pedir as"; \
	  echo "       permissões de microfone e áudio a cada build. Rode: make signing"; \
	fi
	@mkdir -p build
	@echo "Compilando o Timbro…"
	@xcodebuild -project $(PROJECT) -scheme Timbro -configuration $(CONFIG) \
	  -destination 'platform=macOS,arch=arm64' -derivedDataPath $(DERIVED) build \
	  > build/xcodebuild.log 2>&1 \
	  || { grep -E 'error:' build/xcodebuild.log | sort -u; \
	       echo "FALHOU. Log completo em build/xcodebuild.log" >&2; exit 1; }
	@grep -E 'warning:' build/xcodebuild.log | grep -v appintentsmetadataprocessor | sort -u || true
	@$(LSREGISTER) -u "$$(cd $(APP) && pwd -P)" 2>/dev/null || true
	@echo "Compilado: $(APP)"

# O Timbro do dia a dia é o instalado (ticket 32), e o `pkill -x Timbro` do make run o fecharia,
# talvez no meio de uma gravação. Com ele aberto, o make run recusa: antes de compilar e de novo
# antes de fechar qualquer coisa.
INSTALLED_EXE := $(or $(TIMBRO_APPLICATIONS_DIR),/Applications)/Timbro.app/Contents/MacOS/Timbro
define require_installed_closed
@pids="$$(/usr/bin/python3 -I App/Scripts/app-state.py pids "$(INSTALLED_EXE)")" || exit 1; \
if [ -n "$$pids" ]; then \
  echo "O Timbro instalado está aberto, e o make run o fecharia, talvez no meio de uma gravação." >&2; \
  echo "Saia dele antes (ícone na barra de menus › Sair). Para atualizar o instalado, é o make update." >&2; \
  exit 1; \
fi
endef

check-installed-closed:
	$(require_installed_closed)

modelos-preparo: build ## Baixa os pesos dos preparos do áudio para a pasta Modelos do app (é do Kauan: usa a rede)
	$(APP)/Contents/MacOS/Timbro --baixar-modelos-de-preparo
	@$(LSREGISTER) -u "$$(cd $(APP) && pwd -P)" 2>/dev/null || true

run: check-installed-closed build ## Compila e abre o Timbro Debug (reinicia o que estiver aberto; recusa com o instalado aberto)
	$(require_installed_closed)
	@pkill -x Timbro || true
	open $(APP)

signing: ## Gera App/Signing.local.xcconfig com o seu Personal Team (fora do git)
	App/Scripts/gen-signing.sh

# O FluidAudio (diarização, ticket 09) declara um binário que o SwiftPM baixa com travas em algumas
# redes. Estes dois alvos o semeiam (SHA-256 conferido) antes de o SwiftPM precisar dele; não fazem
# nada se ele já está lá. Detalhes em App/Scripts/seed-fluidaudio-artifact.sh.
seed-kit:
	@App/Scripts/seed-fluidaudio-artifact.sh $(KIT)/.build

seed-app: derived-dir
	@App/Scripts/seed-fluidaudio-artifact.sh $(DERIVED)/SourcePackages

# A compilação mora em build/DerivedData.noindex: o sufixo tira os apps compilados do Spotlight, e o
# build sai do LaunchServices logo depois do xcodebuild, para o Mac mostrar um Timbro só, o de
# Aplicativos (04/12). build/DerivedData continua valendo como link, para os roteiros e a
# documentação. Um build/DerivedData de verdade, de antes desta regra, vira o .noindex.
derived-dir:
	@mkdir -p build
	@if [ -L $(DERIVED) ]; then :; \
	elif [ -d $(DERIVED) ]; then rm -rf $(DERIVED).noindex && mv $(DERIVED) $(DERIVED).noindex \
	  && ln -s DerivedData.noindex $(DERIVED); \
	else mkdir -p $(DERIVED).noindex && ln -s DerivedData.noindex $(DERIVED); fi

# --- Instalação estável (ticket 15) ----------------------------------------------------------

install: ## Compila em Release, copia o Timbro.app para /Applications e registra a ponte apontando para lá
	$(MAKE) build CONFIG=Release
	App/Scripts/install-app.sh $(APP_RELEASE)

uninstall: ## Remove o Timbro de /Applications e o registro da ponte (não apaga sessões nem preferências)
	App/Scripts/uninstall-app.sh

# --- Atualização do Timbro instalado (ticket 32) -----------------------------------------------

# O primeiro --conferir recusa uma gravação em andamento antes de gastar a compilação. O
# update-app.sh confere tudo de novo antes de fechar o app. A compilação sai do LaunchServices logo
# depois, para o Mac abrir só o Timbro instalado.
update: ## Atualiza o Timbro instalado sem cortar gravação: compila em Release, fecha, troca e reabre
	App/Scripts/update-app.sh --conferir
	$(MAKE) build CONFIG=Release
	@$(LSREGISTER) -u "$$(cd $(APP_RELEASE) && pwd -P)" 2>/dev/null || true
	App/Scripts/update-app.sh $(APP_RELEASE)

status: ## Diz o que o Timbro instalado está fazendo: app, processos, sessões e ponte (só lê)
	@App/Scripts/app-status.sh

# --- Distribuição pela página (tickets 25 e 20) ------------------------------------------------

# O que vai para a página (D20), sempre com os mesmos nomes. A compilação fica numa pasta à parte,
# para a assinatura ad hoc não se misturar com a do `make install`. O sufixo .noindex tira essa
# pasta do Spotlight, e o app compilado sai do LaunchServices logo depois do xcodebuild: o Timbro
# que o Mac mostra continua sendo só o que está em uso.
RELEASE_OUT     ?= site/downloads
RELEASE_DIR     := build/release.noindex
RELEASE_DERIVED := $(RELEASE_DIR)/DerivedData
RELEASE_APP     := $(RELEASE_DERIVED)/Build/Products/Release/Timbro.app
# Onde o zip do Chrome é gerado e o XPI assinado é procurado (o teste usa outra pasta).
RELEASE_EXTENSION_DIR := $(or $(TIMBRO_RELEASE_EXTENSION_DIR),$(CURDIR)/build/extension)
# Vale só no `make release`, por cima do Signing.xcconfig e do Signing.local.xcconfig.
ADHOC_SIGNING   := CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  PROVISIONING_PROFILE_SPECIFIER= CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
LSREGISTER      := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

release: project derived-dir $(EXT)/node_modules ## Gera em site/downloads o app (ad hoc), a extensão do Chrome, o XPI assinado, se houver, e o versao.json
	@App/Scripts/seed-fluidaudio-artifact.sh $(DERIVED)/SourcePackages
	@mkdir -p $(RELEASE_DIR)
	@echo "Empacotando a extensão…"
	@pnpm --dir $(EXT) run package --out="$(RELEASE_EXTENSION_DIR)" > $(RELEASE_DIR)/extensao.log 2>&1 \
	  || { cat $(RELEASE_DIR)/extensao.log; echo "FALHOU ao empacotar a extensão" >&2; exit 1; }
	@echo "Compilando o Timbro para distribuição (Release, assinatura ad hoc)…"
	@xcodebuild -project $(PROJECT) -scheme Timbro -configuration Release \
	  -destination 'platform=macOS,arch=arm64' -derivedDataPath $(RELEASE_DERIVED) \
	  -clonedSourcePackagesDirPath "$(CURDIR)/$(DERIVED)/SourcePackages" \
	  build $(ADHOC_SIGNING) > $(RELEASE_DIR)/xcodebuild.log 2>&1 \
	  || { grep -E 'error:' $(RELEASE_DIR)/xcodebuild.log | sort -u; \
	       echo "FALHOU. Log completo em $(RELEASE_DIR)/xcodebuild.log" >&2; exit 1; }
	@$(LSREGISTER) -u "$(CURDIR)/$(RELEASE_APP)" 2>/dev/null || true
	@App/Scripts/release.sh $(RELEASE_APP) $(RELEASE_OUT)

test-release: ## Roda o make release numa pasta descartável e confere o que sai (compila em Release)
	App/Scripts/test-release.sh

# --- Ponte do navegador (desenvolvimento) ------------------------------------------------------

BRIDGE := $(APP)/Contents/Helpers/timbro-bridge

install-host: build ## Copia o timbro-bridge para Application Support e registra a ponte nos navegadores
	App/Scripts/install-host.sh $(BRIDGE)

uninstall-host: ## Remove o host registrado por install-host
	App/Scripts/uninstall-host.sh

# --- Extensão --------------------------------------------------------------------------------

ext-run: $(EXT)/node_modules ## Abre o Firefox com a extensão carregada (web-ext run)
	TIMBRO_FIREFOX="$${TIMBRO_FIREFOX:-/Applications/Firefox.app}" pnpm --dir $(EXT) run dev

ext-package: $(EXT)/node_modules ## Empacota a extensão em build/extension/: o XPI sem assinatura e o zip do Chrome
	pnpm --dir $(EXT) run package

ext-sign: $(EXT)/node_modules ## Assina a extensão como não listada na AMO (chaves em AMO_JWT_ISSUER e AMO_JWT_SECRET)
	pnpm --dir $(EXT) run sign

$(EXT)/node_modules: $(EXT)/pnpm-lock.yaml
	pnpm --dir $(EXT) install --frozen-lockfile
	@touch $@

clean: ## Apaga o build, o dist da extensão e o projeto gerado
	rm -rf build
	rm -rf Extension/dist Extension/dist-chrome
	rm -rf App/Timbro.xcodeproj
	rm -rf App/Generated
	rm -rf Packages/TimbroKit/.build
