import 'dart:convert';

import '../models/models.dart';
import 'day_shift_planner.dart';

/// Ana ekran widget'ında bir gün.
class WidgetDay {
  const WidgetDay({
    required this.date,
    required this.hasRoster,
    this.nurses = const [],
    this.techs = const [],
    this.dayShifts = const [],
    this.myShift,
    this.myDayShift,
  });

  final DateTime date;

  /// O ayın listesi var mı?
  final bool hasRoster;

  /// Nöbetçi hemşireler: "Ayşe", "Banu 16A" (24 kodsuz).
  final List<String> nurses;

  /// Nöbetçi teknikerler: "Ali", "Can 16B".
  final List<String> techs;

  /// 7A ve ek mesai: "Nur", "Gül 19A".
  final List<String> dayShifts;

  /// "Sen kimsin?" seçilen kişinin o günkü nöbeti (24, 16A, 16B, koltuk
  /// dolduran özel mesai); nöbette değilse null.
  final String? myShift;

  /// Kişi nöbette değil de gündüz çalışıyorsa (7A, ek mesai) kodu. Widget
  /// bunu "Nöbettesin" saymaz.
  final String? myDayShift;

  Map<String, Object?> toJson() => {
    'd':
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}',
    'r': hasRoster,
    'n': nurses,
    't': techs,
    'a': dayShifts,
    if (myShift != null) 'm': myShift,
    if (myDayShift != null) 'g': myDayShift,
  };
}

/// Ana ekran widget'ının verisi (saf Dart): bugünden başlayarak birkaç
/// günün nöbetçileri. Widget uygulama açılmadan da günü kendisi ilerletir;
/// bu yüzden tek gün değil, önümüzdeki günler birlikte yazılır.
class HomeWidgetData {
  const HomeWidgetData._();

  /// Widget'ın kaç gün önceden bilgisi olsun.
  static const defaultDays = 14;

  static String _first(String name) => name.trim().split(RegExp(r'\s+')).first;

  /// [from] gününden itibaren [days] gün. [dayShiftsOf] bir ayın 7A'larını
  /// verir (sorumlu hemşire planı + elle yazılanlar). Adlar kısa (ilk ad;
  /// aynı ilk adı taşıyan iki kişi varsa soyadın baş harfiyle).
  static List<WidgetDay> build({
    required DateTime from,
    required Iterable<MonthPlan> plans,
    required Iterable<Person> people,
    required List<DayShift> Function(MonthPlan plan) dayShiftsOf,
    String? selfId,
    int days = defaultDays,
  }) {
    final byKey = {for (final p in plans) (p.year, p.month): p};
    final firstNames = <String, int>{};
    for (final p in people) {
      final f = _first(p.name);
      firstNames[f] = (firstNames[f] ?? 0) + 1;
    }
    final names = {
      for (final p in people)
        p.id: () {
          final parts = p.name.trim().split(RegExp(r'\s+'));
          final f = parts.first;
          if ((firstNames[f] ?? 0) > 1 && parts.length > 1) {
            return '$f ${parts.last.substring(0, 1)}.';
          }
          return f;
        }(),
    };
    String name(String id) => names[id] ?? '?';
    String label(String id, String code) =>
        code == '24' ? name(id) : '${name(id)} $code';

    final cache = <(int, int), List<DayShift>>{};
    return [
      for (var i = 0; i < days; i++)
        () {
          final date = DateTime(from.year, from.month, from.day + i);
          final plan = byKey[(date.year, date.month)];
          if (plan == null || !plan.hasRoster) {
            return WidgetDay(date: date, hasRoster: false);
          }
          final a = plan.assignments[date.day];
          final shifts = <String, String>{};
          String seatCode(String id) =>
              a?.customShifts[id] ??
              (a?.shift16aIds.contains(id) ?? false ? '16A' : '24');
          final nurses = <String>[];
          final techs = <String>[];
          if (a != null) {
            for (final id in a.nurseIds) {
              shifts[id] = seatCode(id);
              nurses.add(label(id, shifts[id]!));
            }
            for (final id in [?a.techId, ...a.extraTechIds]) {
              shifts[id] = seatCode(id);
              techs.add(label(id, shifts[id]!));
            }
            if (a.tech16bId case final id?) {
              shifts[id] = '16B';
              techs.add(label(id, '16B'));
            }
          }
          final dayShifts = <String>[];
          final daytime = <String>{};
          final seven = cache[(plan.year, plan.month)] ??= dayShiftsOf(plan);
          for (final s in seven) {
            if (s.day != date.day || shifts.containsKey(s.personId)) continue;
            shifts[s.personId] = '7A';
            daytime.add(s.personId);
            dayShifts.add(name(s.personId));
          }
          for (final e in (a?.extraShifts ?? const {}).entries) {
            if (shifts.containsKey(e.key)) continue;
            shifts[e.key] = e.value;
            daytime.add(e.key);
            dayShifts.add(label(e.key, e.value));
          }
          return WidgetDay(
            date: date,
            hasRoster: true,
            nurses: nurses,
            techs: techs,
            dayShifts: dayShifts,
            myShift: selfId == null || daytime.contains(selfId)
                ? null
                : shifts[selfId],
            myDayShift: daytime.contains(selfId) ? shifts[selfId] : null,
          );
        }(),
    ];
  }

  /// Widget'a yazılan JSON: `{"self": "Ayşe", "days": [...]}`.
  static String encode(List<WidgetDay> days, {String? selfName}) => jsonEncode({
    if (selfName != null) 'self': _first(selfName),
    'days': [for (final d in days) d.toJson()],
  });
}
