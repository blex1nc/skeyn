#!/bin/bash
# Installs or updates Skeyn on macOS:
#   curl -fsSL https://raw.githubusercontent.com/blex1nc/skeyn/main/install.sh | bash
# Replaces /Applications/Skeyn.app with the latest release. Models, chats and
# settings live in ~/Library/Application Support/ai.skeyn.desktop and are kept.
# Files fetched with curl carry no quarantine flag, so Gatekeeper doesn't block
# the (not yet Apple-notarized) app.
set -euo pipefail

# Releases are signed with this key's private half, which only the release
# build holds; the .dmg is checked against it before anything is opened.
PUBLIC_KEY='-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAExOKVTfYP/OPI5yZMOEJLOG6t2KbR
O9Gme5hHiGetlXv+23IgiIRVwjaxEr0fB6ipuatWpjfoh6RrfBVsO97z4Q==
-----END PUBLIC KEY-----'

# Everything runs from main, which is only called on the last line: a
# download cut short by the network never runs half a script.
main() {
  repo="https://github.com/blex1nc/skeyn/releases/latest/download"
  app="/Applications/Skeyn.app"

  [ "$(uname -s)" = Darwin ] || { echo "Bu betik yalnızca macOS içindir."; exit 1; }

  version=$(curl --proto '=https' --tlsv1.2 -fsSL "$repo/latest.json" | grep -m1 -o '"version": *"[^"]*"' | sed 's/.*"\([^"]*\)"$/\1/')
  # Goes into a URL and a file name: only a plain version number.
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Son sürüm bulunamadı."; exit 1; }
  echo "Skeyn $version indiriliyor…"

  tmp=$(mktemp -d)
  mnt="$tmp/mnt"
  cleanup() {
    hdiutil detach -quiet "$mnt" 2>/dev/null || true
    rm -rf "$tmp"
  }
  trap cleanup EXIT

  curl --proto '=https' --tlsv1.2 -fL --progress-bar -o "$tmp/Skeyn.dmg" "$repo/Skeyn_${version}_universal.dmg"
  curl --proto '=https' --tlsv1.2 -fsSL -o "$tmp/Skeyn.dmg.sig" "$repo/Skeyn_${version}_universal.dmg.sig"
  printf '%s\n' "$PUBLIC_KEY" > "$tmp/key.pem"
  if ! /usr/bin/openssl dgst -sha256 -verify "$tmp/key.pem" -signature "$tmp/Skeyn.dmg.sig" "$tmp/Skeyn.dmg" >/dev/null 2>&1; then
    echo "İndirilen dosyanın imzası doğrulanamadı; kurulum yapılmadı."
    exit 1
  fi
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$tmp/Skeyn.dmg"

  # Close the running app (and the model it serves) before replacing it: only
  # processes started from its own executables, not ones that merely mention it.
  running='^/Applications/Skeyn\.app/Contents/MacOS/(skeyn|llama-server|rpc-server)( |$)'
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
}

main "$@"
