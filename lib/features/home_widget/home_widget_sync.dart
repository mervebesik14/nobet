import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../logic/home_widget_data.dart';
import '../../shared/platform_services.dart';
import '../../shared/providers.dart';
import '../holidays/holidays_controller.dart';
import '../month/month_plan_controller.dart';
import '../people/people_controller.dart';
import '../settings/shift_reminder_notifications.dart';

/// Ana ekran widget'ının verisi: bugünden itibaren
/// [HomeWidgetData.defaultDays] günün nöbetçileri ve "Sen kimsin?" seçilen
/// kişinin vardiyası (JSON).
String buildHomeWidgetJson(Ref ref) {
  final repo = ref.read(monthPlanRepositoryProvider);
  final people = ref.read(peopleProvider);
  final holidays = ref.read(holidaysProvider);
  final settings = ref.read(rosterSettingsProvider);
  final selfId = ref.read(selfPersonProvider);
  final now = ref.read(clockProvider)();
  final days = HomeWidgetData.build(
    from: now,
    plans: repo.getAll(),
    people: people,
    selfId: selfId,
    dayShiftsOf: (plan) => allDayShiftsOf(
      plan,
      repository: repo,
      people: people,
      holidays: holidays,
      settings: settings,
    ),
  );
  final self = selfId == null
      ? null
      : people.where((p) => p.id == selfId).firstOrNull;
  return HomeWidgetData.encode(days, selfName: self?.name);
}

/// Listeler, kişiler ya da "Sen kimsin?" değişince (kısa beklemeyle)
/// widget'ı günceller; uygulama her açıldığında da. Uygulama kökünde
/// izlenir.
final homeWidgetWatcherProvider = Provider<void>((ref) {
  ref.watch(selfPersonProvider);
  ref.watch(peopleProvider);
  final boxes = ref.watch(hiveBoxesProvider);
  final services = ref.watch(platformServicesProvider);

  Future<void> sync() async {
    try {
      await services.updateHomeWidget(buildHomeWidgetJson(ref));
    } on Object {
      // Widget yoksa ya da yazılamazsa sessiz geç.
    }
  }

  Timer? timer;
  void later() {
    timer?.cancel();
    timer = Timer(const Duration(seconds: 2), sync);
  }

  final sub = boxes.monthPlans.watch().listen((_) => later());
  later();
  ref.onDispose(() {
    timer?.cancel();
    sub.cancel();
  });
});
