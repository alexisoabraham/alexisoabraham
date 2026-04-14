APP      := NVMeHealth
DIST     := dist
BUNDLE   := $(DIST)/$(APP).app

.PHONY: all app run debug clean install open help

all: app

app: ## Build a release .app bundle in ./dist
	./build-app.sh

debug: ## Build a debug .app bundle
	./build-app.sh --debug

run: ## Build and launch the app
	./build-app.sh --run

open: ## Reveal the built .app in Finder
	open -R $(BUNDLE)

install: app ## Move the built .app into /Applications
	rm -rf /Applications/$(APP).app
	mv $(BUNDLE) /Applications/

clean: ## Remove build artifacts
	rm -rf .build $(DIST)

help: ## Show this help
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)
