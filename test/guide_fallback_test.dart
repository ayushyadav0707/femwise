import 'package:femwise/screens/guide_run_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Granted camera permission still allows a timed pose fallback',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (_) async => 1);
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/camera'),
        (_) async => <dynamic>[]);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'), (_) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global/events'),
        (_) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'), (call) async {
      if (call.method == 'create') {
        final playerId = (call.arguments as Map)['playerId'];
        messenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$playerId'),
            (_) async => null);
      }
      if (call.method == 'setReleaseMode') {
        throw PlatformException(code: 'audio_unavailable');
      }
      return null;
    });

    await tester.pumpWidget(const MaterialApp(
      home: GuideRunScreen(guide: {
        'steps': [
          {
            'type': 'pose',
            'title': 'Seated pose',
            'instructions': 'Follow the reference image.',
            'duration_minutes': 1,
            'image': 'assets/pose_images_stress/easy_pose_sukhasana.jpg',
          },
          {
            'type': 'breathing',
            'title': 'Next breathing step',
            'duration_minutes': 2,
          },
        ],
      }),
    ));
    await tester.pumpAndSettle();
    expect(find.text('No camera available.'), findsOneWidget);

    await tester.tap(find.text('Continue without camera'));
    await tester.pump();
    expect(find.text('Seated pose'), findsOneWidget);
    expect(find.text('Remaining: 1:00'), findsOneWidget);

    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Next breathing step'), findsOneWidget);
    expect(find.text('Remaining: 2:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
