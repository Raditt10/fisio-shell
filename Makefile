PREFIX ?= $(HOME)/.local
SHELL_FILES := bin/fisio lib/*.sh lib/commands/*.sh install.sh uninstall.sh tests/*.sh completions/fisio.bash scripts/*.sh

.PHONY: help install uninstall lint test check preview

help: ## Show available targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  \033[38;5;43m%-10s\033[0m %s\n", $$1, $$2}'

install: ## Install fisio to $(PREFIX)
	./install.sh --prefix "$(PREFIX)"

uninstall: ## Uninstall fisio from $(PREFIX)
	./uninstall.sh --prefix "$(PREFIX)"

lint: ## Run ShellCheck
	shellcheck $(SHELL_FILES)

test: ## Run the test suite
	bash tests/run.sh

check: lint test ## Lint + test

preview: ## Regenerate preview images in docs/assets
	bash scripts/make-previews.sh
