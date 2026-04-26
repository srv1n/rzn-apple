DEFAULT_PREFIX := $(shell if [ -d /opt/homebrew/bin ] && [ -w /opt/homebrew/bin ]; then printf /opt/homebrew; else printf /usr/local; fi)
PREFIX ?= $(DEFAULT_PREFIX)
BINDIR ?= $(PREFIX)/bin
BIN := bin/macos/arm64/rzn-apple-foundation

.PHONY: all build test smoke adapter-proof-dataset adapter-proof-fun-dataset package release-package plugin-package install install-user release release-new new uninstall clean

all: build

build:
	./scripts/build.sh

test:
	swift test

smoke: build
	./scripts/smoke.sh "$(BIN)"

adapter-proof-dataset:
	python3 scripts/prepare-adapter-proof-dataset.py --dataset banking77

adapter-proof-fun-dataset:
	python3 scripts/prepare-adapter-proof-dataset.py --dataset tweet_emoji --train-limit 2000 --eval-limit 500

package: release-package

release-package: build
	./scripts/package-release.sh

plugin-package: build
	./scripts/package-plugin.sh

release: release-new

new:
	@true

release-new:
	./scripts/release-new.sh "$(BUMP)"

install: build
	mkdir -p "$(DESTDIR)$(BINDIR)"
	@test -w "$(DESTDIR)$(BINDIR)" || { \
		echo "Install path is not writable: $(DESTDIR)$(BINDIR)" >&2; \
		echo "Use: sudo make install PREFIX=$(PREFIX)" >&2; \
		echo "Or:  make install-user" >&2; \
		exit 1; \
	}
	install -m 755 "$(BIN)" "$(DESTDIR)$(BINDIR)/rzn-apple-foundation"
	ln -sf rzn-apple-foundation "$(DESTDIR)$(BINDIR)/rzn-apple"
	@echo "Installed $(DESTDIR)$(BINDIR)/rzn-apple-foundation"
	@echo "Alias installed $(DESTDIR)$(BINDIR)/rzn-apple"

install-user:
	$(MAKE) install PREFIX="$(HOME)/.local"

uninstall:
	rm -f "$(DESTDIR)$(BINDIR)/rzn-apple" "$(DESTDIR)$(BINDIR)/rzn-apple-foundation"

clean:
	rm -rf .build bin dist
