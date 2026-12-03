import '../models/models.dart';
import 'turkish_collation.dart';
import 'turkish_dates.dart';

/// Bir günde izinli bir kişi.
class LeaveEntry {
  const LeaveEntry(this.personId, this.type);

  final String personId;
  final LeaveType type;

  @override
  bool operator ==(Object other) =>
      other is LeaveEntry && other.personId == personId && other.type == type;

  @override
  int get hashCode => Object.hash(personId, type);
}

/// Aynı rolde başkalarının da izinli olduğu art arda günler.
class LeaveClash {
  const LeaveClash({
    required this.start,
    required this.end,
    required this.others,
    required this.maxOnLeave,
  });

  final DateTime start;
  final DateTime end;

  /// Bu günlerde izinli diğerleri: kişi kimliği → izin türleri.
  final Map<String, Set<LeaveType>> others;

  /// En kalabalık günde (kişinin kendisi dahil) izinli sayısı.
  final int maxOnLeave;
}

/// [LeaveOverlap.clashes] sonucu.
class LeaveClashReport {
  const LeaveClashReport({
    required this.clashes,
    required this.overLimitDays,
    required this.limit,
    required this.lines,
  });

  final List<LeaveClash> clashes;

  /// Kişinin izniyle sınırı aşan günler (sınır 0 ise boş).
  final List<DateTime> overLimitDays;

  /// Aynı gün en fazla izinli (rol içinde, kişinin kendisi dahil); 0 = sınır
  /// yok.
  final int limit;

  /// Kullanıcıya gösterilecek satırlar.
  final List<String> lines;

  bool get isEmpty => clashes.isEmpty;
  bool get overLimit => overLimitDays.isNotEmpty;
}

/// İzin çakışmaları ve izin haritası (saf Dart): hangi gün kimler izinli,
/// yeni izin aynı roldeki başkalarının izniyle çakışıyor mu.
class LeaveOverlap {
  const LeaveOverlap._();

  static DateTime _d(DateTime t) => DateTime(t.year, t.month, t.day);

  /// [from]–[to] arasındaki her gün izinli olanlar (yıllık izin, şua, rapor).
  /// [people] verilirse yalnız onlar (ör. bir rol) sayılır. İzni olmayan gün
  /// haritada yer almaz.
  static Map<DateTime, List<LeaveEntry>> byDay({
    required Iterable<MonthPlan> plans,
    required DateTime from,
    required DateTime to,
    Iterable<Person>? people,
  }) {
    final start = _d(from), end = _d(to);
    final ids = people?.map((p) => p.id).toSet();
    final out = <DateTime, List<LeaveEntry>>{};
    for (final plan in plans) {
      final first = DateTime(plan.year, plan.month);
      final last = DateTime(plan.year, plan.month, plan.daysInMonth);
      if (last.isBefore(start) || first.isAfter(end)) continue;
      for (final type in LeaveType.values) {
        for (final e in plan.leaveMap(type).entries) {
          if (ids != null && !ids.contains(e.key)) continue;
          for (final day in e.value.toSet()) {
            if (day < 1 || day > plan.daysInMonth) continue;
            final date = DateTime(plan.year, plan.month, day);
            if (date.isBefore(start) || date.isAfter(end)) continue;
            final list = out.putIfAbsent(date, () => []);
            // Aynı gün iki türde girilmişse kişi bir kez sayılır.
            if (list.any((x) => x.personId == e.key)) continue;
            list.add(LeaveEntry(e.key, type));
          }
        }
      }
    }
    return out;
  }

  /// Yılın izin haritası: gün → izinliler ([people] ile süzülür).
  static Map<DateTime, List<LeaveEntry>> forYear({
    required int year,
    required Iterable<MonthPlan> plans,
    Iterable<Person>? people,
  }) => byDay(
    plans: plans,
    from: DateTime(year),
    to: DateTime(year, 12, 31),
    people: people,
  );

  /// Haritada en kalabalık günler (en az [min] kişi), çoktan aza, sonra
  /// tarihe göre.
  static List<MapEntry<DateTime, List<LeaveEntry>>> busiest(
    Map<DateTime, List<LeaveEntry>> map, {
    int min = 2,
    int take = 5,
  }) {
    final list =
        [
          for (final e in map.entries)
            if (e.value.length >= min) e,
        ]..sort((a, b) {
          final c = b.value.length.compareTo(a.value.length);
          return c != 0 ? c : a.key.compareTo(b.key);
        });
    return list.take(take).toList();
  }

  /// [personId] için [start]–[end] izni aynı roldeki başkalarının izniyle
  /// çakışıyor mu? Kişinin kendi kayıtlı izni sayılmaz. [limit] > 0 ise
  /// kişiyle birlikte izinli sayısı sınırı aşan günler ayrıca verilir.
  static LeaveClashReport clashes({
    required String personId,
    required DateTime start,
    required DateTime end,
    required Iterable<MonthPlan> plans,
    required Iterable<Person> people,
    int limit = 0,
  }) {
    final person = people.firstWhere((p) => p.id == personId);
    final role = person.role;
    final names = {for (final p in people) p.id: p.name};
    final others = [
      for (final p in people)
        if (p.role == role && p.id != personId) p,
    ];
    final map = byDay(plans: plans, from: start, to: end, people: others);

    final clashes = <LeaveClash>[];
    final over = <DateTime>[];
    DateTime? runStart, runEnd;
    var runOthers = <String, Set<LeaveType>>{};
    var runMax = 0;
    void close() {
      if (runStart != null) {
        clashes.add(
          LeaveClash(
            start: runStart!,
            end: runEnd!,
            others: runOthers,
            maxOnLeave: runMax,
          ),
        );
      }
      runStart = null;
      runOthers = {};
      runMax = 0;
    }

    for (
      var d = _d(start);
      !d.isAfter(_d(end));
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      final here = map[d] ?? const [];
      if (here.isEmpty) {
        close();
        continue;
      }
      runStart ??= d;
      runEnd = d;
      for (final e in here) {
        runOthers.putIfAbsent(e.personId, () => {}).add(e.type);
      }
      final n = here.length + 1;
      if (n > runMax) runMax = n;
      if (limit > 0 && n > limit) over.add(d);
    }
    close();

    final roleName = role.label.toLowerCase();
    String who(Map<String, Set<LeaveType>> m) {
      final ids = m.keys.toList()
        ..sort((a, b) => compareTurkish(names[a] ?? a, names[b] ?? b));
      return ids
          .map(
            (id) =>
                '${names[id] ?? id} (${m[id]!.map((t) => t.shortLabel).join(', ')})',
          )
          .join(', ');
    }

    final lines = [
      for (final c in clashes)
        '${rangeText(c.start, c.end)}: ${who(c.others)} de izinde'
            '${c.maxOnLeave > 2 ? '; en kalabalık gün ${c.maxOnLeave} $roleName izinli' : ''}.',
      if (over.isNotEmpty)
        'Sınır aşılıyor: ${daysText(over)} izinli $roleName sayısı '
            'en fazla $limit olmalı.',
    ];
    return LeaveClashReport(
      clashes: clashes,
      overLimitDays: over,
      limit: limit,
      lines: lines,
    );
  }

  /// "7–11 Ocak", "7 Ocak", "30 Ocak – 2 Şubat".
  static String rangeText(DateTime a, DateTime b) {
    String full(DateTime t) => '${t.day} ${turkishMonthNames[t.month - 1]}';
    if (a == b) return full(a);
    if (a.year == b.year && a.month == b.month) return '${a.day}–${full(b)}';
    return '${full(a)} – ${full(b)}';
  }

  /// Günleri aya göre toplar: "8, 9 Ocak ve 2 Şubat".
  static String daysText(List<DateTime> days) {
    final groups = <(int, int), List<int>>{};
    for (final d in days) {
      groups.putIfAbsent((d.year, d.month), () => []).add(d.day);
    }
    final parts = [
      for (final e in groups.entries)
        '${e.value.join(', ')} ${turkishMonthNames[e.key.$2 - 1]}',
    ];
    if (parts.length == 1) return parts.single;
    return '${parts.sublist(0, parts.length - 1).join(', ')} ve ${parts.last}';
  }
}
