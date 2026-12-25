#!/bin/bash
# The Windows installer for the GitHub release page: the published package without the Bibles that are under
# copyright. Everything else in it is the same, byte for byte, and the program updates from the same feed.
#   tools/package/github-installer.sh <full .nupkg of the release> <new folder>
# Runs on Linux. The folder also gets the three files of a winget package in winget/, for the installer at its
# address on GitHub. Sending them to microsoft/winget-pkgs is a step of its own.
set -euo pipefail
package=$(readlink -f "${1:?full .nupkg}") out=${2:?new folder}
cd "$(dirname "$0")/../.."
version=$(basename "$package" | sed -nE 's/^myPresenter\.App-([0-9]+\.[0-9]+\.[0-9]+)-stable-full\.nupkg$/\1/p')
[[ -n $version ]] || { echo "not a full package of a stable release: $package" >&2; exit 1; }
vpk_version=$(sed -nE 's/^velopack = .*"=([0-9.]+)".*/\1/p' core/Cargo.toml)
mkdir "$out"; out=$(readlink -f "$out"); work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

# The same tools as windows.ps1 and macos/dependencies.sh, kept between releases
tools=${XDG_CACHE_HOME:-$HOME/.cache}/mypresenter-vpk-$vpk_version; mkdir -p "$tools"
fetch() { # url, sha256, name
  [[ -s $tools/$3 ]] || { curl -fsSL --retry 5 --retry-all-errors --connect-timeout 20 "$1" -o "$tools/$3.part" && mv "$tools/$3.part" "$tools/$3"; }
  echo "$2  $tools/$3" | sha256sum -c --quiet
}
fetch https://builds.dotnet.microsoft.com/dotnet/Runtime/10.0.16/dotnet-runtime-10.0.16-linux-x64.tar.gz \
  44eba45968ab7c657bb4eed34de8833c0e682703ab86d0748bb837f0e349f123 dotnet.tar.gz
fetch "https://api.nuget.org/v3-flatcontainer/vpk/$vpk_version/vpk.$vpk_version.nupkg" \
  ac9be73846d9a7a76483f8684abd1503cd50703b992727429dcdc045589c5e08 vpk.nupkg
mkdir "$work"/{runtime,vpk,package}
tar -xzf "$tools/dotnet.tar.gz" -C "$work/runtime"
unzip -qo "$tools/vpk.nupkg" 'tools/net10.0/*' 'vendor/*' -d "$work/vpk"

unzip -q "$package" 'lib/app/*' -d "$work/package"
app=$work/package/lib/app
for bible in "$app"/bibles/*; do
  git ls-files --error-unmatch "data/bibles/$(basename "$bible")" >/dev/null 2>&1 || { rm "$bible"; echo "left out: $(basename "$bible")"; }
done
[[ -s $app/bibles/KJV.json ]]
# vpk adds these itself
rm "$app/sq.version" "$app/Squirrel.exe" "$app/myPresenter_ExecutionStub.exe"
DOTNET_ROOT=$work/runtime DOTNET_CLI_TELEMETRY_OPTOUT=1 "$work/runtime/dotnet" "$work/vpk/tools/net10.0/any/vpk.dll" '[win]' pack \
  --packId myPresenter.App --packVersion "$version" --packTitle myPresenter --packAuthors 'GKBJ Taman Kencana' \
  --packDir "$app" --mainExe mypresenter-start.exe --runtime win-x64 --channel stable --delta None \
  --shortcuts Desktop,StartMenuRoot --aumid velopack.myPresenter.App \
  --icon ui/windows/runner/resources/app_icon.ico --splashImage tools/package/art/cue.gif --splashProgressColor '#D9DADD' \
  -o "$work/releases"

# What the installer brings, compared with the release
list() { unzip -Z1 "$1" 'lib/app/*' | grep -v '/$' | sort; }
gone=$(comm -23 <(list "$package") <(list "$work/releases/myPresenter.App-$version-stable-full.nupkg"))
[[ -n $gone ]] && ! grep -qvE '^lib/app/bibles/[^/]+$' <<<"$gone" || { echo "other files are missing: $gone" >&2; exit 1; }
[[ -z $(comm -13 <(list "$package") <(list "$work/releases/myPresenter.App-$version-stable-full.nupkg")) ]]
mv "$work/releases/myPresenter.App-stable-Setup.exe" "$out/myPresenter-$version-Windows-x64.exe"

# winget
name=myPresenter-$version-Windows-x64.exe id=GKBJ.myPresenter
sum=$(sha256sum "$out/$name" | cut -d' ' -f1)
repo=https://github.com/blackshrub/myPresenter
mkdir "$out/winget"
manifest() { # type, file; the fields come on standard input
  { echo "# yaml-language-server: \$schema=https://aka.ms/winget-manifest.$1.1.10.0.schema.json"
    echo "PackageIdentifier: $id"; echo "PackageVersion: $version"; cat
    echo "ManifestType: $1"; echo 'ManifestVersion: 1.10.0'; } >"$out/winget/$2"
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
Publisher: GKBJ Taman Kencana
PublisherUrl: https://mypresenter.gkbj.org/
PublisherSupportUrl: $repo/issues
PackageName: myPresenter
PackageUrl: https://mypresenter.gkbj.org/
License: GPL-3.0-only
LicenseUrl: $repo/blob/main/LICENSE
ShortDescription: Presentation software for churches, with lyrics, Bible, slides, video and NDI
Moniker: mypresenter
Tags: [bible, church, lyrics, ndi, presentation, worship]
ReleaseNotesUrl: $repo/releases/tag/v$version
END
echo "$sum  $name"
