"""Complete a stable build of the Windows VM (vm-build.sh --stage) on the host with the Ed25519 keys.

The Mac and the Windows VM never receive the private seeds. Publication still uses
the shared stable verifier and requires the original stage run on main, the notarized
Mac verification, and a successful installer run on the VM for exactly these bytes.
The VM runs' logs and results in /var/lib/mypresenter-build/runs are the evidence.
"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import zipfile
import zlib

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

sys.path.insert(0, str(Path(__file__).resolve().parent))
import publish_stable as release
from publish_stable import read, require, sha, web_hashes

REPO = Path(__file__).resolve().parents[2]
KEYS = Path('/srv/gkbj-group/mypresenter-signing')
# vm-build.sh keeps each Windows VM run here, root only: result.json, log and a stage's windows.tar.
RUNS = Path('/var/lib/mypresenter-build/runs')
CONTRACT = 'api/proto/mypresenter/api/v1/api.proto'
PUBLIC_URL = b'https://mypresenter.gkbj.org/download/'


def check_run(run, commit, mode):
    """A successful vm-build.sh run of this commit in this mode; returns its result.json."""
    require(re.fullmatch(r'[1-9]\d*', run), 'Expected a Windows VM run number')
    info = read(RUNS / run / 'result.json')
    require(info['status'] == 'success' and info['commit'] == commit and info['mode'] == mode,
            f'Expected a successful {mode} run of this commit on the Windows VM')
    return info


def log_line(run, pattern):
    log = (RUNS / run / 'log').read_text(errors='replace').replace('\r', '')
    matches = re.findall(r'^' + pattern + r'\s*$', log, re.M)
    require(len(matches) == 1, 'Missing or ambiguous Windows VM run evidence')
    return matches[0]


def fetch(folder, run, commit):
    info = check_run(run, commit, 'stage')
    stage = info['stage']
    require(stage == f'{run}-1', 'Unexpected stage name')
    digest = log_line(run, r'Windows archive SHA256 ([A-Fa-f0-9]{64})').lower()
    require(digest == info['archive_sha256'], 'Different archive evidence')
    archive = folder / 'windows.tar'
    if not archive.exists() or sha(archive) != digest:
        shutil.copyfile(RUNS / run / 'windows.tar', archive)
    require(sha(archive) == digest, 'Bad archive checksum')
    with tarfile.open(archive, mode='r:') as package:
        for file in package:
            if file.isdir():
                continue
            require(file.isfile() and re.fullmatch(r'windows/[A-Za-z0-9][A-Za-z0-9._-]*|bootstrap\.sha256|web\.zip',
                                                   file.name), 'Unexpected archive member')
            target = folder / file.name
            target.parent.mkdir(exist_ok=True)
            with package.extractfile(file) as source, target.open('xb') as output:
                shutil.copyfileobj(source, output)
    cut_update(folder / 'windows')
    with zipfile.ZipFile(folder / 'web.zip') as web:
        for member in web.infolist():
            if member.is_dir():
                continue
            name = member.filename.removeprefix('./')
            require(not name.startswith('/') and '\\' not in name and '..' not in name.split('/'), 'Invalid Web path')
            target = folder / 'web' / name
            target.parent.mkdir(parents=True, exist_ok=True)
            with web.open(member) as source, target.open('xb') as output:
                shutil.copyfileobj(source, output)
    return stage


def cut_update(windows):
    """The archive leaves out the update package when Setup ends with it. check_windows
    then compares the restored package with the hash the build recorded."""
    version = read(windows / 'release-check.json')['version']
    release.stable_version(version)
    package = windows / f'myPresenter.App-{version}-stable-full.nupkg'
    if package.exists():
        return
    size, = [a['Size'] for a in read(windows / 'releases.stable.json')['Assets'] if a['FileName'] == package.name]
    with (windows / 'myPresenter_app.exe').open('rb') as setup, package.open('xb') as output:
        setup.seek(-size, 2)
        shutil.copyfileobj(setup, output)


def check_windows(folder, commit):
    windows = folder / 'windows'
    proof = read(windows / 'release-check.json')
    version = proof['version']
    release.stable_version(version)
    require(proof['commit'] == commit and proof['distributable'] is False and
            proof['channel'] == 'stable' and proof['pending_signatures'] is True and
            proof['targets'] == ['windows', 'web'] and isinstance(proof['windows_authenticode'], bool),
            'Expected an incomplete stable Windows and Web build')
    name = f'myPresenter.App-{version}-stable-full.nupkg'
    files = web_hashes(windows)
    del files['release-check.json']
    require(set(files) == {name, 'myPresenter_app.exe', 'RELEASES-stable', 'releases.stable.json'} and
            files == proof['sha256'], 'Windows content changed')
    if not proof['windows_authenticode']:
        # The unsigned Setup stub ends with the full update, byte for byte.
        with (windows / 'myPresenter_app.exe').open('rb') as setup:
            setup.seek(-(windows / name).stat().st_size, 2)
            require(hashlib.file_digest(setup, 'sha256').hexdigest() == files[name], 'Wrong Windows installer')
    web = folder / 'web'
    info = read(web / 'build-info.json')
    require(proof['contract_sha256'] == sha(REPO / CONTRACT) and
            all(info[key] == proof[key] for key in ('version', 'commit', 'protocol', 'contract_sha256')) and
            web_hashes(web) == proof['web_sha256'], 'Different Web build')
    return proof


def check_mac(mac, proof):
    version = proof['version']
    name = f'org.gkbj.mypresenter-{version}-osx-universal-stable-full.nupkg'
    protocol = [line for line in (REPO / 'api/src/lib.rs').read_text().splitlines()
                if line.startswith('pub const PROTOCOL_')]
    expected = [f"commit {proof['commit']}", f'version {version}', 'channel osx-universal-stable',
                'distribution 1', 'architectures arm64 x86_64', *protocol, f"{proof['contract_sha256']}  {CONTRACT}"]
    files = ['myPresenter.pkg', name, 'releases.osx-universal-stable.json']
    expected += [f'{sha(mac / file)}  ./{file}' for file in files]
    require((mac / 'pending.txt').read_text().splitlines() == expected, 'Mac version, protocol or content changed')
    return expected, files


def check_update(artifact, version, os_name, pins):
    mac = os_name == 'macos'
    channel = 'osx-universal-stable' if mac else 'stable'
    app = 'org.gkbj.mypresenter' if mac else 'myPresenter.App'
    file = f'{app}-{version}-{channel}-full.nupkg'
    path = artifact / file
    assets = read(artifact / f'releases.{channel}.json')['Assets']
    require(len(assets) == 1, 'Staged index must contain one build')
    asset = assets[0]
    require(asset['PackageId'] == app and asset['FileName'] == file and asset['Version'] == version and
            asset['Type'] == 'Full' and asset['SHA256'].lower() == sha(path) and asset['Size'] == path.stat().st_size,
            'Staged update index mismatch')
    key = base64.b64decode(pins['public'][os_name], validate=True)
    require(hashlib.sha256(key).hexdigest() == pins[os_name], 'Unrecognized public key')
    with zipfile.ZipFile(path) as archive:
        require(len(archive.namelist()) == len(set(archive.namelist())) and
                archive.testzip() is None, 'Invalid update archive')
        if mac:
            require(archive.read('lib/app/Contents/Resources/update.pub') == key, 'Wrong Mac public key')
            core = archive.read('lib/app/Contents/Helpers/mypresenter-core')
        else:
            core = archive.read('lib/app/mypresenter.exe')
            require(base64.b64encode(key) in core, 'Wrong Windows public key')
        require(PUBLIC_URL in core, 'No public update feed')
        folder = 'lib/app/Contents/Resources/data/backgrounds/' if mac else 'lib/app/backgrounds/'
        packed = {name.removeprefix(folder): zlib.crc32(archive.read(name))
                  for name in archive.namelist() if name.startswith(folder) and not name.endswith('/')}
        require(packed == {p.name: zlib.crc32(p.read_bytes()) for p in (REPO / 'assets/backgrounds/objects').iterdir()}, 'Lyric backgrounds are missing or different')
    return path


def seal(folder, mac, signer, run, commit):
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    stage = fetch(folder, run, commit)
    proof = check_windows(folder, commit)
    manifest, files = check_mac(mac, proof)
    bootstrap = (folder / 'bootstrap.sha256').read_text().strip()
    require(re.fullmatch(r'[0-9a-f]{64}', bootstrap), 'Invalid bootstrap hash')
    pins = read(REPO / 'tools/package/update-key-fingerprints.json')
    require(proof['windows_update_public_key'] == pins['public']['windows'], 'Different Windows key')
    artifact = folder / 'artifact'
    artifact.mkdir()
    for source, paths in ((folder / 'windows', proof['sha256']), (mac, files)):
        for name in paths:
            shutil.copyfile(source / name, artifact / name)
    packages = {os_name: check_update(artifact, proof['version'], os_name, pins) for os_name in ['windows', 'macos']}
    for os_name in packages:
        key = KEYS / f'{os_name}.key'
        output = subprocess.check_output([signer, 'public', key], text=True).strip()
        require(output == pins['public'][os_name], 'Wrong update seed on signing host')
    for os_name, path in packages.items():
        subprocess.run([signer, 'sign', KEYS / f'{os_name}.key', path], check=True)

    # Return only the signature and complete manifest to the Mac for the
    # installed-payload checks. No application binary changes after signing.
    receipt = folder / 'macos'
    receipt.mkdir()
    sig = packages['macos'].name + '.sig'
    shutil.copyfile(artifact / sig, receipt / sig)
    manifest.insert(-1, f'{sha(receipt / sig)}  ./{sig}')
    (receipt / 'manifest.txt').write_text('\n'.join(manifest) + '\n')
    proof.update(stage=stage, targets=['windows', 'web', 'macos'], pending_signatures=False,
                 sha256=web_hashes(artifact), mac_manifest=sha(receipt / 'manifest.txt'),
                 bootstrap=bootstrap)
    (folder / 'sealed.json').write_text(json.dumps(proof, sort_keys=True) + '\n')
    print(f"Sealed {proof['version']} at {commit}. Return macos/ to the Mac and run check.sh.")


def verified(folder, commit):
    proof = read(folder / 'sealed.json')
    require(proof['commit'] == commit and proof['pending_signatures'] is False and proof['distributable'] is False,
            'Unexpected sealed release')
    require((folder / 'macos/verified.sha256').read_text() == proof['mac_manifest'] + '  manifest.txt\n',
            'No matching Mac verification')
    artifact = folder / 'artifact'
    hashes = web_hashes(artifact)
    hashes.pop('release-check.json', None)
    require(hashes == proof['sha256'] and web_hashes(folder / 'web') == proof['web_sha256'],
            'Release changed after sealing')
    require(proof['stage'] == check_run(proof['stage'].split('-')[0], commit, 'stage')['stage'],
            'Different packaging run')
    return proof


def stable_recovery(download, presenter, repo, previous, version):
    """Pin the exact release that the operator is currently running."""
    require(release.stable_version(previous) < release.stable_version(version), 'Expected a newer stable release')
    live = read(download / 'release.json')
    web = read(presenter / 'build-info.json')
    require(live['version'] == web['version'] == previous and live['commit'] == web['commit'],
            'Installed version does not match the public release')
    public = base64.b64decode(live['keys']['windows'], validate=True)
    pins = read(repo / 'tools/package/update-key-fingerprints.json')
    require(hashlib.sha256(public).hexdigest() == pins['windows'], 'Unrecognized recovery key')
    name = f'myPresenter.App-{previous}-stable-full.nupkg'
    digest = sha(download / name)
    Ed25519PublicKey.from_public_bytes(public).verify(
        (download / (name + '.sig')).read_bytes(), (name + '\n' + digest).encode())
    setup = sha(download / f'myPresenter-{previous}-Windows-x64.exe')
    require(setup == live['windows']['sha256'], 'Recovery installer changed')
    api = web['protocol']
    return dict(version=previous, package=digest, installer=setup, api=f"{api['major']}.{api['minor']}")


def install(folder, commit, upgrade):
    proof = verified(folder, commit)
    version = proof['version']
    name = f'myPresenter.App-{version}-stable-full.nupkg'
    hashes = proof['sha256']
    ticket = dict(commit=commit, version=version, release=sha(folder / 'sealed.json'), stage=proof['stage'],
                  bootstrap=proof['bootstrap'], installer=hashes['myPresenter_app.exe'], package=hashes[name],
                  index=hashes['releases.stable.json'], manifest=sha(folder / 'windows/release-check.json'),
                  signature=base64.b64encode((folder / 'artifact' / (name + '.sig')).read_bytes()).decode())
    ticket['previous'] = stable_recovery(Path('/srv/gkbj-group/mypresenter/site/public/download'),
        Path('/srv/gkbj-group/mypresenter-web/current/presenter'), REPO, upgrade, version)
    # The installer test on the Windows VM: install the public version, update it to this one, remove it.
    subprocess.run([REPO / 'tools/package/vm-build.sh', '--install', proof['stage'], upgrade],
                   input=json.dumps(ticket) + '\n', text=True, check=True)


def complete(folder, run, commit):
    proof = verified(folder, commit)
    info = check_run(run, commit, 'install')
    require(info['stage'] == proof['stage'] and info['release'] == sha(folder / 'sealed.json'), 'Different installer run')
    expected = f"Verified stable stage {proof['stage']} release {sha(folder / 'sealed.json')} at {commit}"
    log_line(run, re.escape(expected))
    proof.update(distributable=True, installation_run=run)
    artifact = folder / 'artifact'
    (artifact / 'release-check.json').write_text(json.dumps(proof, indent=2) + '\n')
    return artifact, folder / 'web'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest='command', required=True)
    stage = subs.add_parser('seal')
    stage.add_argument('run')
    stage.add_argument('mac', type=Path)
    stage.add_argument('signer', type=Path)
    stage.add_argument('folder', type=Path)
    verify = subs.add_parser('install')
    verify.add_argument('folder', type=Path)
    verify.add_argument('--upgrade-stable', required=True, help='the public stable version the test updates from')
    publish = subs.add_parser('publish')
    publish.add_argument('folder', type=Path)
    publish.add_argument('run')
    args = parser.parse_args()
    def git(*argv):
        return subprocess.check_output(['git', '-C', REPO, *argv], text=True).strip()
    commit = git('rev-parse', 'HEAD')
    main = git('ls-remote', 'origin', 'refs/heads/main').split()[0]
    require(commit == git('rev-parse', 'refs/heads/main') == main and
            not git('status', '--porcelain', '--untracked-files=no'), 'Use the clean, current main commit')
    if args.command == 'seal':
        seal(args.folder, args.mac, args.signer, args.run, commit)
    elif args.command == 'install':
        install(args.folder, commit, args.upgrade_stable)
    else:
        release.publish(*complete(args.folder, args.run, commit))


if __name__ == '__main__':
    main()
