#!/bin/bash
# Build a per-user installer with Apple's UI. No root scripts, paths in
# /Library or requests to replace the app by hand on the next release.
set -euo pipefail
cd "$(dirname "$0")/../../.."
staging=${1:?}
pkg=${2:?}
resources="$staging/resources"
mkdir -p "$resources/"{en,id}.lproj
cp tools/package/art/cue.png "$resources/"

page() {
  local lang=$1 name=$2 title=$3 text=$4 tip=$5
  cat > "$resources/$lang.lproj/$name.html" <<HTML
<!doctype html><html lang="$lang"><head><meta charset="utf-8">
<style>
body{font:13px -apple-system,sans-serif;line-height:1.48;margin:16px 12px}
p{margin:10px 0}h1{font-size:22px;letter-spacing:-.55px;line-height:1.14;margin:9px 0 18px}
small{font-size:11px;font-weight:600;letter-spacing:.4px}
</style></head><body>
<small>myPresenter &nbsp;·&nbsp; $VERSION &nbsp;·&nbsp; Universal</small>
<h1>$title</h1><p>$text</p><p>$tip</p>
</body></html>
HTML
}
page en welcome "Welcome to myPresenter" \
  "Install myPresenter for your Mac account. Your library and settings stay in your home folder." \
  "myPresenter downloads updates automatically. Choose <b>Restart to update</b> after the service."
page id welcome "Selamat datang di myPresenter" \
  "Pasang myPresenter untuk akun Mac Anda. Pustaka dan pengaturan tetap tersimpan di folder pengguna." \
  "myPresenter mengunduh pembaruan secara otomatis. Pilih <b>Mulai ulang untuk memperbarui</b> setelah ibadah."
page en complete "Ready for your first service" \
  "Open <b>myPresenter</b> from Applications in your home folder. Choose your language. Start with an empty library or restore a backup." \
  "myPresenter Sync can run after you quit. Manage background access in <b>System Settings → General → Login Items</b>."
page id complete "Siap menyiapkan ibadah" \
  "Buka <b>myPresenter</b> dari Aplikasi di folder pengguna. Pilih bahasa. Mulai dengan pustaka kosong atau pulihkan cadangan." \
  "myPresenter Sync dapat terus berjalan setelah aplikasi ditutup. Atur akses latar di <b>Pengaturan Sistem → Umum → Item Masuk</b>."

pkgbuild --analyze --root "$staging/payload" "$staging/components.plist"
plutil -replace 0.BundleIsRelocatable -bool false "$staging/components.plist"
pkgbuild --root "$staging/payload" --component-plist "$staging/components.plist" \
  --identifier org.gkbj.mypresenter --version "$VERSION" --install-location /Applications "$staging/app.pkg"
set -- productbuild --distribution tools/package/macos/Distribution.xml \
  --resources "$resources" --package-path "$staging"
if [[ ${MAC_DISTRIBUTION:-0} != 0 ]]; then
  set -- "$@" --sign "$MAC_INSTALL_IDENTITY" --timestamp
fi
"$@" "$pkg"
if [[ ${MAC_DISTRIBUTION:-0} != 0 ]]; then
  pkgutil --check-signature "$pkg" | grep -F "$MAC_INSTALL_IDENTITY" >/dev/null
  xcrun notarytool submit "$pkg" --keychain-profile "$MAC_NOTARY_PROFILE" --wait
  xcrun stapler staple "$pkg"
  xcrun stapler validate "$pkg"
  spctl --assess --type install "$pkg"
fi
