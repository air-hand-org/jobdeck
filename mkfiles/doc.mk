DOCS_ARCHITECTURE := 'docs/architecture'

.PHONY: doc-debug
doc-debug:
	@likec4 start $(DOCS_ARCHITECTURE) --theme dark

.PHONY: doc-build
doc-build:
	@rm -rf pages/architecture && likec4 build $(DOCS_ARCHITECTURE) --theme dark --output pages/architecture
