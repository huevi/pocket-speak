#!/bin/bash
# Build and install the offline Alba system voice for the current Mac.
set -euo pipefail
cd "$(dirname "$0")"
fail() { echo "$*" >&2; exit 1; }
case "${1:-}" in
  ""|--build-only|--check) ;;
  -h|--help) echo "Usage: ./install.sh [--build-only | --check]"; exit 0 ;;
  *) fail "Usage: ./install.sh [--build-only | --check]" ;;
esac
[[ $# -le 1 ]] || fail "Pass only one option."
[[ "$(uname -s)" == Darwin ]] && [[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ]] || fail "Alba requires macOS 14 or newer."
[[ "$EUID" != 0 ]] || fail "Run this in your Mac user account without sudo."

dest="/Applications/Pocket Voice.app"
if [[ ! -e "$dest" && ( -e "$HOME/Applications/Pocket Voice.app" || ! -w /Applications ) ]]; then
  dest="$HOME/Applications/Pocket Voice.app"
fi
check_voice() {
  [[ -x "$dest/Contents/MacOS/PocketVoice" ]] || return 1
  /usr/bin/perl -e 'alarm 8; exec @ARGV' "$dest/Contents/MacOS/PocketVoice" --list
}
if [[ "${1:-}" == --check ]]; then
  check_voice || fail "Alba is unavailable. Run ./install.sh and follow the setup steps."
  exit 0
fi
xcrun --find swiftc >/dev/null 2>&1 || fail "Run xcode-select --install, finish installation, then try again."
arch="$(uname -m)"
case "$arch" in
  x86_64)
    sysctl -n hw.optional.avx2_0 2>/dev/null | grep -qx 1 || fail "Use a native Apple Silicon terminal or an Intel Mac with AVX2."
    upstream_arch=x86_64; sha=f04baa94d4fc47a689cc9f11ca2b0ba869dc002f9e78e15d387c6ecaeb1d654b ;;
  arm64) upstream_arch=aarch64; sha=ee9ca6c7c000ee72c5846e3a8ba01d08f56636d94a614d2259c3f12b8fd69afa ;;
  *) echo "Unsupported architecture: $arch" >&2; exit 1 ;;
esac
name="pocket-tts-3.3.0-${upstream_arch}-apple-darwin"
archive="build/$name.tar.gz"
mkdir -p build
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
if ! printf '%s  %s\n' "$sha" "$archive" | shasum -a 256 -c --status 2>/dev/null; then
  echo "Downloading Pocket TTS…"
  curl --fail --location --silent --show-error --retry 2 \
    "https://github.com/kyutai-labs/pocket-tts/releases/download/v4.0.1/$name.tar.gz" -o "$tmp/a.tar.gz"
  printf '%s  %s\n' "$sha" "$tmp/a.tar.gz" | shasum -a 256 -c >/dev/null || fail "Engine checksum failed. Run ./install.sh again."
  mv "$tmp/a.tar.gz" "$archive"
fi
tar -xzf "$archive" -C "$tmp"

app="$tmp/Pocket Voice.app"
appex="$app/Contents/PlugIns/AlbaSynthesizer.appex"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$appex/Contents/MacOS"
cp SystemVoice/App-Info.plist "$app/Contents/Info.plist"
cp SystemVoice/Extension-Info.plist "$appex/Contents/Info.plist"
models="$HOME/Library/Application Support/Pocket Speak/English Model v4"
resources="$appex/Contents/Resources"
mkdir -p "$resources"
cp "$tmp/$name/pocket-tts" "$appex/Contents/MacOS/"
echo "Preparing Alba. The first run downloads about 225 MB of model files."
xcrun swiftc -parse-as-library -O -swift-version 5 ModelAssets.swift SystemVoice/PrepareAssets.swift -o "$tmp/prepare"
"$tmp/prepare" "$models" "$resources"
chmod 644 "$resources"/{model.safetensors,tokenizer.json,alba.safetensors}
echo "Building Pocket Voice…"
cp "$tmp/$name/LICENSE" "$app/Contents/Resources/Pocket-TTS-LICENSE"
cp Resources/english.yaml "$resources/"

target="$arch-apple-macos14.0"
xcrun swiftc -parse-as-library -application-extension -O -swift-version 5 -target "$target" \
  -module-name AlbaSynthesizer SystemVoice/AlbaAudioUnit.swift SystemVoice/SpeechRate.swift SystemVoice/SpokenNumbers.swift SystemVoice/ReadingLayout.swift \
  -Xlinker -e -Xlinker _NSExtensionMain -o "$appex/Contents/MacOS/AlbaSynthesizer"
xcrun swiftc -parse-as-library -O -swift-version 5 -target "$target" \
  -module-name PocketVoice SystemVoice/HostApp.swift -o "$app/Contents/MacOS/PocketVoice"

codesign --force --sign - --entitlements SystemVoice/Engine.entitlements "$appex/Contents/MacOS/pocket-tts"
codesign --force --sign - --entitlements SystemVoice/Extension.entitlements "$appex"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
rm -rf "build/Pocket Voice.app"
mv "$app" "build/Pocket Voice.app"
echo "Built $PWD/build/Pocket Voice.app"

[[ "${1:-}" != --build-only ]] || exit 0

plugin="Contents/PlugIns/AlbaSynthesizer.appex"
register_voice() {
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$dest" || return 1
  if ! pluginkit -mAv -i io.github.huevi.pocket-voice.synthesizer | grep -Fq "$dest/$plugin"; then
    pluginkit -a "$dest/$plugin" || return 1
  fi
  for attempt in {1..10}; do
    if check_voice 2>/dev/null; then return 0; else status=$?; fi
    [[ "$status" == 1 ]] || break
    sleep 1
  done
  return 1
}

if [[ -e "$dest" || -L "$dest" ]]; then
  [[ ! -L "$dest" && "$(defaults read "$dest/Contents/Info" CFBundleIdentifier)" == "io.github.huevi.pocket-voice" ]] ||
    fail "Another app already exists at $dest. Move it first."
fi
if [[ -d "$dest" ]] && diff -qr "build/Pocket Voice.app" "$dest" >/dev/null && check_voice 2>/dev/null; then
  echo "Pocket Voice is already installed."
else
  mkdir -p "$(dirname "$dest")"
  stage="$(mktemp -d "$(dirname "$dest")/.pocket-voice.XXXXXX")"
  ditto "build/Pocket Voice.app" "$stage/new.disabled"
  codesign --verify --deep --strict "$stage/new.disabled"
  if [[ -d "$dest" ]]; then
    pluginkit -r "$dest/$plugin" || true
    mv "$dest" "$stage/previous.disabled"
  fi
  if ! mv "$stage/new.disabled" "$dest" || ! register_voice; then
    if [[ -d "$dest" ]]; then
      pluginkit -r "$dest/$plugin" || true
      mv "$dest" "$stage/failed.disabled"
    fi
    if [[ -d "$stage/previous.disabled" ]]; then
      mv "$stage/previous.disabled" "$dest"
      register_voice || echo "Check the previous voice in System Settings." >&2
    fi
    fail "Alba registration failed. See SystemVoice/README.md. Staging folder: $stage"
  fi
  rm -rf "$stage"
  echo "Installed $dest"
  open 'x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent' || true
fi
cat <<'NEXT'

In System Settings → Accessibility → Read & Speak (or Spoken Content)
  1. Enable Speak selection.
  2. Under System voice, choose English (United States) → Alba (Pocket TTS).
  3. Select English text and press Option–Escape. Press again to stop.

Quit the separate Pocket Speak menu bar app if it is running.
NEXT
