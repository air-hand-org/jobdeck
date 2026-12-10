ASPIRE_MK := $(lastword $(MAKEFILE_LIST))
ASPIRE_MK_DIR := $(dir $(abspath $(ASPIRE_MK)))
APPHOSTS_CSPROJ := $(ASPIRE_MK_DIR)../apphosts/Apphosts.csproj

.PHONY: run
run: export DEBUG ?= false # (true/false)
run:
	@aspire run --apphost $(APPHOSTS_CSPROJ)
