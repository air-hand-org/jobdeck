DOCS_ARCHITECTURE := 'docs/architecture'
DOCS_BASE_PATH ?= /

.PHONY: doc-debug
doc-debug:
	@likec4 start $(DOCS_ARCHITECTURE) --theme dark

.PHONY: doc-build
doc-build:
	@rm -rf pages/architecture && likec4 build $(DOCS_ARCHITECTURE) --theme dark --base "$(DOCS_BASE_PATH)" --use-hash-history --no-use-dot --output pages/architecture
