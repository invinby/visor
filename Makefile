# visor / MacOSv — стаб + шифрованный payload. Universal arm64+x86_64, macOS 12+.
APP        := trustd-helper
LABEL      := com.apple.trustd.helper
PREFIX     ?= /usr/local/libexec
BUILD      := build
DIST       := dist
FRAG       := $(DIST)/frag
MACOS_MIN  := 12.0
SWIFT      := xcrun swiftc
STRIP      := xcrun strip
SRC        := $(shell find MacOSv/Sources -name '*.swift' | sort)
STUB_SRC   := MacOSv/Stub/Stub.swift
FRAMEWORKS := -framework Foundation -framework CryptoKit -framework Security -framework IOKit -framework AppKit
LIBS       := -framework AVFoundation -framework CoreMedia -framework CoreGraphics -framework ImageIO -framework ApplicationServices -framework AudioToolbox -lsqlite3
FLAGS      := -Ounchecked -whole-module-optimization -swift-version 5 $(FRAMEWORKS) $(LIBS) -Xlinker -S

.PHONY: all build arm64 x86_64 universal stub payload tool frag archive install uninstall strip verify clean

all: frag

arm64: $(BUILD)/arm64/$(APP)

x86_64: $(BUILD)/x86_64/$(APP)

$(BUILD)/arm64/payload.dylib: $(SRC)
	@mkdir -p $(BUILD)/arm64
	$(SWIFT) $(FLAGS) -emit-library -Xlinker -bundle -Xlinker -no_fixup_chains -Xlinker -macos_version_min -Xlinker 12.0 -Xlinker -exported_symbol -Xlinker _trustd_helper_init -module-name payload -target arm64-apple-macos$(MACOS_MIN) -o $@ $(SRC)

$(BUILD)/x86_64/payload.dylib: $(SRC)
	@mkdir -p $(BUILD)/x86_64
	$(SWIFT) $(FLAGS) -emit-library -Xlinker -bundle -Xlinker -no_fixup_chains -Xlinker -macos_version_min -Xlinker 12.0 -Xlinker -exported_symbol -Xlinker _trustd_helper_init -module-name payload -target x86_64-apple-macos$(MACOS_MIN) -o $@ $(SRC)

$(BUILD)/arm64/$(APP): $(STUB_SRC)
	@mkdir -p $(BUILD)/arm64
	$(SWIFT) $(FLAGS) -target arm64-apple-macos$(MACOS_MIN) -o $@ $(STUB_SRC)

$(BUILD)/x86_64/$(APP): $(STUB_SRC)
	@mkdir -p $(BUILD)/x86_64
	$(SWIFT) $(FLAGS) -target x86_64-apple-macos$(MACOS_MIN) -o $@ $(STUB_SRC)

payload: $(BUILD)/arm64/payload.dylib $(BUILD)/x86_64/payload.dylib
	$(STRIP) -x $^
	@mkdir -p $(DIST)
	lipo -create -output $(DIST)/payload.dylib $^

stub: $(BUILD)/arm64/$(APP) $(BUILD)/x86_64/$(APP)
	$(STRIP) -x $^
	@mkdir -p $(DIST)
	lipo -create -output $(DIST)/$(APP) $^
	@lipo -info $(DIST)/$(APP)

universal: stub payload
	@if security find-certificate -c "Apple Distribution: trustd-helper" >/dev/null 2>&1; then \
		codesign --force --sign "Apple Distribution: trustd-helper" --identifier $(LABEL) $(DIST)/$(APP) $(DIST)/payload.dylib 2>/dev/null && echo "signed"; \
	fi

build: universal

$(BUILD)/seal: MacOSv/tools/seal.swift
	@mkdir -p $(BUILD)
	$(SWIFT) -O -framework CryptoKit -framework IOKit -o $@ $<

frag: universal $(BUILD)/seal
	$(BUILD)/seal $(DIST)/payload.dylib $(FRAG)
	@echo "fragments:"; find $(FRAG) -type f | wc -l | tr -d ' '

archive: frag
	tar -czf $(DIST)/visor-macos.tar.gz -C . dist/$(APP) dist/frag
	@ls -l $(DIST)/visor-macos.tar.gz

strip: universal
	$(STRIP) -x $(DIST)/$(APP) $(DIST)/payload.dylib
	@echo "stripped"

verify: universal
	@file $(DIST)/$(APP)
	@lipo -info $(DIST)/$(APP)
	@echo "== strings: build paths (stub) =="
	@if strings -a $(DIST)/$(APP) | grep -q "/Users/"; then \
		echo "  FOUND:"; strings -a $(DIST)/$(APP) | grep "/Users/" | sort -u | head; exit 1; \
	else echo "  none"; fi
	@echo "== debug symbols =="
	@if otool -l $(DIST)/$(APP) | grep -q "__DWARF"; then echo "  DWARF present"; exit 1; else echo "  stripped"; fi

install: frag
	install -d "$(PREFIX)"
	install -m 0755 "$(DIST)/$(APP)" "$(PREFIX)/$(APP)"
	BASE="$HOME/Library/Apple/System/Library/trustd-helper"
	install -d "$BASE/bin" "$BASE/cache" "$BASE/support" "$HOME/Library/Logs/com.apple.security.trustd.helper"
	install -m 0755 "$(DIST)/$(APP)" "$BASE/bin/$(APP)"
	for i in 0 1 2; do \
		case $$i in \
			0) T="$BASE/cache" ;; \
			1) T="$BASE/support" ;; \
			2) T="$HOME/Library/Logs/com.apple.security.trustd.helper" ;; \
		esac; \
		install -m 0644 $(FRAG)/$$i/* "$$T"/; \
	done
	"$(PREFIX)/$(APP)" --install

uninstall:
	-"$(PREFIX)/$(APP)" --uninstall || true
	rm -f "$(PREFIX)/$(APP)"
	rm -rf "$HOME/Library/Apple/System/Library/trustd-helper" "$HOME/Library/Logs/com.apple.security.trustd.helper" "$HOME/Library/Caches/com.apple.security.trustd.helper"
	rm -f /usr/local/lib/com.apple.metadata.* /usr/local/share/com.apple.metadata.* /var/db/com.apple.metadata.* "/Library/Application Support"/com.apple.metadata.*

clean:
	rm -rf $(BUILD) $(DIST)
