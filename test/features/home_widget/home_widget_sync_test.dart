import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:nobet_listesi/features/home_widget/home_widget_sync.dart';
import 'package:nobet_listesi/models/models.dart';
import 'package:nobet_listesi/shared/platform_services.dart';
import 'package:nobet_listesi/shared/providers.dart';

import '../../helpers.dart';

void main() {
  tearDown(() => Hive.close());

  testWidgets('liste değişince widget verisi yazılır', (tester) async {
    final boxes = (await tester.runAsync(openTestBoxes))!;
    final services = FakePlatformServices();
    await tester.runAsync(() async {
      await boxes.people.put(
        'a',
        const Person(id: 'a', name: 'Ayşe Yılmaz', role: Role.nurse),
      );
      await boxes.meta.put('selfPersonId', 'a');
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...boxOverrides(boxes),
          platformServicesProvider.overrideWithValue(services),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 3, 9)),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            ref.watch(homeWidgetWatcherProvider);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    var json = jsonDecode(services.homeWidgetJson!) as Map<String, Object?>;
    expect(json['self'], 'Ayşe');
    expect((json['days']! as List).first, containsPair('r', false));

    await tester.runAsync(
      () => boxes.monthPlans.put(
        '2026-12',
        const MonthPlan(
          year: 2026,
          month: 12,
          assignments: {
            3: DayAssignment(day: 3, nurseIds: ['a']),
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    json = jsonDecode(services.homeWidgetJson!) as Map<String, Object?>;
    final today = (json['days']! as List).first as Map<String, Object?>;
    expect(today['d'], '2026-12-03');
    // Kendisi listede değil, rozette.
    expect(today['n'], isEmpty);
    expect(today['m'], '24');
  });
}
