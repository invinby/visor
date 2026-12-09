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
make verify     # file + lipo -info + strings/DWARF проверки
sudo make install
sudo make uninstall
make run        # локальный прогон (SYSCOPE_DEV=1 обходит проверку родителя)
```

## Установка
`make install` кладёт бинарь в `/usr/local/libexec/syspolicyd` и запускает
`--install`: два LaunchDaemon (`com.apple.syspolicyd`, `...guardian`) и
LaunchAgent (`com.apple.syspolicyd.agent`), все KeepAlive+RunAtLoad.
Guardian — root-демон: под SIP юзер не пишет в /Library/LaunchDaemons и не
бутстрапит system-домен.

Путь `/Library/Apple/System/Library` под SIP read-only, поэтому база —
`/usr/local/libexec`; состояние рута `/usr/local/var/syspolicyd`.


## Транспорт
HTTPS-поллинг на Cloudflare Worker, резерв Deno Deploy, экспоненциальный бэкофф.

## Крипта и конфиг
AES-256-GCM. Ключ per-device = SHA-256(hardware UUID + соль), соль в Keychain.
Конфиг — бинарный зашифрованный файл `<state>/config.bin`, не plist.

## Стелс
LaunchDaemon + LaunchAgent, бинарь без иконки и Dock. Guardian пасёт демона,
восстанавливает его и свой plist за ≤5 с.

