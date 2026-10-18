#!/bin/zsh
# Finalizes a release once Apple's notary queue has accepted the app submission for the CURRENT
# build/release app (see the async submit in the 1.4.2 release flow):
#   staple the app → rebuild the DMG from the stapled app → notarize + staple the DMG → Gatekeeper check.
# Keep the README.txt below in sync with scripts/build.sh.
#
# Usage: NOTARY_KEY=~/Downloads/AuthKey_….p8 NOTARY_KEY_ID=… NOTARY_ISSUER=… scripts/finalize-release.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="iDownload Manager"
BUILD="$ROOT/build"
APP="$BUILD/release/$APP_NAME.app"
VERSION="$(sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml | head -1)"
DMG="$BUILD/iDownload-Manager-$VERSION.dmg"

NOTARY_AUTH=(--key "${NOTARY_KEY:?NOTARY_KEY required}" --key-id "${NOTARY_KEY_ID:?NOTARY_KEY_ID required}" --issuer "${NOTARY_ISSUER:?NOTARY_ISSUER required}")

pick_identity() {
  local ids id
  ids="$(security find-identity -v -p codesigning 2>/dev/null)"
  id="$(printf '%s\n' "$ids" | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
  if [[ -n "$id" ]]; then printf '%s\n' "$id"; return; fi
  printf '%s\n' "-"
}
IDENTITY="${CODESIGN_IDENTITY:-$(pick_identity)}"
[[ "$IDENTITY" != "-" ]] || { echo "✗ Developer ID identity required"; exit 1; }
[[ -f "$APP/Contents/MacOS/$APP_NAME" ]] || { echo "✗ App not found: $APP"; exit 1; }

echo "▶ Staple — app"
if ! xcrun stapler validate "$APP" >/dev/null 2>&1; then
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
fi
spctl -a -vv "$APP" 2>&1 | sed -n '1,2p'

echo "▶ DMG (from the stapled app)"
STAGE="$BUILD/dmg-stage"
rm -rf "$STAGE" "$DMG"; mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/README.txt" <<TXT
iDownload Manager $VERSION (fork of MC Download Manager by Mesut Çevik, MIT)

1) Drag "iDownload Manager.app" to the Applications folder.
2) If macOS blocks the first launch: System Settings ▸ Privacy & Security ▸ "Open Anyway".
3) Safari: Settings ▸ Extensions ▸ enable iDownload Manager.
   Chrome: chrome://extensions ▸ Developer mode ▸ "Load unpacked" ▸ pick the folder shown in
           the app under Settings ▸ Browser ▸ "Show Folder".
   Firefox: Settings ▸ Browser Extensions ▸ "Open Setup Wizard…" ▸ "Add to Firefox".

--- Türkçe ---
1) "iDownload Manager.app" simgesini Applications klasörüne sürükleyin.
2) İlk açılışta macOS uyarı verirse: Sistem Ayarları ▸ Gizlilik ve Güvenlik ▸ "Yine de Aç".
3) Safari: Ayarlar ▸ Uzantılar ▸ iDownload Manager'ı etkinleştirin.
   Chrome: chrome://extensions ▸ Geliştirici modu ▸ "Paketlenmemiş öğe yükle" ▸
           uygulama içindeki Ayarlar ▸ Tarayıcı ▸ "Klasörü Göster" ile açılan klasörü seçin.
   Firefox: Ayarlar ▸ Tarayıcı Eklentileri ▸ "Kurulum Sihirbazını Aç…" ▸ "Firefox'a Ekle".
TXT
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
rm -rf "$STAGE"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"

echo "▶ Notarization — DMG"
xcrun notarytool submit "$DMG" "${NOTARY_AUTH[@]}" --wait
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
spctl -a -vv -t open --context context:primary-signature "$DMG" 2>&1 | sed -n '1p'
echo "✓ Ready for release: $DMG"
