# visor

Стелс-агент под macOS. Swift, без внешних пакетов, universal arm64+x86_64, macOS 12+.

## Структура
- `MacOSv/` — macOS-агент (Swift, Makefile)
- `WinOSv/` — Windows-агент (заготовка)
- `ServerTgBot/` — транспорт (Cloudflare Worker, резерв Deno Deploy)
- `docs/` — документация
- `_ref_xider/` — референс, только идеи

## Сборка
```
make            # universal в dist/syspolicyd
make verify     # file + lipo -info
sudo make install
sudo make uninstall
make run        # локальный прогон с временным SYSCOPE_STATE
```

## Транспорт
HTTPS-поллинг на Cloudflare Worker, резерв Deno Deploy, экспоненциальный бэкофф.

## Крипта и конфиг
AES-256-GCM. Ключ per-device = SHA-256(hardware UUID + соль), соль в Keychain.
Конфиг — бинарный зашифрованный файл `<state>/config.bin`, не plist.

## Стелс
LaunchDaemon + LaunchAgent как второй триггер, бинарь в
`/Library/Apple/System/Library/syspolicyd`, без иконки и Dock.
