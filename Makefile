PREFIX ?= $(HOME)/.local
SHELL_FILES := bin/fisio lib/*.sh lib/commands/*.sh install.sh uninstall.sh tests/*.sh completions/fisio.bash scripts/*.sh

.PHONY: help install uninstall lint test check preview

help: ## Tampilkan target yang tersedia
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  \033[38;5;43m%-10s\033[0m %s\n", $$1, $$2}'

install: ## Pasang fisio ke $(PREFIX)
	./install.sh --prefix "$(PREFIX)"

uninstall: ## Copot fisio dari $(PREFIX)
	./uninstall.sh --prefix "$(PREFIX)"

lint: ## Jalankan ShellCheck
	shellcheck $(SHELL_FILES)

test: ## Jalankan test suite
	bash tests/run.sh

check: lint test ## Lint + test

preview: ## Buat ulang gambar pratinjau di docs/assets
	bash scripts/make-previews.sh
