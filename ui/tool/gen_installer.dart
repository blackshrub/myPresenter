// Run from ui with FFmpeg on PATH: flutter test tool/gen_installer.dart
// The .pkg uses the still. Velopack draws real Windows install progress
// over the lower edge of the GIF and plays frames at their average delay.
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/design/logo.dart';

void main() {
  test('export the myPresenter installers from the Flutter artwork', () async {
    final output = Directory('../tools/package/art').absolute;
    final frames = Directory.systemTemp.createTempSync('installer-');
    addTearDown(() => frames.deleteSync(recursive: true));
    Future<void> draw(File file, Size size, InstallerArt art) async {
      final recorder = PictureRecorder();
      art.paint(Canvas(recorder), size);
      final picture = recorder.endRecording();
      final image = await picture.toImage(size.width.toInt(), size.height.toInt());
      final bytes = await image.toByteData(format: ImageByteFormat.png);
      file.writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
      picture.dispose();
    }

    await draw(File('${output.path}/cue.png'), const Size(158, 92), const InstallerArt(1));
    const count = 40;
    for (var i = 0; i < count; i++) {
      await draw(File('${frames.path}/$i.png'), const Size(424, 232), InstallerArt(i / count, loop: true));
    }
    final result = await Process.run('ffmpeg', [
      '-loglevel', 'error', '-y', '-framerate', '20', '-i', '${frames.path}/%d.png',
      '-filter_complex', 'split[a][b];[a]palettegen[p];[b][p]paletteuse=dither=bayer:bayer_scale=4',
      '-loop', '0', '${output.path}/cue.gif',
    ]);
    expect(result.exitCode, 0, reason: result.stderr.toString());
  });
}
