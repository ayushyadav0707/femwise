import 'package:femwise/main.dart';
import 'package:femwise/services/account_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

final _periodToggle = find.text('Are you on your period?');
final _saveButton = find.text('Save Daily Log');
final _spottingPrompt = find.text('Unusual Bleeding in Last Cycle?');

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openLog(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(const MyApp());
  await tester.pumpAndSettle();
  await _tapVisible(tester, find.byType(FloatingActionButton));
}

Future<void> _enterText(
    WidgetTester tester, Finder field, String value) async {
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = AccountService.instance;
  late String today;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(
        {'demo_tracking_enabled': 'false'});
    GoogleFonts.config.allowRuntimeFetching = false;
    today = DateFormat('yyyy-MM-dd').format(DateTime.now());
  });

  for (final answer in [true, false]) {
    testWidgets('Preserves spotting answer $answer after editing a saved log',
        (tester) async {
      await service.initialize();
      await service.updateProfile({'currentCycleStatus': 'ON_PERIOD'});
      await _openLog(tester);

      await _tapVisible(tester, _periodToggle);
      await tester.ensureVisible(_saveButton);
      await tester.tap(_saveButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_spottingPrompt, findsOneWidget);
      await tester.tap(find.text(answer ? 'Yes' : 'No'));
      await tester.pumpAndSettle();
      expect((await service.getDailyLog(today))!['unusualBleedingLastCycle'],
          answer);

      await _tapVisible(tester, find.byType(FloatingActionButton));
      final notes = find.byType(TextFormField).last;
      await _enterText(tester, notes, 'Updated note');
      await _tapVisible(tester, _saveButton);

      expect(_spottingPrompt, findsNothing);
      final log = (await service.getDailyLog(today))!;
      expect(log['notes'], 'Updated note');
      expect(log['unusualBleedingLastCycle'], answer);
    });
  }

  testWidgets('Changing period status keeps mood and notes', (tester) async {
    await _openLog(tester);

    await _tapVisible(tester, find.text('Happy'));
    final notes = find.byType(TextFormField).last;
    await _enterText(tester, notes, 'Note before changing period status');
    await _tapVisible(tester, _periodToggle);
    await _tapVisible(tester, _saveButton);

    final log = (await service.getDailyLog(today))!;
    expect(log['isOnPeriod'], isTrue);
    expect(log['mood'], 'Happy');
    expect(log['notes'], 'Note before changing period status');
  });

  testWidgets('Rejects zero and accepts a positive menstrual day',
      (tester) async {
    await _openLog(tester);
    await _tapVisible(tester, _periodToggle);

    final menstrualDay = find.byType(TextFormField).first;
    await _enterText(tester, menstrualDay, '0');
    await _tapVisible(tester, _saveButton);
    expect(find.text('Enter a menstrual day of 1 or more.'), findsOneWidget);
    expect(await service.getDailyLog(today), isNull);

    await _enterText(tester, menstrualDay, '2');
    await _tapVisible(tester, _saveButton);
    expect((await service.getDailyLog(today))!['menstrualDay'], 2);
  });
}
