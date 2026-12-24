"""Exercise publication on scratch directories only, with throwaway Ed25519 keys."""
import base64
import hashlib
import json
from pathlib import Path
import tarfile
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
import zipfile

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat

import publish_stable as release
import staged


class StableDownload(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.site = self.root / 'site'
        self.service = self.root / 'service'
        (self.site / 'public').mkdir(parents=True)
        (self.site / 'public/index.html').write_text('previous site')
        (self.service / 'presenter').mkdir(parents=True)
        (self.service / 'presenter/index.html').write_text('previous Web')
        (self.service / 'SHA256SUMS').write_text('a' * 64 + '  ./gateway/access.py\n' + 'b' * 64 + '  ./presenter/index.html\n')
        self.keys = [Ed25519PrivateKey.generate() for _ in range(2)]
        project = Path(__file__).resolve().parents[2]
        self.repo = self.root / 'repo'
        (self.repo / 'tools/package').mkdir(parents=True)
        for folder in ['api', 'marketing']:
            (self.repo / folder).symlink_to(project / folder, target_is_directory=True)
        pins = {name: hashlib.sha256(key.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)).hexdigest()
                for name, key in zip(['windows', 'macos'], self.keys)}
        (self.repo / 'tools/package/update-key-fingerprints.json').write_text(json.dumps(pins))

    def build(self, version):
        output = self.root / version
        web = output / 'web'
        files = output / 'files'
        web.mkdir(parents=True)
        files.mkdir()
        data = dict(version=version, commit='a' * 40, protocol=dict(major=1, minor=66),
                    contract_sha256=release.sha(self.repo / 'api/proto/mypresenter/api/v1/api.proto'))
        (web / 'build-info.json').write_text(json.dumps(data))
        (web / 'index.html').write_text('web ' + version)
        (web / 'main.dart.wasm').write_bytes(b'\0asm' * 500)
        (files / 'myPresenter_app.exe').write_text('installer ' + version)
        (files / 'myPresenter.pkg').write_text('installer ' + version)
        for key, app, channel in zip(self.keys, ['myPresenter.App', 'org.gkbj.mypresenter'],
                                     ['stable', 'osx-universal-stable']):
            pub = key.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)
            name = f'{app}-{version}-{channel}-full.nupkg'
            with zipfile.ZipFile(files / name, 'w') as pack:
                if channel == 'stable':
                    data['windows_update_public_key'] = base64.b64encode(pub).decode()
                    pack.writestr('lib/app/mypresenter.exe', base64.b64encode(pub) + staged.PUBLIC_URL)
                else:
                    pack.writestr('lib/app/Contents/Resources/update.pub', pub)
                    pack.writestr('lib/app/Contents/Helpers/mypresenter-core', staged.PUBLIC_URL)
                pack.writestr(('lib/app/' if channel == 'stable' else 'lib/app/Contents/Resources/data/') + 'backgrounds/dove.webp', 'dove')
            digest = release.sha(files / name)
            (files / (name + '.sig')).write_bytes(key.sign((name + '\n' + digest).encode()))
            asset = dict(PackageId=app, Version=version, Type='Full', FileName=name, SHA256=digest,
                         Size=(files / name).stat().st_size)
            (files / f'releases.{channel}.json').write_text(json.dumps({'Assets': [asset, {'Version': '9.0.0'}]}))
        data.update(channel='stable', distributable=True, windows_authenticode=False, targets=['windows', 'web', 'macos'],
                    sha256=release.web_hashes(files), web_sha256=release.web_hashes(web))
        (files / 'release-check.json').write_text(json.dumps(data))
        return files, web, self.site / 'public/download', output, self.repo

    def test_paired_update_and_interrupted_publication(self):
        for version in ['1.0.0', '1.0.1']:
            args = self.build(version)
            release.prepare(*args)
            out = args[3]
            if version == '1.0.1':
                # Fail the last rename, after Web and its manifest switched.
                exchange = release.exchange
                def fail_site(new, old):
                    if old.name == 'public':
                        raise OSError('test')
                    exchange(new, old)
                with patch.object(release, 'exchange', fail_site), self.assertRaises(OSError):
                    release.activate(out, self.site, self.service)
                self.assertEqual((self.service / 'presenter/index.html').read_text(), 'web 1.0.0')
                self.assertEqual(release.read(args[2] / 'release.json')['version'], '1.0.0')
            release.activate(out, self.site, self.service)
            download = args[2]
            for prefix in ['/', '/id/']:
                folder = self.site / 'public' / prefix.strip('/')
                home = (folder / 'index.html').read_text()
                self.assertIn(f'class="button primary get-app" href="{prefix}download/"', home.partition('</header>')[0])
                self.assertIn(f'myPresenter {version}</p>', home)
                for name in ('canva', 'drive', 'pptx', 'pdf'):
                    icon = f'assets/formats/{name}.png'
                    self.assertIn(f'src="/{icon}"', home)
                    self.assertTrue((self.site / 'public' / icon).is_file())
                install = (folder / 'download/index.html').read_text()
                self.assertIn(f'class="brand" href="{prefix}"', install)
                features = {'/': '/features/', '/id/': '/id/fitur/'}[prefix]
                self.assertIn(f'href="{features}"', install)
                self.assertIn(f'href="{prefix}download/"', (self.site / 'public' / features.strip('/') / 'index.html').read_text())
            self.assertIn('  gateway/access.py', (self.service / 'SHA256SUMS').read_text())
            self.assertNotIn('b' * 64, (self.service / 'SHA256SUMS').read_text())
            self.assertIn('presenter/main.dart.wasm.br', (self.service / 'SHA256SUMS').read_text())
            self.assertLess((self.service / 'presenter/main.dart.wasm.br').stat().st_size, 200)
            self.assertIn(f'myPresenter-{version}-macOS-Universal.pkg', (download / 'index.html').read_text())
            self.assertIs(release.read(download / 'release.json')['windows']['authenticode'], False)
            self.assertIn('penerbit', (self.site / 'public/id/download/index.html').read_text())
            self.assertIn('Uji lapangan Mac', (self.site / 'public/id/download/index.html').read_text())
            self.assertIn('Mac field tests', (download / 'index.html').read_text())
            self.assertIn('Unknown publisher', (self.site / 'public/en/download/index.html').read_text())
            self.assertIn(f'myPresenter-{version}-Windows-x64.exe',
                          (self.site / 'public/en/download/index.html').read_text())
            self.assertEqual((self.service / 'presenter/index.html').read_text(), 'web ' + version)
            for channel in ['stable', 'osx-universal-stable']:
                entries = release.read(download / f'releases.{channel}.json')['Assets']
                self.assertEqual([entry['Version'] for entry in entries], [version])
            self.assertTrue((download / 'myPresenter.App-1.0.0-stable-full.nupkg.sig').is_file())
        self.keys[1] = Ed25519PrivateKey.generate()
        with self.assertRaisesRegex(ValueError, 'Update key changed'):
            release.prepare(*self.build('1.0.2'))
        with self.assertRaisesRegex(ValueError, 'must increase'):
            release.prepare(*self.build('0.9.0'))

    def test_new_pages_keep_every_download(self):
        args = self.build('1.0.0')
        release.prepare(*args)
        release.activate(args[3], self.site, self.service)
        live, files = self.site / 'public', lambda: release.web_hashes(self.site / 'public/download')
        (live / 'index.html').write_text('old page')
        before, output = files(), self.root / 'pages'
        output.mkdir()
        release.prepare_site(live, output, self.repo)
        self.assertEqual((live / 'index.html').read_text(), 'old page')
        release.exchange(output / 'public', live)
        self.assertEqual(files(), before)
        self.assertIn('myPresenter 1.0.0</p>', (live / 'index.html').read_text())
        (live / 'extra').mkdir()
        (live / 'extra/index.html').write_text('a page that the source does not have')
        (self.root / 'again').mkdir()
        with self.assertRaisesRegex(ValueError, 'Pages would disappear'):
            release.prepare_site(live, self.root / 'again', self.repo)

    def test_upgrade_pins_the_live_version_and_both_recovery_files(self):
        args = self.build('1.0.0')
        release.prepare(*args)
        release.activate(args[3], self.site, self.service)
        download = self.site / 'public/download'
        def previous(version='1.0.0'):
            return staged.stable_recovery(download, self.service / 'presenter', self.repo, version, '1.0.1')
        proof = previous()
        self.assertEqual(proof['api'], '1.66')
        self.assertEqual(proof['installer'], release.sha(download / 'myPresenter-1.0.0-Windows-x64.exe'))
        with self.assertRaisesRegex(ValueError, 'newer stable'):
            previous('1.0.1')
        with self.assertRaisesRegex(ValueError, 'does not match'):
            previous('0.9.9')
        (download / 'myPresenter-1.0.0-Windows-x64.exe').write_bytes(b'other')
        with self.assertRaisesRegex(ValueError, 'Recovery installer changed'):
            previous()
        (download / 'myPresenter.App-1.0.0-stable-full.nupkg').write_bytes(b'other')
        with self.assertRaises(InvalidSignature):
            previous()

    def test_windows_publisher_notice_requires_a_confirmed_status(self):
        args = self.build('1.0.0')
        check = args[0] / 'release-check.json'
        data = release.read(check)
        for status in [None, 'false', 1]:
            check.write_text(json.dumps(dict(data, windows_authenticode=status)))
            with self.assertRaisesRegex(ValueError, 'publisher status'):
                release.prepare(*args)
        check.write_text(json.dumps(dict(data, windows_authenticode=True)))
        release.prepare(*args)
        self.assertNotIn('Unknown publisher', (args[3] / 'public/en/download/index.html').read_text())

    def test_staging_requires_the_matching_web_mac_and_installer_run(self):
        files, web, _, folder, repo = self.build('1.0.0')
        proof = release.read(files / 'release-check.json')
        pins = release.read(repo / 'tools/package/update-key-fingerprints.json')
        pins['public'] = {name: base64.b64encode(key.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)).decode()
                          for name, key in zip(('windows', 'macos'), self.keys)}
        # A staged build has a fresh index. Refuse indexes with additional versions.
        for index in files.glob('releases.*.json'):
            with self.assertRaises(ValueError):
                staged.check_update(files, '1.0.0', 'macos' if 'osx' in index.name else 'windows', pins)
            index.write_text(json.dumps({'Assets': release.read(index)['Assets'][:1]}))
            proof['sha256'][index.name] = release.sha(index)
        source = Path(self.enterContext(TemporaryDirectory()))
        objects = source / 'assets/backgrounds/objects'
        objects.mkdir(parents=True)
        (objects / 'dove.webp').write_text('dove')
        self.enterContext(patch.object(staged, 'REPO', source))
        for platform in ('windows', 'macos'):
            with self.subTest(platform=platform):
                path = staged.check_update(files, '1.0.0', platform, pins)
                self.assertTrue(path.is_file())
                (objects / 'fire.webp').write_text('not in the package')
                with self.assertRaisesRegex(ValueError, 'Lyric backgrounds'):
                    staged.check_update(files, '1.0.0', platform, pins)
                (objects / 'fire.webp').unlink()
                with self.assertRaisesRegex(ValueError, 'Unrecognized public key'):
                    staged.check_update(files, '1.0.0', platform, dict(pins, **{platform: '0' * 64}))
        (files / 'release-check.json').unlink()
        files.rename(folder / 'artifact')
        proof.update(stage='71-1', pending_signatures=False, distributable=False, mac_manifest='b' * 64)
        (folder / 'sealed.json').write_text(json.dumps(proof))
        (folder / 'macos').mkdir()
        receipt = folder / 'macos/verified.sha256'
        receipt.write_text('wrong manifest')
        with self.assertRaisesRegex(ValueError, 'Mac verification'):
            staged.verified(folder, proof['commit'])
        receipt.write_text('b' * 64 + '  manifest.txt\n')
        # The Windows VM's stage run 71 and installer run 72, as vm-build.sh records them
        runs = Path(self.enterContext(TemporaryDirectory()))
        sealed = release.sha(folder / 'sealed.json')
        for run, mode, extra in (('71', 'stage', {'stage': '71-1'}), ('72', 'install', {'stage': '71-1', 'release': sealed})):
            (runs / run).mkdir()
            (runs / run / 'result.json').write_text(json.dumps(dict(status='success', mode=mode, commit=proof['commit'], **extra)))
        log = runs / '72/log'
        with patch.object(staged, 'RUNS', runs):
            log.write_text('Verified stable stage 71-1 release wrong at ' + proof['commit'] + '\r\n')
            with self.assertRaisesRegex(ValueError, 'run evidence'):
                staged.complete(folder, '72', proof['commit'])
            log.write_text(log.read_text().replace('wrong', sealed))
            verified, checked_web = staged.complete(folder, '72', proof['commit'])
            self.assertEqual(checked_web, web)
            self.assertIs(release.read(verified / 'release-check.json')['distributable'], True)
            (verified / 'myPresenter_app.exe').write_text('changed')
            with self.assertRaisesRegex(ValueError, 'Release changed'):
                staged.complete(folder, '72', proof['commit'])

    def test_a_stage_comes_from_the_windows_vm_and_must_match_the_run_log(self):
        root = Path(self.enterContext(TemporaryDirectory()))
        source, runs = root / 'source', root / 'runs'
        (source / 'windows').mkdir(parents=True)
        (runs / '7').mkdir(parents=True)
        name = 'myPresenter.App-1.0.0-stable-full.nupkg'
        (source / 'windows/release-check.json').write_text('{"version": "1.0.0"}')
        (source / 'windows/releases.stable.json').write_text(json.dumps({'Assets': [{'FileName': name, 'Size': 7}]}))
        (source / 'windows/myPresenter_app.exe').write_bytes(b'stubpackage')
        (source / 'bootstrap.sha256').write_text('a' * 64)
        with zipfile.ZipFile(source / 'web.zip', 'w') as web:
            web.writestr('./index.html', 'web')
        archive = runs / '7/windows.tar'
        with tarfile.open(archive, 'w') as tar:
            for part in ('windows', 'web.zip', 'bootstrap.sha256'):
                tar.add(source / part, part)
        for logged, good in ((release.sha(archive).upper(), True), ('0' * 64, False)):
            folder = root / ('good' if good else 'bad')
            folder.mkdir()
            result = {'stage': '7-1', 'archive_sha256': release.sha(archive)}
            with patch.multiple(staged, RUNS=runs, check_run=lambda *_: result, log_line=lambda *_: logged):
                if good:
                    self.assertEqual(staged.fetch(folder, '7', 'a' * 40), '7-1')
                    self.assertEqual((folder / 'windows' / name).read_bytes(), b'package')
                    self.assertEqual((folder / 'web/index.html').read_text(), 'web')
                else:
                    with self.assertRaises(ValueError):
                        staged.fetch(folder, '7', 'a' * 40)
                    self.assertFalse((folder / 'windows').exists())

    def test_an_update_left_out_of_the_stage_is_cut_from_setup(self):
        windows = Path(self.enterContext(TemporaryDirectory()))
        name = 'myPresenter.App-1.0.0-stable-full.nupkg'
        (windows / 'release-check.json').write_text('{"version": "1.0.0"}')
        (windows / 'releases.stable.json').write_text(json.dumps({'Assets': [{'FileName': name, 'Size': 7}]}))
        (windows / 'myPresenter_app.exe').write_bytes(b'stub' + b'package')
        staged.cut_update(windows)
        self.assertEqual((windows / name).read_bytes(), b'package')
        (windows / name).write_bytes(b'sent whole')  # a signed Setup: the archive carries it
        staged.cut_update(windows)
        self.assertEqual((windows / name).read_bytes(), b'sent whole')

    def test_first_publication_rejects_a_valid_signature_from_a_test_key(self):
        for i, platform in enumerate(['windows', 'macos']):
            with self.subTest(platform=platform):
                original = self.keys[i]
                self.keys[i] = Ed25519PrivateKey.generate()
                with self.assertRaisesRegex(ValueError, f'Unrecognized {platform} update key'):
                    release.prepare(*self.build(f'1.0.{i}'))
                self.keys[i] = original
        self.assertFalse((self.site / 'public/download').exists())

    def test_reject_invalid_inputs_before_switching(self):
        with self.assertRaisesRegex(ValueError, 'stable version'):
            release.prepare(*self.build('1.0.0-beta.1'))
        args = self.build('1.0.0')
        (args[1] / 'index.html').write_text('changed')
        with self.assertRaisesRegex(ValueError, 'Web bundle changed'):
            release.prepare(*args)
        args = self.build('1.0.1')
        next(args[0].glob('*.nupkg.sig')).write_bytes(bytes(64))
        with self.assertRaises(InvalidSignature):
            release.prepare(*args)
        self.assertEqual((self.site / 'public/index.html').read_text(), 'previous site')
        self.assertEqual((self.service / 'presenter/index.html').read_text(), 'previous Web')


if __name__ == '__main__':
    unittest.main()
