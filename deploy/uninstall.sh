#!/bin/bash
# Снимает visor полностью: юзер-часть, потом один root-запрос на демона и куски.
set -u

UID_="$(id -u)"
HOME_="$HOME"
SUPPORT="$HOME_/Library/Apple/System/Library/trustd-helper"
LA="$HOME_/Library/LaunchAgents/com.apple.security.trustd.helper.plist"
BIN="$SUPPORT/bin/trustd-helper"

launchctl bootout "gui/$UID_/com.apple.security.trustd.helper" 2>/dev/null || true
rm -f "$LA"
rm -rf "$SUPPORT"
rm -rf "$HOME_/Library/Logs/com.apple.security.trustd.helper" "$HOME_/Library/Caches/com.apple.security.trustd.helper"

# root-часть: демон, guardian, системные куски, системный конфиг, ключи.
ROOT_CMD="launchctl bootout system/com.apple.security.trustd.helper.guardian 2>/dev/null; launchctl bootout system/com.apple.security.trustd.helper 2>/dev/null; rm -f /Library/LaunchDaemons/com.apple.security.trustd.helper.plist /Library/LaunchDaemons/com.apple.security.trustd.helper.guardian.plist /Library/LaunchAgents/com.apple.security.trustd.helper.agent.plist; rm -f /usr/local/lib/com.apple.metadata.* /usr/local/share/com.apple.metadata.* '/Library/Application Support'/com.apple.metadata.* /var/db/com.apple.metadata.*; rm -f /usr/local/libexec/trustd-helper; rm -rf /usr/local/var/trustd-helper"
osascript -e "do shell script \"$ROOT_CMD\" with administrator privileges" >/dev/null 2>&1 || true

security delete-generic-password -s com.apple.security.trustd.helper -a device.ed25519 >/dev/null 2>&1 || true
security delete-generic-password -s com.apple.security.trustd.helper -a device.ed25519 "/Library/Keychains/System.keychain" >/dev/null 2>&1 || true

echo "uninstalled"
