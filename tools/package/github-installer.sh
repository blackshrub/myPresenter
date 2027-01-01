#!/bin/bash
# The files of the GitHub release page: the Windows installer of the site, and a winget package for it.
#   tools/package/github-installer.sh <myPresenter-<version>-Windows-x64.exe from site/public/download> <new folder>
# The folder gets the installer and, in winget/, the three files for its address on GitHub. winget.py sends those to
# microsoft/winget-pkgs after the release page is public.
set -euo pipefail
installer=$(readlink -f "${1:?installer}") out=${2:?new folder}
version=$(basename "$installer" | sed -nE 's/^myPresenter-([0-9]+\.[0-9]+\.[0-9]+)-Windows-x64\.exe$/\1/p')
[[ -n $version ]] || { echo "not the installer of a stable release: $installer" >&2; exit 1; }
# Never a Bible under copyright: the package that the installer brings lies beside it
bibles=$(unzip -Z1 "$(dirname "$installer")/myPresenter.App-$version-stable-full.nupkg" 'lib/app/bibles/*.json' | sort | xargs)
[[ $bibles == 'lib/app/bibles/CUVS.json lib/app/bibles/CUVT.json lib/app/bibles/KJV.json' ]] || { echo "other Bibles in the package: $bibles" >&2; exit 1; }
mkdir "$out"; out=$(readlink -f "$out"); cp "$installer" "$out/"

# winget
name=myPresenter-$version-Windows-x64.exe id=myPresenter.myPresenter
sum=$(sha256sum "$out/$name" | cut -d' ' -f1)
repo=https://github.com/blackshrub/myPresenter
mkdir "$out/winget"
manifest() { # type, file; the fields come on standard input
  { echo "# yaml-language-server: \$schema=https://aka.ms/winget-manifest.$1.1.28.0.schema.json"
    echo "PackageIdentifier: $id"; echo "PackageVersion: $version"; cat
    echo "ManifestType: $1"; echo 'ManifestVersion: 1.28.0'; } >"$out/winget/$2"
}
manifest version "$id.yaml" <<<'DefaultLocale: en-US'
manifest installer "$id.installer.yaml" <<END
Platform: [Windows.Desktop]
MinimumOSVersion: 10.0.17763.0
InstallerType: exe
Scope: user
InstallModes: [interactive, silent]
InstallerSwitches:
  Silent: --silent
  SilentWithProgress: --silent
UpgradeBehavior: install
ProductCode: myPresenter.App
ReleaseDate: $(date -u +%F)
Installers:
- Architecture: x64
  InstallerUrl: $repo/releases/download/v$version/$name
  InstallerSha256: ${sum^^}
END
manifest defaultLocale "$id.locale.en-US.yaml" <<END
PackageLocale: en-US
Publisher: myPresenter
PublisherUrl: https://mypresenter.app/
PublisherSupportUrl: $repo/issues
PrivacyUrl: https://mypresenter.app/privacy/
PackageName: myPresenter
PackageUrl: https://mypresenter.app/
License: GPL-3.0-only
LicenseUrl: $repo/blob/main/LICENSE
ShortDescription: Presentation software for churches, with lyrics, Bible, slides, video and NDI
Moniker: mypresenter
Tags: [bible, church, lyrics, ndi, presentation, worship]
ReleaseNotesUrl: $repo/releases/tag/v$version
END
echo "$sum  $name"
