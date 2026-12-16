#!/usr/bin/env bash
# Gera a extensão do host e os binários de distribuição solicitados.
set -euo pipefail
cd "$(dirname "$0")/.."
PROJECT_DIR="$PWD"
export CARGO_TARGET_DIR="$PWD/rust/target"
out="$PWD/casino_native"
mkdir -p "$out"
cd rust
cargo build --locked
case "$(uname -s)" in
  Darwin) file=libplaytable_casino.dylib ;;
  Linux) file=libplaytable_casino.so ;;
  MINGW*|MSYS*) file=playtable_casino.dll ;;
  *) echo "Plataforma não suportada" >&2; exit 1 ;;
esac
# Troca atômica mesmo que uma outra sessão esteja usando a versão anterior.
install -m 755 "target/debug/$file" "$out/$file.$$"
mv "$out/$file.$$" "$out/$file"
install -m 644 casino.gdextension.in "$out/casino.gdextension"
for mobile in "$@"; do
  case "$mobile" in
    android)
      cargo ndk -t arm64-v8a -t armeabi-v7a -o "$out" build --locked --release
      ;;
    ios)
      min_ios="$(sed -n 's|^application/min_ios_version="\(.*\)"$|\1|p' "$PROJECT_DIR/export_presets.cfg")"
      [[ "$min_ios" =~ ^[0-9]+\.[0-9]+$ ]] || exit 1
      IPHONEOS_DEPLOYMENT_TARGET="$min_ios" cargo rustc --target aarch64-apple-ios --locked --release --lib -- -C metadata="ios_$min_ios"
      fw="$out/PlayTableCasino.framework"
      mkdir -p "$fw"
      install -m 755 target/aarch64-apple-ios/release/libplaytable_casino.dylib "$fw/PlayTableCasino"
      install_name_tool -id @rpath/PlayTableCasino.framework/PlayTableCasino "$fw/PlayTableCasino"
      cat > "$fw/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.playtable.casino</string>
<key>CFBundleExecutable</key><string>PlayTableCasino</string>
<key>CFBundleName</key><string>PlayTableCasino</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
</dict></plist>
PLIST
      plutil -insert MinimumOSVersion -string "$min_ios" "$fw/Info.plist"
      xcrun vtool -show-build "$fw/PlayTableCasino" | awk -v target="$min_ios" '
        $1 == "minos" && $2 == target { found=1 }
        END { exit !found }'
      ;;
    *) echo "Uso: scripts/build_casino.sh [android] [ios]" >&2; exit 2 ;;
  esac
done

# Register generated native libraries with Godot before export. Otherwise the
# descriptor can enter the PCK while freshly built Android .so files are left out.
godot_bin="$("$PROJECT_DIR/scripts/godot_bin.sh")"
"$godot_bin" --headless --path "$PROJECT_DIR" --editor --import
