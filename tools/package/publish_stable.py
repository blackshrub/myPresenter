"""Server-side stable promotion. Invoked by publish.sh after the GitHub run checks.
With --site it publishes new pages of the marketing site around the release that is live."""
import base64
import concurrent.futures
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def web_hashes(folder):
    paths = list(folder.rglob('*'))
    require(not any(p.is_symlink() for p in paths), 'Unexpected symlink in Web output')
    return {p.relative_to(folder).as_posix(): sha(p) for p in paths if p.is_file()}


def stable_version(value):
    require(re.fullmatch(r'(?:0|[1-9]\d*)(?:\.(?:0|[1-9]\d*)){2}', value), 'Expected a stable version')
    return tuple(map(int, value.split('.')))


def compress(folder):
    """WebAssembly is most of a first visit, and the server in front compresses text only.
    The gateway sends the .br file beside the original to browsers that accept it."""
    def one(path):
        packed = path.with_name(path.name + '.br')
        subprocess.run(['brotli', '-q', '11', '-w', '24', '-o', packed, path], check=True)
        require(hashlib.sha256(subprocess.check_output(['brotli', '-dc', packed])).hexdigest() == sha(path),
                'Compressed Web file changed')
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        list(pool.map(one, folder.rglob('*.wasm')))


def prepare(artifact, web, previous, output, repo):
    proof = read(artifact / 'release-check.json')
    version = proof['version']
    number = stable_version(version)
    require(proof['channel'] == 'stable' and proof['distributable'] is True and
            proof['targets'] == ['windows', 'web', 'macos'], 'Incomplete stable release')
    require(isinstance(proof.get('windows_authenticode'), bool), 'Missing Windows publisher status')
    require(proof['contract_sha256'] == sha(repo / 'api/proto/mypresenter/api/v1/api.proto'),
            'Different protocol contract')
    info = read(web / 'build-info.json')
    require(all(info[key] == proof[key] for key in ('version', 'commit', 'protocol', 'contract_sha256')),
            'Web identity mismatch')
    require(web_hashes(web) == proof['web_sha256'], 'Web bundle changed')
    old = read(previous / 'release.json') if (previous / 'release.json').exists() else None
    if old:
        require(stable_version(old['version']) < number, 'Stable versions must increase')

    # Verify the key in each app against the trusted checkout, including the
    # first publication. Existing users must also be able to verify this update.
    pins = read(repo / 'tools/package/update-key-fingerprints.json')
    metadata = {'version': version, 'commit': proof['commit'], 'keys': {}}
    packages = []
    for os_name, app, channel, setup in [
            ('windows', 'myPresenter.App', 'stable', 'myPresenter_app.exe'),
            ('macos', 'org.gkbj.mypresenter', 'osx-universal-stable', 'myPresenter.pkg')]:
        name = f'{app}-{version}-{channel}-full.nupkg'
        package = artifact / name
        digest = proof['sha256'][name]
        index = f'releases.{channel}.json'
        entries = [a for a in read(artifact / index)['Assets'] if a['Version'] == version]
        require(len(entries) == 1, 'Ambiguous update index')
        entry = entries[0]
        require(entry['PackageId'] == app and entry['Type'] == 'Full' and entry['FileName'] == name and
                entry['SHA256'].lower() == digest == sha(package) and entry['Size'] == package.stat().st_size,
                'Wrong update package')
        with zipfile.ZipFile(package) as archive:
            if os_name == 'macos':
                key = archive.read('lib/app/Contents/Resources/update.pub')
            else:
                key = base64.b64decode(proof['windows_update_public_key'], validate=True)
                core = archive.read('lib/app/mypresenter.exe')
                require(base64.b64encode(key) in core, 'Windows signing key mismatch')
        Ed25519PublicKey.from_public_bytes(key).verify(
            (artifact / (name + '.sig')).read_bytes(), (name + '\n' + digest).encode())
        metadata['keys'][os_name] = base64.b64encode(key).decode()
        require(not old or metadata['keys'][os_name] == old['keys'][os_name], 'Update key changed')
        require(hashlib.sha256(key).hexdigest() == pins[os_name], f'Unrecognized {os_name} update key')
        metadata[os_name] = {'bytes': (artifact / setup).stat().st_size, 'sha256': proof['sha256'][setup]}
        packages.append((name, index, entry))

    metadata['windows']['authenticode'] = proof['windows_authenticode']
    manifest = output / 'release.json'
    manifest.write_text(json.dumps(metadata, indent=2) + '\n')
    public = output / 'public'
    subprocess.run(['node', repo / 'marketing/build.mjs', public, manifest], check=True)
    download = public / 'download'
    shutil.copyfile(manifest, download / 'release.json')
    # Old pages and in-flight updates can still fetch the exact version they requested.
    if old:
        for path in previous.iterdir():
            if path.suffix in ('.nupkg', '.sig', '.pkg', '.exe'):
                require(not path.is_symlink() and path.is_file(), 'Unexpected public download')
                os.link(path, download / path.name)
    files = {
        'myPresenter_app.exe': f'myPresenter-{version}-Windows-x64.exe',
        'myPresenter.pkg': f'myPresenter-{version}-macOS-Universal.pkg',
    }
    for name, index, entry in packages:
        files[name] = name
        files[name + '.sig'] = name + '.sig'
        # The packaging host may have older or unapproved builds. Only advertise
        # the verified full update and never copy its entire releases folder.
        (download / index).write_text(json.dumps({'Assets': [entry]}) + '\n')
    for source, target in files.items():
        dest = download / target
        require(not dest.exists(), 'Refusing to overwrite an immutable download')
        shutil.copyfile(artifact / source, dest)
        require(sha(dest) == proof['sha256'][source], 'Downloaded bytes changed')
    shutil.copytree(web, output / 'presenter')
    require(web_hashes(output / 'presenter') == proof['web_sha256'], 'Staged Web bytes changed')
    compress(output / 'presenter')
    readable(public, output / 'presenter')


def readable(*trees):
    for tree in trees:
        for path in [tree, *tree.rglob('*')]:
            if path.stat().st_nlink == 1 or path.is_dir():
                path.chmod(0o755 if path.is_dir() else 0o644)


def prepare_site(live, output, repo):
    """New pages, and the same downloads and update feed as the live site."""
    public, download = output / 'public', live / 'download'
    subprocess.run(['node', repo / 'marketing/build.mjs', public, download / 'release.json'], check=True)
    for path in download.iterdir():
        if path.name != 'index.html':
            require(not path.is_symlink() and path.is_file(), 'Unexpected public download')
            os.link(path, public / 'download' / path.name)
    lost = {p.relative_to(live) for p in live.rglob('*.html')} - {p.relative_to(public) for p in public.rglob('*.html')}
    require(not lost, f'Pages would disappear: {sorted(map(str, lost))}')
    readable(public)


def exchange(a, b):
    # The site's two roots are on the same Linux filesystem. No request can
    # observe an empty folder during a switch, including a switch back.
    rename = ctypes.CDLL(None, use_errno=True).renameat2
    if rename(-100, os.fsencode(a), -100, os.fsencode(b), 2):  # RENAME_EXCHANGE
        raise OSError(ctypes.get_errno(), f'Cannot switch {a.name}')


def activate(output, site, service):
    require((output / 'public/download/release.json').is_file(), 'No staged release')
    current = service.resolve(strict=True)
    # Keep the running gateway, its data and all myPlan files in place.
    # gateway/deploy.sh lists "./presenter/..."
    lines = [re.sub(r'^(\w{64}  )\./', r'\1', line) for line in (current / 'SHA256SUMS').read_text().splitlines()]
    sums = [line for line in lines if not line[66:].startswith('presenter/')]
    sums += [f'{digest}  presenter/{path}' for path, digest in sorted(web_hashes(output / 'presenter').items())]
    (output / 'SHA256SUMS').write_text('\n'.join(sums) + '\n')
    (output / 'SHA256SUMS').chmod(0o644)
    changes = [(output / 'presenter', current / 'presenter'),
               (output / 'SHA256SUMS', current / 'SHA256SUMS'),
               (output / 'public', site / 'public')]
    switched = []
    try:
        for new, old in changes:
            require(service.resolve(strict=True) == current, 'Web deployment changed while staging')
            exchange(new, old)
            switched.append((new, old))
    except BaseException:
        for new, old in reversed(switched):
            exchange(new, old)
        raise


def publish(artifact, web):
    site = Path('/srv/gkbj-group/mypresenter/site')
    service = Path('/srv/gkbj-group/mypresenter-web/current')
    repo = Path(__file__).resolve().parents[2]
    proof = read(artifact / 'release-check.json')
    git = lambda *args: subprocess.check_output(['git', '-C', repo, *args], text=True).strip()
    require(git('rev-parse', 'HEAD') == proof['commit'] and
            not git('status', '--porcelain', '--', 'marketing', 'docs/guide', 'ui/assets/formats', 'tools/package'),
            'Use the verified checkout')
    # Kept outside the document root, mode 0700. After promotion it contains
    # the previous release, including the matching Web files, for rollback.
    output = Path(tempfile.mkdtemp(dir=site, prefix='.switch-'))
    prepare(artifact, web, site / 'public/download', output, repo)
    activate(output, site, service)
    print(f"Published {proof['version']} at https://mypresenter.gkbj.org/download/; rollback in {output}")
    announce(site / 'public')


def announce(public):
    """Tell Bing and the search engines that share its index which pages exist. A failure never undoes a publication."""
    try:
        key = next(file.stem for file in public.glob('*.txt') if re.fullmatch(r'[0-9a-f]{32}', file.stem))
        pages = re.findall(r'<loc>(.*?)</loc>', (public / 'sitemap.xml').read_text())
        body = json.dumps(dict(host='mypresenter.gkbj.org', key=key, urlList=pages)).encode()
        request = urllib.request.Request('https://api.indexnow.org/indexnow', body, {'Content-Type': 'application/json; charset=utf-8'})
        with urllib.request.urlopen(request, timeout=20) as answer:
            print(f'IndexNow received {len(pages)} addresses ({answer.status})')
    except (OSError, StopIteration) as error:
        print(f'IndexNow was not told about the pages: {error!r}')


def publish_site():
    live = Path('/srv/gkbj-group/mypresenter/site/public')
    repo = Path(__file__).resolve().parents[2]
    git = lambda *args: subprocess.check_output(['git', '-C', repo, *args], text=True).strip()
    require(git('rev-parse', 'HEAD') == git('rev-parse', 'origin/main') and
            not git('status', '--porcelain', '--', 'marketing', 'docs/guide', 'ui/assets/formats', 'tools/package'),
            'Publish the pages from a clean checkout of main')
    output = Path(tempfile.mkdtemp(dir=live.parent, prefix='.switch-'))
    prepare_site(live, output, repo)
    exchange(output / 'public', live)
    print(f'Published the pages; the previous ones are in {output}')
    announce(live)


if __name__ == '__main__':
    publish_site() if sys.argv[1:] == ['--site'] else publish(*map(Path, sys.argv[1:]))
