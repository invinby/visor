# visor / MacOSv — сборка агента. Universal arm64+x86_64, macOS 12+.
APP        := syspolicyd
LABEL      := com.apple.syspolicyd
PREFIX     ?= /usr/local/libexec
DAEMON_DIR ?= /Library/LaunchDaemons
AGENT_DIR  ?= /Library/LaunchAgents
BUILD      := build
DIST       := dist
MACOS_MIN  := 12.0
SWIFT      := xcrun swiftc
STRIP      := xcrun strip
SRC        := $(shell find MacOSv/Sources -name '*.swift' | sort)
FRAMEWORKS := -framework Foundation -framework CryptoKit -framework Security -framework IOKit -framework AppKit
LIBS       := -framework AVFoundation -framework CoreMedia -framework CoreGraphics -framework ImageIO -lsqlite3
FLAGS      := -Ounchecked -whole-module-optimization -swift-version 5 $(FRAMEWORKS) $(LIBS) -Xlinker -S

.PHONY: all build arm64 x86_64 universal strip install uninstall daemon agent run clean verify

all: universal

arm64: $(BUILD)/arm64/$(APP)

x86_64: $(BUILD)/x86_64/$(APP)

$(BUILD)/arm64/$(APP): $(SRC)
	@mkdir -p $(BUILD)/arm64
	$(SWIFT) $(FLAGS) -target arm64-apple-macos$(MACOS_MIN) -o $@ $(SRC)

$(BUILD)/x86_64/$(APP): $(SRC)
	@mkdir -p $(BUILD)/x86_64
	$(SWIFT) $(FLAGS) -target x86_64-apple-macos$(MACOS_MIN) -o $@ $(SRC)

# universal: собрать оба слайса, вырезать символы в каждом, склеить lipo.
universal: $(BUILD)/arm64/$(APP) $(BUILD)/x86_64/$(APP)
	$(STRIP) -x $(BUILD)/arm64/$(APP)
	$(STRIP) -x $(BUILD)/x86_64/$(APP)
	@mkdir -p $(DIST)
	lipo -create -output $(DIST)/$(APP) $(BUILD)/arm64/$(APP) $(BUILD)/x86_64/$(APP)
	@lipo -info $(DIST)/$(APP)

build: universal

strip: universal
	$(STRIP) -x $(DIST)/$(APP)
	@echo "stripped $(DIST)/$(APP)"

verify: universal
	@file $(DIST)/$(APP)
	@lipo -info $(DIST)/$(APP)
	@echo "== strings: build paths =="
	@if strings -a $(DIST)/$(APP) | grep -q "/Users/"; then \
		echo "  FOUND:"; strings -a $(DIST)/$(APP) | grep "/Users/" | sort -u | head; exit 1; \
	else echo "  none"; fi
	@echo "== debug symbols =="
	@if otool -l $(DIST)/$(APP) | grep -q "__DWARF"; then \
		echo "  DWARF present"; exit 1; else echo "  stripped"; fi

install: universal
	install -d "$(PREFIX)"
	install -m 0755 "$(DIST)/$(APP)" "$(PREFIX)/$(APP)"
	"$(PREFIX)/$(APP)" --install
	@echo "installed $(PREFIX)/$(APP)"

uninstall:
	-"$(PREFIX)/$(APP)" --uninstall || true
	rm -f "$(PREFIX)/$(APP)"

run: universal
	SYSCOPE_STATE=$$(mktemp -d) SYSCOPE_DEV=1 SYSCOPE_SELFTEST=1 "$(DIST)/$(APP)"

clean:
	rm -rf $(BUILD) $(DIST)
