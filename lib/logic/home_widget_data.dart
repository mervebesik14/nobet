import 'dart:convert';

import '../models/models.dart';
import 'day_shift_planner.dart';

/// Widget'ta bir kişi: kısa ad ve vardiya kodu (24 ise null).
class WidgetPerson {
  const WidgetPerson(this.name, [this.code]);

  final String name;

  /// "16A", "16B", "7A", özel mesai adı; 24 nöbette null.
  final String? code;

  Map<String, Object?> toJson() => {'p': name, 'c': ?code};

  @override
  bool operator ==(Object other) =>
      other is WidgetPerson && other.name == name && other.code == code;

  @override
  int get hashCode => Object.hash(name, code);

  @override
  String toString() => code == null ? name : '$name $code';
}

/// Ana ekran widget'ında bir gün.
class WidgetDay {
  const WidgetDay({
    required this.date,
    required this.hasRoster,
    this.nurses = const [],
    this.techs = const [],
    this.myShift,
    this.myDayShift,
  });

  final DateTime date;

  /// O ayın listesi var mı?
  final bool hasRoster;

  /// O gün çalışan hemşireler: önce nöbet (24, 16A, özel mesai), sonra 7A
  /// ve ek mesai; her biri kendi koduyla.
  final List<WidgetPerson> nurses;

  /// O gün çalışan teknikerler: 24, 16A, fazla kişi, 16B, sonra 7A ve ek
  /// mesai.
  final List<WidgetPerson> techs;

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
    'n': [for (final p in nurses) p.toJson()],
    't': [for (final p in techs) p.toJson()],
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

  /// Widget'taki kısa adlar (kimlik → ad): ilk ad; aynı ilk adı taşıyan
  /// iki kişi varsa soyadın baş harfiyle ("Ayşe K.").
  static Map<String, String> shortNames(Iterable<Person> people) {
    final firstNames = <String, int>{};
    for (final p in people) {
      final f = _first(p.name);
      firstNames[f] = (firstNames[f] ?? 0) + 1;
    }
    return {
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
  }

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
    final names = shortNames(people);
    final roles = {for (final p in people) p.id: p.role};
    String name(String id) => names[id] ?? '?';
    WidgetPerson person(String id, String code) =>
        WidgetPerson(name(id), code == '24' ? null : code);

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
          final nurses = <(String, WidgetPerson)>[];
          final techs = <(String, WidgetPerson)>[];
          if (a != null) {
            for (final id in a.nurseIds) {
              shifts[id] = seatCode(id);
              nurses.add((id, person(id, shifts[id]!)));
            }
            for (final id in [?a.techId, ...a.extraTechIds]) {
              shifts[id] = seatCode(id);
              techs.add((id, person(id, shifts[id]!)));
            }
            if (a.tech16bId case final id?) {
              shifts[id] = '16B';
              techs.add((id, person(id, '16B')));
            }
          }
          // 7A ve ek mesai: kişinin kendi grubunun sonunda.
          final daytime = <String>{};
          void addDaytime(String id, String code) {
            if (shifts.containsKey(id)) return;
            shifts[id] = code;
            daytime.add(id);
            (roles[id] == Role.radiologyTech ? techs : nurses).add((
              id,
              person(id, code),
            ));
          }

          final seven = cache[(plan.year, plan.month)] ??= dayShiftsOf(plan);
          for (final s in seven) {
            if (s.day == date.day) addDaytime(s.personId, '7A');
          }
          for (final e in (a?.extraShifts ?? const {}).entries) {
            addDaytime(e.key, e.value);
          }
          // Kendi adın listede tekrar edilmez: widget rozetle gösterir.
          List<WidgetPerson> others(List<(String, WidgetPerson)> list) => [
            for (final (id, p) in list)
              if (id != selfId) p,
          ];
          return WidgetDay(
            date: date,
            hasRoster: true,
            nurses: others(nurses),
            techs: others(techs),
            myShift: selfId == null || daytime.contains(selfId)
                ? null
                : shifts[selfId],
            myDayShift: daytime.contains(selfId) ? shifts[selfId] : null,
          );
        }(),
    ];
  }

  /// Widget'a yazılan JSON: `{"self": "Ayşe", "days": [...]}`. [selfName]
  /// listelerdeki kısa ad ([shortNames]); widget bu adı listede göstermez.
  static String encode(List<WidgetDay> days, {String? selfName}) => jsonEncode({
    'self': ?selfName,
    'days': [for (final d in days) d.toJson()],
  });
}
