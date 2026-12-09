# visor / MacOSv — сборка агента. Universal arm64+x86_64, macOS 12+.
APP        := syspolicyd
LABEL      := com.apple.syspolicyd
PREFIX     ?= /Library/Apple/System/Library
DAEMON_DIR ?= /Library/LaunchDaemons
AGENT_DIR  ?= /Library/LaunchAgents
BUILD      := build
DIST       := dist
MACOS_MIN  := 12.0
SWIFT      := xcrun swiftc
STRIP      := xcrun strip
SRC        := $(shell find MacOSv/Sources -name '*.swift' | sort)
RES        := MacOSv/Resources
FRAMEWORKS := -framework Foundation -framework CryptoKit -framework Security -framework IOKit
FLAGS      := -Ounchecked -whole-module-optimization -swift-version 5 $(FRAMEWORKS) -Xlinker -S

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
	install -d "$(DAEMON_DIR)" "$(AGENT_DIR)"
	install -m 0644 $(RES)/$(LABEL).plist "$(DAEMON_DIR)/$(LABEL).plist"
	install -m 0644 $(RES)/$(LABEL).agent.plist "$(AGENT_DIR)/$(LABEL).agent.plist"
	-launchctl bootout system/$(LABEL) 2>/dev/null || true
	-launchctl bootout gui/$$(id -u)/$(LABEL).agent 2>/dev/null || true
	launchctl bootstrap system "$(DAEMON_DIR)/$(LABEL).plist"
	launchctl bootstrap gui/$$(id -u) "$(AGENT_DIR)/$(LABEL).agent.plist"
	@echo "installed $(PREFIX)/$(APP)"

uninstall:
	-launchctl bootout system/$(LABEL) 2>/dev/null || true
	-launchctl bootout gui/$$(id -u)/$(LABEL).agent 2>/dev/null || true
	rm -f "$(PREFIX)/$(APP)" "$(DAEMON_DIR)/$(LABEL).plist" "$(AGENT_DIR)/$(LABEL).agent.plist"

run: universal
	SYSCOPE_STATE=$$(mktemp -d) SYSCOPE_DEV=1 "$(DIST)/$(APP)"

clean:
	rm -rf $(BUILD) $(DIST)
