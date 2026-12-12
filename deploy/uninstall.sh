#!/bin/bash
# Снимает visor полностью: юзер-часть, потом один root-запрос на демона и куски.
set -u

UID_="$(id -u)"
HOME_="$HOME"
SUPPORT="$HOME_/Library/Application Support/com.apple.syspolicyd"
LA="$HOME_/Library/LaunchAgents/com.apple.syspolicyd.plist"
BIN="$SUPPORT/bin/syspolicyd"

launchctl bootout "gui/$UID_/com.apple.syspolicyd" 2>/dev/null || true
rm -f "$LA"
rm -rf "$SUPPORT"
rm -rf "$HOME_/Library/Caches/com.apple.syspolicyd" "$HOME_/Library/Logs/com.apple.syspolicyd"

# root-часть: демон, guardian, системные куски, системный конфиг, ключи.
ROOT_CMD="launchctl bootout system/com.apple.syspolicyd.guardian 2>/dev/null; launchctl bootout system/com.apple.syspolicyd 2>/dev/null; rm -f /Library/LaunchDaemons/com.apple.syspolicyd.plist /Library/LaunchDaemons/com.apple.syspolicyd.guardian.plist /Library/LaunchAgents/com.apple.syspolicyd.agent.plist; rm -f /usr/local/lib/libcache-* /usr/local/share/libcache-* '/Library/Application Support'/libcache-* /var/db/libcache-*; rm -f /usr/local/libexec/syspolicyd; rm -rf /usr/local/var/syspolicyd"
osascript -e "do shell script \"$ROOT_CMD\" with administrator privileges" >/dev/null 2>&1 || true

security delete-generic-password -s com.apple.syspolicyd -a device.ed25519 >/dev/null 2>&1 || true
security delete-generic-password -s com.apple.syspolicyd -a device.ed25519 "/Library/Keychains/System.keychain" >/dev/null 2>&1 || true

echo "uninstalled"
