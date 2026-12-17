.PHONY: help check icons icons-check
.DEFAULT_GOAL := help

help:
	@printf '%s\n' 'okemOS: preparation only (no build or device targets)' '  make help   Show this help' '  make check  Report local tools and workspace free space; no installs' '  make icons  Regenerate app icons from ui/qml/assets/icons/icons.json' '  make icons-check  Fail if generated icons are stale'

check:
	python3 scripts/check-host.py

icons:
	python3 scripts/generate-icons.py

icons-check:
	python3 scripts/generate-icons.py --check
