import 'every_other_day_chains.dart';
import 'fatigue_score.dart';
import 'shift_pay.dart';
import '../models/day_assignment.dart';
import 'day_shift_planner.dart';
import '../models/holiday.dart';
import '../models/person.dart';
import '../models/role.dart';
import '../models/roster_settings.dart';
import 'roster_generator.dart';
import 'shift_gaps.dart';
import 'turkish_collation.dart';
import 'work_hours_calculator.dart';

/// Bir kişinin aylık nöbet özeti.
class PersonSummary {
  const PersonSummary({
    required this.personId,
    required this.name,
    required this.role,
    required this.shifts,
    required this.weekendShifts,
    this.preWeekendShifts = 0,
    this.nationalHolidayShifts = 0,
    this.religiousHolidayShifts = 0,
    required this.everyOtherDayPairs,
    required this.workedHours,
    required this.requiredHours,
    this.secondaryShifts = 0,
    this.dayShifts = 0,
    this.isChargeNurse = false,
    this.longGaps = 0,
    this.attendedDays = 0,
    this.everyOtherDayChains = const [],
    this.consecutivePairs = 0,
    this.consecutiveWeekends = 0,
    this.estimatedPay = 0,
  });

  final String personId;
  final String name;
  final Role role;
  final int shifts;
  final int weekendShifts;

  /// Hafta sonunu yiyen (Cuma / tatil öncesi) 24'lük nöbetler; bkz.
  /// [RosterGenerator.preWeekendDays]. 16B gece bittiği için sayılmaz.
  final int preWeekendShifts;

  /// Tam gün resmi (ulusal) tatil nöbetleri.
  final int nationalHolidayShifts;

  /// Tam gün dini bayram (Ramazan / Kurban) nöbetleri.
  final int religiousHolidayShifts;
  final int everyOtherDayPairs;

  /// Gün aşırı zincirler (ör. [3, 5, 7]); bkz. [EveryOtherDayChains].
  final List<List<int>> everyOtherDayChains;

  /// Art arda (d, d+1) nöbet çifti sayısı.
  final int consecutivePairs;

  /// Tahmini net nöbet ücreti (TL); ayarda saat ücreti yoksa 0
  /// (bkz. [ShiftPay]).
  final double estimatedPay;

  /// Art arda iki hafta sonunda da nöbet tutma sayısı.
  final int consecutiveWeekends;

  /// 24/16B nöbet saatleri + 7A saatleri.
  final double workedHours;
  final double requiredHours;

  /// 7A (gündüz mesaisi) gün sayısı.
  final int dayShifts;

  /// Sorumlu hemşire: rol ortalamasına girmez.
  final bool isChargeNurse;

  /// Nöbetler arası 4–5 günlük boşluk sayısı (bkz. [ShiftGaps]).
  final int longGaps;

  /// Hastaneye geldiği gün sayısı: nöbet (24 / 16B / 16A / özel mesai),
  /// 7A ya da ek mesai başladığı ayrı günler (aynı gün bir kez).
  final int attendedDays;

  /// Bunların kaçı 16B (hafif) vardiyası; teknikerler için anlamlıdır.
  final int secondaryShifts;

  /// 24 saat vardiyası sayısı.
  int get primaryShifts => shifts - secondaryShifts;

  /// max(0, çalışılan − gereken)
  double get overtimeHours =>
      workedHours > requiredHours ? workedHours - requiredHours : 0;

  /// max(0, gereken − çalışılan)
  double get missingHours =>
      requiredHours > workedHours ? requiredHours - workedHours : 0;
}

/// Bir rol grubunun ortalamaları.
class RoleAverage {
  const RoleAverage({
    required this.role,
    required this.people,
    required this.shifts,
    required this.weekendShifts,
    this.preWeekendShifts = 0,
    this.nationalHolidayShifts = 0,
    this.religiousHolidayShifts = 0,
    required this.everyOtherDayPairs,
    required this.workedHours,
    required this.overtimeHours,
  });

  final Role role;

  /// Ortalamaya giren kişi sayısı.
  final int people;
  final double shifts;
  final double weekendShifts;
  final double preWeekendShifts;
  final double nationalHolidayShifts;
  final double religiousHolidayShifts;
  final double everyOtherDayPairs;
  final double workedHours;
  final double overtimeHours;
}

/// Liste sonundaki özet tablo: kişi başı toplam nöbet, hafta sonu nöbeti,
/// gün aşırı çift sayısı, çalışılan / gereken saat, fazla mesai ve rol
/// grubu ortalamaları.
class RosterSummary {
  const RosterSummary({
    required this.people,
    required this.averages,
    required this.requiredHours,
  });

  /// Rol sırasıyla (önce hemşireler), her rolde Türkçe ada göre.
  final List<PersonSummary> people;

  /// Yalnızca özette kişisi olan roller.
  final Map<Role, RoleAverage> averages;

  /// Ayın herkes için aynı olan gereken saati.
  final double requiredHours;

  /// Özeti hesaplar. [people] içinde pasifler de olabilir: aktif kişiler
  /// nöbeti olmasa da, pasifler yalnızca bu ay nöbeti varsa listelenir.
  /// [people] içinde olmayan (silinmiş) kişilerin nöbetleri "Silinmiş kişi"
  /// adıyla ve atandığı rolle gösterilir.
  factory RosterSummary.build({
    required int year,
    required int month,
    required Map<int, DayAssignment> assignments,
    required Iterable<Person> people,
    required Iterable<Holiday> holidays,
    required RosterSettings settings,
    Set<Role>? onlyRoles,
    Map<String, List<int>> leaveDays = const {},
    Iterable<DayShift> dayShifts = const [],
  }) {
    final calc = WorkHoursCalculator(settings);
    final required = calc.requiredHours(year, month, holidays);
    final nationalDays = RosterGenerator.holidayDays(
      year,
      month,
      holidays,
      religious: false,
    );
    final religiousDays = RosterGenerator.holidayDays(
      year,
      month,
      holidays,
      religious: true,
    );
    final weekend = RosterGenerator.weekendDays(
      year,
      month,
      holidays,
      settings,
    );

    final preWeekend = RosterGenerator.preWeekendDays(
      year,
      month,
      holidays,
      settings,
    );

    final worked = <String, Set<int>>{};
    final assignedRole = <String, Role>{};
    // 16B (hafif) vardiyadaki tekniker günleri; çalışılan saat farklı.
    final secondary = <String, Set<int>>{};
    final night = <String, Set<int>>{};
    final customDays = <String, Set<int>>{};
    final customHours = <String, double>{};
    final extraHours = <String, double>{};
    for (final a in assignments.values) {
      for (final id in a.nurseIds) {
        (worked[id] ??= {}).add(a.day);
        assignedRole[id] = Role.nurse;
      }
      if (a.techId case final id?) {
        (worked[id] ??= {}).add(a.day);
        assignedRole[id] = Role.radiologyTech;
      }
      for (final id in a.extraTechIds) {
        (worked[id] ??= {}).add(a.day);
        assignedRole[id] = Role.radiologyTech;
      }
      if (a.tech16bId case final id?) {
        (worked[id] ??= {}).add(a.day);
        assignedRole[id] = Role.radiologyTech;
        (secondary[id] ??= {}).add(a.day);
      }
      for (final id in a.shift16aIds) {
        if (a.is16a(id)) (night[id] ??= {}).add(a.day);
      }
      // Özel mesailer: koltuktaki 24 yerine kendi saati; ek olanlar
      // çalışılan saate eklenir. Tanımı silinmişse koltuktaki 24 sayılır.
      for (final id in a.customShifts.keys) {
        final code = a.customShiftOf(id);
        if (code == null || a.is16a(id)) continue;
        if (settings.customShift(code) case final def?) {
          (customDays[id] ??= {}).add(a.day);
          customHours[id] = (customHours[id] ?? 0) + def.hours;
        }
      }
      for (final id in a.extraShifts.keys) {
        if (a.extraShiftOf(id) case final code?) {
          if (settings.customShift(code) case final def?) {
            extraHours[id] = (extraHours[id] ?? 0) + def.hours;
          }
        }
      }
    }

    // Kişi → 7A gün sayısı ve saati.
    final dayCount = <String, int>{};
    final dayHours = <String, double>{};
    // Kişi → hastaneye geldiği günler (nöbet, 7A, ek mesai).
    final attended = <String, Set<int>>{
      for (final e in worked.entries) e.key: {...e.value},
    };
    for (final a in assignments.values) {
      for (final id in a.extraShifts.keys) {
        if (a.extraShiftOf(id) != null) (attended[id] ??= {}).add(a.day);
      }
    }
    for (final s in dayShifts) {
      (attended[s.personId] ??= {}).add(s.day);
      dayCount[s.personId] = (dayCount[s.personId] ?? 0) + 1;
      dayHours[s.personId] = (dayHours[s.personId] ?? 0) + s.hours;
    }

    final byId = {for (final p in people) p.id: p};
    final rows = <PersonSummary>[];
    bool roleAllowed(Role? role) =>
        onlyRoles == null || onlyRoles.contains(role);
    final included = {
      for (final p in people)
        if ((p.worksInMonth(year, month) || worked.containsKey(p.id)) &&
            roleAllowed(p.role))
          p.id,
      for (final id in worked.keys)
        if (roleAllowed(byId[id]?.role ?? assignedRole[id])) id,
    };
    for (final id in included) {
      final person = byId[id];
      final days = worked[id] ?? const <int>{};
      final light = secondary[id] ?? const <int>{};
      final nights = night[id] ?? const <int>{};
      final custom = customDays[id] ?? const <int>{};
      final full = days.length - light.length - nights.length - custom.length;
      // İzin günleri (yıllık + şua) kişinin gereken saatinden düşülür
      // (altına inmez).
      final leave = leaveDays[id] ?? const <int>[];
      final personRequired = leave.isEmpty
          ? required
          : (required - calc.leaveDeduction(year, month, holidays, leave))
                .clamp(0.0, required);
      final workedHours =
          calc.workedHours(full) +
          light.length * settings.secondaryTechShiftHours +
          nights.length * DayAssignment.shift16aHours +
          (customHours[id] ?? 0) +
          (extraHours[id] ?? 0) +
          (dayHours[id] ?? 0);
      final pay = ShiftPay.enabled(settings)
          ? ShiftPay.estimate(
              overtimeHours: workedHours > personRequired
                  ? workedHours - personRequired
                  : 0,
              holidayShiftHours:
                  (days.where(nationalDays.contains).length +
                      days.where(religiousDays.contains).length) *
                  settings.shiftHours.toDouble(),
              settings: settings,
            ).net
          : 0.0;
      rows.add(
        PersonSummary(
          personId: id,
          name: person?.name ?? 'Silinmiş kişi',
          role: person?.role ?? assignedRole[id]!,
          shifts: days.length,
          secondaryShifts: light.length,
          weekendShifts: days.where(weekend.contains).length,
          preWeekendShifts: days
              .where((d) => preWeekend.contains(d) && !light.contains(d))
              .length,
          nationalHolidayShifts: days.where(nationalDays.contains).length,
          religiousHolidayShifts: days.where(religiousDays.contains).length,
          everyOtherDayPairs: RosterGenerator.everyOtherDayPairs(days),
          everyOtherDayChains: EveryOtherDayChains.of(days),
          consecutivePairs: FatigueScore.consecutivePairs(days),
          consecutiveWeekends: FatigueScore.consecutiveWeekends(
            days,
            FatigueScore.weekendBlocks(year, month),
          ),
          // 24 vardiyaları tam saat, 16B vardiyaları kısa saat, 16A'lar
          // 16 saat sayılır. 7A günleri o günün mesai saati kadar
          // eklenir.
          workedHours: workedHours.toDouble(),
          estimatedPay: pay,
          requiredHours: personRequired,
          dayShifts: dayCount[id] ?? 0,
          isChargeNurse: person?.isChargeNurse ?? false,
          attendedDays: attended[id]?.length ?? 0,
          longGaps: ShiftGaps.longCount(
            days,
            absent: {...leave, ...?person?.inactiveDaysIn(year, month)},
          ),
        ),
      );
    }
    rows.sort((a, b) {
      final r = a.role.index.compareTo(b.role.index);
      return r != 0 ? r : compareTurkish(a.name, b.name);
    });

    double mean(Iterable<num> values) =>
        values.fold<double>(0, (s, v) => s + v) / values.length;

    final averages = <Role, RoleAverage>{};
    for (final role in Role.values) {
      // Sorumlu hemşire nöbet dengesine girmediği için ortalamaya da girmez.
      final group = rows
          .where((r) => r.role == role && !r.isChargeNurse)
          .toList();
      if (group.isEmpty) continue;
      averages[role] = RoleAverage(
        role: role,
        people: group.length,
        shifts: mean(group.map((r) => r.shifts)),
        weekendShifts: mean(group.map((r) => r.weekendShifts)),
        preWeekendShifts: mean(group.map((r) => r.preWeekendShifts)),
        nationalHolidayShifts: mean(group.map((r) => r.nationalHolidayShifts)),
        religiousHolidayShifts: mean(
          group.map((r) => r.religiousHolidayShifts),
        ),
        everyOtherDayPairs: mean(group.map((r) => r.everyOtherDayPairs)),
        workedHours: mean(group.map((r) => r.workedHours)),
        overtimeHours: mean(group.map((r) => r.overtimeHours)),
      );
    }

    return RosterSummary(
      people: rows,
      averages: averages,
      requiredHours: required,
    );
  }
}
