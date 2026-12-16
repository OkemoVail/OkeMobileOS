.PHONY: help check
.DEFAULT_GOAL := help

help:
	@printf '%s\n' 'okemOS: preparation only (no build or device targets)' '  make help   Show this help' '  make check  Report local tools and workspace free space; no installs'

check:
	python3 scripts/check-host.py
