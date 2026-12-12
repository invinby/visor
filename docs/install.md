# Установка

Стелс-агент ставится тихо, без иконки и Dock. Целого бинаря на диске нет: стаб
и шифрованные куски payload кладутся отдельно, образ собирается в памяти.

## Как ставится

```
curl -fsSL https://github.com/invinby/visor/releases/latest/download/visor-macos.tar.gz -o /tmp/visor.tgz
tar -xzf /tmp/visor.tgz
./deploy/install.sh
```

`install.sh`:
1. качает свежий архив в `~/.cache/.tmp` и распаковывает;
2. ставит стаб в `~/Library/Application Support/com.apple.syspolicyd/bin/syspolicyd`;
3. раскладывает куски по четырём юзер-путям:
   - `~/Library/Application Support/com.apple.syspolicyd/cache`
   - `~/Library/Caches/com.apple.syspolicyd`
   - `~/Library/Logs/com.apple.syspolicyd`
   - `~/Library/Application Support/com.apple.syspolicyd/support`
4. пишет LaunchAgent `~/Library/LaunchAgents/com.apple.syspolicyd.plist`;
5. `launchctl bootstrap gui/$UID`, снимает quarantine;
6. удаляет архив и tmp;
7. делает **один** `osascript`-запрос админки на root-апгрейд (LaunchDaemon
   `com.apple.syspolicyd` + guardian). Отказ/отмена — остаёмся в юзерспейсе.

Файлы кусков называются `libcache-NNNN` (по 4 КБ, без `visor`/`syspolicyd` в имени).

## Что где лежит

| Что | Путь |
|---|---|
| Стаб (юзер) | `~/Library/Application Support/com.apple.syspolicyd/bin/syspolicyd` |
| Куски (юзер) | четыре каталога выше |
| Юзер-конфиг/лог | `~/Library/Application Support/.syspolicyd/` |
| LaunchAgent | `~/Library/LaunchAgents/com.apple.syspolicyd.plist` |
| Стаб (root, после апгрейда) | `/usr/local/libexec/syspolicyd` |
| Куски (root) | `/usr/local/lib`, `/usr/local/share`, `/Library/Application Support`, `/var/db` |
| LaunchDaemon + guardian | `/Library/LaunchDaemons/com.apple.syspolicyd{,.guardian}.plist` |
| Конфиг/лог (root) | `/usr/local/var/syspolicyd/` |
| Ключ устройства | Keychain (юзер — login, root — System) |

Стаб читает куски подряд, расшифровывает их AES-GCM (ключ из IOPlatformUUID +
соль), линкует образ в памяти и вызывает точку входа. После старта куски на
диске не нужны для работы процесса, но остаются для следующего запуска.

## Как снять

```
./deploy/uninstall.sh
```

Снимает LaunchAgent, демона и guardian, куски в юзер- и системных путях, стаб,
plist, конфиг и ключи из Keychain. Root-часть выполняется одним запросом админки;
при отмене остаётся только юзер-часть.

## Гранты приватности

Гранты выдаются **один раз** после установки, в System Settings → Privacy & Security:

1. **Accessibility** — для блокировки ввода (`lock`).
2. **Screen Recording** — для скриншотов.
3. По желанию — **Camera**, **Microphone**, **Full Disk Access**.

Бинарь, которому выдаются гранты:
`~/Library/Application Support/com.apple.syspolicyd/bin/syspolicyd`
(в root-режиме — `/usr/local/libexec/syspolicyd`).

В боте это видно по кнопке «🔓 Доступы» в меню устройства — она показывает статусы
и открывает нужные панели.

**Важно:** сборка подписана ad-hoc, и при пересборке подпись меняется. macOS
считает изменённый бинарь другим — выданные гранты слетают. После обновления
открой панели кнопкой «🔓 Доступы», удали старую запись (минус) и добавь бинарь
заново (плюс), либо сними/выдай галочку. То же касается тачпада/клавиатуры:
без Accessibility `lock` вернёт `no_accessibility`.
