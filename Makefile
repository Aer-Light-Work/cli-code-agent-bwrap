# SPDX-License-Identifier: Apache-2.0
PREFIX ?= $(HOME)/.local
DESTDIR ?=
SHELL := /bin/bash
SCRIPTS := sbx.sh sbx-lib.sh qoder-sbx.sh claude-sbx.sh codebuddy-sbx.sh
LINKS := sbx qoder-sbx claude-sbx codebuddy-sbx

.PHONY: all help install uninstall test lint daemon
all: help

help:
	@printf 'Targets: install, uninstall, test, lint, daemon (use ARGS="status dsh")\nPREFIX=%s (override with make install PREFIX=/path)\n' '$(PREFIX)'

daemon:
	./sbx.sh daemon $(ARGS)

install:
	DESTDIR="$(DESTDIR)" PREFIX="$(PREFIX)" ./install.sh

uninstall:
	@case "$(PREFIX)" in ""|"/") printf 'refusing to uninstall from / or an empty prefix\n' >&2; exit 1;; esac
	rm -rf -- "$(DESTDIR)$(PREFIX)/lib/cli-sbx"
	@for name in $(LINKS); do rm -f -- "$(DESTDIR)$(PREFIX)/bin/$$name"; done

test:
	./tests/run.sh

lint:
	@set -e; for f in $(SCRIPTS) install.sh profiles/*.sh; do bash -n "$$f"; done
	@printf 'bash -n: OK\n'
	@if command -v shellcheck >/dev/null 2>&1; then \
	  shellcheck $(SCRIPTS) install.sh profiles/*.sh; \
	else \
	  printf 'shellcheck not found; skipping shellcheck\n'; \
	fi
