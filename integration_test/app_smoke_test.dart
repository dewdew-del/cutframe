// The real app with real services: import a clip, see it in the filmstrip and the player.
// Run: flutter test integration_test/app_smoke_test.dart -d windows
import 'dart:io';

import 'package:cutframe/engine/tools.dart';
import 'package:cutframe/main.dart';
import 'package:cutframe/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('import a clip: filmstrip shows it and the player opens it', (tester) async {
    MediaKit.ensureInitialized();
    final tools = FfTools.locate();
    final dir = await Directory.systemTemp.createTemp('cutframe_smoke');
    final clip = p.join(dir.path, 'event clip.mp4');
    final gen = await tools.run(tools.ffmpeg, [
      '-y', '-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=30', '-t', '3', '-pix_fmt', 'yuv420p', clip,
    ]);
    expect(gen.exitCode, 0, reason: gen.stderr);

    final session = Session();
    final services = buildServices(tools, session, p.join(dir.path, 'work'));
    await tester.pumpWidget(CutFrameApp(session: session, services: services, tools: tools));
    expect(find.textContaining('Drop clips here'), findsOneWidget);

    final result = await tester.runAsync(() => services.importPaths([dir.path]));
    expect(result!.skipped, isEmpty);
    session.addClips(result.clips);
    for (var i = 0; i < 40 && services.playback.openPath == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }

    expect(session.clips.length, 1);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(services.playback.openPath, clip);

    await tester.runAsync(services.playback.dispose);
    await dir.delete(recursive: true);
  });
}
