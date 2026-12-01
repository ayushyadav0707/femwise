import 'package:femwise/main.dart';
import 'package:femwise/services/account_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = AccountService.instance;
  final storageDate = DateFormat('yyyy-MM-dd');
  final displayDate = DateFormat('MMM dd, yyyy');
  late DateTime today;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(
        {'demo_tracking_enabled': 'false'});
    GoogleFonts.config.allowRuntimeFetching = false;
    today = DateUtils.dateOnly(DateTime.now());
    await service.initialize();
  });

  testWidgets('A saved non-period day overrides the calendar period fill',
      (tester) async {
    final yesterday = DateUtils.addDaysToDate(today, -1);
    await service.updateProfile({
      'lastPeriodStartDate':
          storageDate.format(DateUtils.addDaysToDate(yesterday, -1)),
      'averagePeriodDuration': 5,
      'typicalCycleLength': 29,
    });
    await service.saveDailyLog(storageDate.format(yesterday),
        {'isOnPeriod': false, 'unusualBleedingLastCycle': true}, {});

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    if (yesterday.month != today.month) {
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
    }

    final loggedCell = find.descendant(
        of: find.byType(TableCalendar),
        matching: find.text('${yesterday.day}'));
    final dayCircles = tester
        .widgetList<Container>(
            find.ancestor(of: loggedCell, matching: find.byType(Container)))
        .map((widget) => widget.decoration)
        .whereType<BoxDecoration>()
        .where((decoration) => decoration.shape == BoxShape.circle);
    expect(dayCircles, isEmpty);

    await Scrollable.ensureVisible(tester.element(loggedCell), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(loggedCell);
    await tester.pumpAndSettle();
    expect(find.text('Spotting last cycle:'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);
  });

  testWidgets('A passed estimate clears until a new period start is logged',
      (tester) async {
    final oldStart = DateUtils.addDaysToDate(today, -30);
    await service.updateProfile({
      'lastPeriodStartDate': storageDate.format(oldStart),
      'averagePeriodDuration': 5,
      'typicalCycleLength': 29,
    });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(find.text('Estimate passed'), findsOneWidget);
    expect(find.text('Ovulation Est.: '), findsNothing);
    expect(find.text('Fertile Window: '), findsNothing);
    expect(find.text(displayDate.format(DateUtils.addDaysToDate(today, -1))),
        findsNothing);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    final periodToggle = find.text('Are you on your period?');
    await tester.ensureVisible(periodToggle);
    await tester.tap(periodToggle);
    await tester.pumpAndSettle();
    final saveButton = find.text('Save Daily Log');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Estimate passed'), findsNothing);
    expect(find.text(displayDate.format(DateUtils.addDaysToDate(today, 29))),
        findsOneWidget);
  });

  testWidgets('An estimate for today remains available for the day',
      (tester) async {
    await service.updateProfile({
      'lastPeriodStartDate':
          storageDate.format(DateUtils.addDaysToDate(today, -29)),
      'averagePeriodDuration': 5,
      'typicalCycleLength': 29,
    });
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Estimate passed'), findsNothing);
    expect(find.text(displayDate.format(today)), findsOneWidget);
  });
}
