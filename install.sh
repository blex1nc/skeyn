#!/bin/bash
# Installs or updates Skeyn on macOS:
#   curl -fsSL https://raw.githubusercontent.com/blex1nc/skeyn/main/install.sh | bash
# Replaces /Applications/Skeyn.app with the latest release. Models, chats and
# settings live in ~/Library/Application Support/ai.skeyn.desktop and are kept.
# Files fetched with curl carry no quarantine flag, so Gatekeeper doesn't block
# the (not yet Apple-notarized) app.
set -euo pipefail

repo="https://github.com/blex1nc/skeyn/releases/latest/download"
app="/Applications/Skeyn.app"

[ "$(uname -s)" = Darwin ] || { echo "Bu betik yalnızca macOS içindir."; exit 1; }

version=$(curl -fsSL "$repo/latest.json" | grep -m1 -o '"version": *"[^"]*"' | sed 's/.*"\([^"]*\)"$/\1/')
[ -n "$version" ] || { echo "Son sürüm bulunamadı."; exit 1; }
echo "Skeyn $version indiriliyor…"

tmp=$(mktemp -d)
mnt="$tmp/mnt"
cleanup() {
  hdiutil detach -quiet "$mnt" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

curl -fL --progress-bar -o "$tmp/Skeyn.dmg" "$repo/Skeyn_${version}_universal.dmg"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$tmp/Skeyn.dmg"

# Close the running app (and the model it serves) before replacing it.
running="$app/Contents/MacOS/"
if pgrep -qf "$running"; then
  echo "Açık olan Skeyn kapatılıyor…"
  pkill -f "$running" || true
  for _ in $(seq 20); do pgrep -qf "$running" || break; sleep 0.5; done
  pkill -9 -f "$running" 2>/dev/null || true
fi

sudo=""
[ -w /Applications ] && { [ ! -e "$app" ] || [ -w "$app" ]; } || sudo="sudo"
$sudo rm -rf "$app.new"
$sudo ditto "$mnt/Skeyn.app" "$app.new"
$sudo xattr -dr com.apple.quarantine "$app.new" 2>/dev/null || true
$sudo rm -rf "$app"
$sudo mv "$app.new" "$app"

echo "Skeyn $version kuruldu. Modellerin ve sohbetlerin yerinde."
open "$app"
