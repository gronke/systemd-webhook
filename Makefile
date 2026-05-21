PREFIX     ?= /usr/local
LIBEXECDIR ?= $(PREFIX)/libexec/systemd-webhook
UNITDIR    ?= /etc/systemd/system

METHODS  := plain aes tls
EXAMPLES := echo journal docker-run podman-run

INSTALL := install

.PHONY: all install uninstall check test help

all: help

help:
	@echo "Targets:"
	@echo "  install    install scripts to \$$LIBEXECDIR ($(LIBEXECDIR))"
	@echo "             and units to \$$UNITDIR ($(UNITDIR))"
	@echo "  uninstall  reverse of install"
	@echo "  check      run systemd-analyze verify on all units"
	@echo "  test       local end-to-end test (requires systemd-socket-activate)"
	@echo ""
	@echo "Variables: PREFIX=$(PREFIX) LIBEXECDIR=$(LIBEXECDIR) UNITDIR=$(UNITDIR) DESTDIR=$(DESTDIR)"

install:
	@set -eu; \
	for m in $(METHODS); do \
		if [ -f methods/$$m/$$m.sh ]; then \
			$(INSTALL) -Dm755 methods/$$m/$$m.sh \
				$(DESTDIR)$(LIBEXECDIR)/methods/$$m/$$m.sh; \
		fi; \
		for u in methods/$$m/*.service methods/$$m/*.socket; do \
			[ -f "$$u" ] || continue; \
			$(INSTALL) -Dm644 "$$u" $(DESTDIR)$(UNITDIR)/$$(basename "$$u"); \
		done; \
	done; \
	for e in $(EXAMPLES); do \
		if [ -f examples/$$e/$$e.sh ]; then \
			$(INSTALL) -Dm755 examples/$$e/$$e.sh \
				$(DESTDIR)$(LIBEXECDIR)/examples/$$e/$$e.sh; \
		fi; \
	done
	@if [ -z "$(DESTDIR)" ] && command -v systemctl >/dev/null 2>&1; then \
		systemctl daemon-reload; \
		echo "systemctl daemon-reload done."; \
	else \
		echo "skipping daemon-reload (DESTDIR set or systemctl missing)"; \
	fi
	@echo "Installed. Next steps in README.md."

uninstall:
	@set -eu; \
	for m in $(METHODS); do \
		rm -f $(DESTDIR)$(LIBEXECDIR)/methods/$$m/$$m.sh; \
		rmdir --ignore-fail-on-non-empty $(DESTDIR)$(LIBEXECDIR)/methods/$$m 2>/dev/null || true; \
		rm -f $(DESTDIR)$(UNITDIR)/$$m@.service $(DESTDIR)$(UNITDIR)/$$m@.socket; \
	done; \
	rmdir --ignore-fail-on-non-empty $(DESTDIR)$(LIBEXECDIR)/methods 2>/dev/null || true; \
	for e in $(EXAMPLES); do \
		rm -f $(DESTDIR)$(LIBEXECDIR)/examples/$$e/$$e.sh; \
		rmdir --ignore-fail-on-non-empty $(DESTDIR)$(LIBEXECDIR)/examples/$$e 2>/dev/null || true; \
	done; \
	rmdir --ignore-fail-on-non-empty $(DESTDIR)$(LIBEXECDIR)/examples 2>/dev/null || true; \
	rmdir --ignore-fail-on-non-empty $(DESTDIR)$(LIBEXECDIR) 2>/dev/null || true
	@if [ -z "$(DESTDIR)" ] && command -v systemctl >/dev/null 2>&1; then \
		systemctl daemon-reload; \
	fi

check:
	@command -v systemd-analyze >/dev/null 2>&1 || { \
		echo "systemd-analyze not found (install the systemd package)"; exit 1; }
	@set -eu; \
	found=0; \
	for u in methods/*/*.service methods/*/*.socket; do \
		[ -f "$$u" ] || continue; \
		found=1; \
		echo "verify $$u"; \
		systemd-analyze verify "$$u"; \
	done; \
	[ "$$found" = 1 ] || { echo "no units found"; exit 1; }

test:
	@command -v systemd-socket-activate >/dev/null 2>&1 || { \
		echo "systemd-socket-activate not found"; exit 1; }
	@command -v openssl >/dev/null 2>&1 || { echo "openssl missing"; exit 1; }
	@command -v nc >/dev/null 2>&1 || command -v ncat >/dev/null 2>&1 || { \
		echo "nc/ncat missing"; exit 1; }
	@scripts/smoke-test.sh
