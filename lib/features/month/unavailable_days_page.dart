import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../models/models.dart';
import '../../data/providers.dart';
import '../../logic/leave_balance.dart';
import '../../logic/leave_impact.dart';
import '../../logic/leave_overlap.dart';
import '../../logic/unavailable_limit.dart';
import 'unavailable_limit_provider.dart';
import '../people/leave_limits.dart';
import '../people/leave_map_page.dart';
import '../people/people_controller.dart';
import '../roster/what_if_page.dart';
import 'sick_shift_action.dart';
import '../holidays/holidays_controller.dart';
import '../people/leave_balance_provider.dart';
import '../../shared/widgets/month_selector.dart';
import 'month_plan_controller.dart';
import '../../shared/app_colors.dart';

/// Bir kişinin seçili aydaki istenmeyen günlerini ve izinlerini düzenleme
/// ekranı. Sekmeler: istenmeyen günler, (sorumlu hemşirede) nöbet günleri,
/// yıllık izin, şua izni.
class UnavailableDaysPage extends ConsumerStatefulWidget {
  const UnavailableDaysPage({super.key, required this.person});

  final Person person;

  @override
  ConsumerState<UnavailableDaysPage> createState() =>
      _UnavailableDaysPageState();
}

/// Sekme: istenmeyen günler, sorumlu hemşirenin nöbet günleri ya da bir
/// izin türü.
sealed class _Tab {
  const _Tab();
}

class _UnavailableTab extends _Tab {
  const _UnavailableTab();
}

class _RequestedTab extends _Tab {
  const _RequestedTab();
}

class _PreferredTab extends _Tab {
  const _PreferredTab();
}

class _LeaveTab extends _Tab {
  const _LeaveTab(this.type);
  final LeaveType type;
}

class _UnavailableDaysPageState extends ConsumerState<UnavailableDaysPage>
    with SingleTickerProviderStateMixin {
  Person get person => widget.person;

  /// Nöbet günleri sekmesi yalnızca sorumlu hemşirede görünür.
  late final List<_Tab> _tabList = [
    const _UnavailableTab(),
    if (person.isChargeNurse && person.role == Role.nurse)
      const _RequestedTab()
    else
      const _PreferredTab(),
    for (final type in LeaveType.values) _LeaveTab(type),
  ];

  late final TabController _tabs = TabController(
    length: _tabList.length,
    vsync: this,
  )..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(monthPlanProvider);
    final controller = ref.read(monthPlanProvider.notifier);

    // Aktif sekmedeki verinin varlığı ve "Temizle" eylemi.
    final (hasData, onClear) = switch (_tabList[_tabs.index]) {
      _UnavailableTab() => (
        plan.unavailableDaysOf(person.id).isNotEmpty,
        () => controller.clearUnavailable(person.id),
      ),
      _RequestedTab() => (
        plan.requestedShiftsOf(person.id).isNotEmpty,
        () => controller.clearRequestedShifts(person.id),
      ),
      _PreferredTab() => (
        plan.preferredDaysOf(person.id).isNotEmpty,
        () => controller.clearPreferred(person.id),
      ),
      _LeaveTab(:final type) => (
        plan.leaveOf(person.id, type).isNotEmpty,
        () => controller.clearLeave(person.id, type),
      ),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(person.name),
        actions: [
          if (hasData && !plan.isLocked)
            TextButton(onPressed: onClear, child: const Text('Temizle')),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            for (final tab in _tabList)
              Tab(
                text: switch (tab) {
                  _UnavailableTab() => 'İstenmeyen günler',
                  _RequestedTab() => 'Nöbet günleri',
                  _PreferredTab() => 'Tercih',
                  _LeaveTab(:final type) => type.label,
                },
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Kişinin takviminde aylar arasında gezinme; Ay Planı'nın seçili
          // ayı da değişir.
          MonthSelector(
            month: DateTime(plan.year, plan.month),
            onChanged: ref.read(planMonthProvider.notifier).select,
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                for (final tab in _tabList)
                  switch (tab) {
                    _UnavailableTab() => _CalendarEditor(person: person),
                    _RequestedTab() => _CalendarEditor(
                      person: person,
                      requested: true,
                    ),
                    _PreferredTab() => _CalendarEditor(
                      person: person,
                      preferred: true,
                    ),
                    _LeaveTab(:final type) => _LeaveEditor(
                      person: person,
                      type: type,
                    ),
                  },
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// İstenmeyen gün sınırı aşılacakken sorar; "Yine de ekle" ise true.
Future<bool> _confirmOverLimit(
  BuildContext context,
  int count,
  int limit,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('unavailable-limit'),
      icon: const Icon(Icons.rule),
      title: const Text('İstenmeyen gün sınırı'),
      content: Text(
        'Bu ay zaten $count istenmeyen gün var; kişi başı sınır $limit. '
        'Herkesin isteği eşit ağırlıkta olsun diye sınır konmuştu. '
        'Yine de eklensin mi?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Yine de ekle'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Takvimden tek tek gün seçme sekmesi. [requested] ise sorumlu hemşirenin
/// nöbet tutacağı günler; değilse istenmeyen günler (+ fazla mesai).
class _CalendarEditor extends ConsumerWidget {
  const _CalendarEditor({
    required this.person,
    this.requested = false,
    this.preferred = false,
  });

  final Person person;
  final bool requested;

  /// Tercih edilen günler (yumuşak istek).
  final bool preferred;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(monthPlanProvider);
    final controller = ref.read(monthPlanProvider.notifier);
    final selected =
        (requested
                ? plan.requestedShiftsOf(person.id)
                : preferred
                ? plan.preferredDaysOf(person.id)
                : plan.unavailableDaysOf(person.id))
            .toSet();
    final holidays = {
      for (final h in ref.watch(holidaysProvider))
        if (h.date.year == plan.year && h.date.month == plan.month)
          h.date.day: h,
    };
    final firstDay = DateTime(plan.year, plan.month);
    final lastDay = DateTime(plan.year, plan.month, plan.daysInMonth);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final limit = ref.watch(unavailableLimitProvider);
    final mark = requested
        ? scheme.primary
        : preferred
        ? scheme.tertiary
        : scheme.error;
    final onMark = requested
        ? scheme.onPrimary
        : preferred
        ? scheme.onTertiary
        : scheme.onError;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${DateFormat.yMMMM('tr_TR').format(firstDay)} · ${person.role.label}',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          plan.isLocked
              ? 'Bu ay kilitli; ${requested ? 'nöbet günleri' : 'istenmeyen günler'} '
                    'değiştirilemez.'
              : preferred
              ? 'Nöbet tutmayı tercih ettiği günlere dokunun. Kesin değildir: '
                    'liste oluşturulurken adaleti bozmadan mümkünse bu '
                    'günler verilir. Seçili: ${selected.length} gün'
              : requested
              ? 'Nöbet tutacağı günlere dokunun; liste oluşturulurken bu '
                    'günlere nöbet yazılır. Seçilmeyen günlerde 24 yazılmaz; '
                    'mesai günlerinde 7A çalışır. '
                    'Seçili: ${selected.length} gün'
              : 'Nöbet istemediği günlere dokunun. Seçili: '
                    '${UnavailableLimit.counter(selected.length, limit)} gün'
                    '${limit > 0 ? ' (kişi başı en fazla $limit)' : ''}',
          style: theme.textTheme.bodyMedium,
        ),
        if (!requested &&
            !preferred &&
            UnavailableLimit.exceeds(selected.length, limit)) ...[
          const SizedBox(height: 4),
          Text(
            'Sınır aşıldı: ${selected.length - limit} gün fazla.',
            key: const ValueKey('unavailable-over'),
            style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 8),
        TableCalendar<void>(
          locale: 'tr_TR',
          firstDay: firstDay,
          lastDay: lastDay,
          focusedDay: firstDay,
          startingDayOfWeek: StartingDayOfWeek.monday,
          availableGestures: AvailableGestures.none,
          headerVisible: false,
          calendarStyle: const CalendarStyle(outsideDaysVisible: false),
          selectedDayPredicate: (day) => selected.contains(day.day),
          onDaySelected: (day, _) async {
            if (plan.isLocked) return;
            if (requested) {
              controller.toggleRequestedShift(person.id, day.day);
            } else if (preferred) {
              controller.togglePreferred(person.id, day.day);
            } else {
              final adding = !selected.contains(day.day);
              if (adding &&
                  UnavailableLimit.wouldExceed(selected.length, limit) &&
                  !await _confirmOverLimit(context, selected.length, limit)) {
                return;
              }
              controller.toggleUnavailable(person.id, day.day);
            }
          },
          calendarBuilders: CalendarBuilders(
            prioritizedBuilder: (context, day, _) => _DayCell(
              day: day.day,
              background: selected.contains(day.day) ? mark : null,
              foreground: selected.contains(day.day) ? onMark : null,
              holiday: holidays[day.day],
              isWeekend:
                  day.weekday == DateTime.saturday ||
                  day.weekday == DateTime.sunday,
            ),
          ),
        ),
        const SizedBox(height: 16),
        _Legend(
          items: [
            (
              mark,
              requested
                  ? 'Nöbet tutacak'
                  : preferred
                  ? 'Tercih ediyor'
                  : 'İstemiyor',
            ),
          ],
        ),
        if (!requested && !preferred) ...[
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.more_time),
            title: const Text('Fazla mesai istiyor'),
            subtitle: const Text(
              'Nöbet sayısı diğerlerinden birkaç fazla olabilir.',
            ),
            value: plan.wantsOvertime(person.id),
            onChanged: plan.isLocked
                ? null
                : (v) => controller.setOvertime(person.id, v),
          ),
        ],
        _HolidayList(holidays: holidays.values),
      ],
    );
  }
}

/// İzin sekmesi (yıllık / şua): başlangıç–bitiş tarih aralığı ile izin girme.
class _LeaveEditor extends ConsumerStatefulWidget {
  const _LeaveEditor({required this.person, required this.type});

  final Person person;
  final LeaveType type;

  @override
  ConsumerState<_LeaveEditor> createState() => _LeaveEditorState();
}

class _LeaveEditorState extends ConsumerState<_LeaveEditor> {
  DateTime? _rangeStart;
  DateTime? _rangeEnd;

  Person get person => widget.person;
  LeaveType get type => widget.type;

  /// Seçilen aralığın bu aya düşen kısmı için izin etkisi; bu aya düşen gün
  /// yoksa null.
  LeaveImpactReport? _impact(MonthPlan plan, DateTime s, DateTime e) {
    final first = DateTime(plan.year, plan.month);
    final last = DateTime(plan.year, plan.month, plan.daysInMonth);
    final from = s.isBefore(first) ? first : s;
    final to = e.isAfter(last) ? last : e;
    if (to.isBefore(from)) return null;
    final people = ref.read(peopleProvider);
    final holidays = ref.read(holidaysProvider);
    final after = plan.withLeave(person.id, type, {
      ...plan.leaveOf(person.id, type),
      for (var d = from.day; d <= to.day; d++) d,
    });
    return LeaveImpact.assess(
      year: plan.year,
      month: plan.month,
      people: people,
      personId: person.id,
      blockedBefore: ref.read(effectiveBlockedDaysProvider),
      blockedAfter: computeEffectiveBlockedDays(
        after,
        holidays,
        repository: ref.read(monthPlanRepositoryProvider),
        people: people,
      ),
      settings: ref.read(effectiveSettingsProvider),
      requestedShifts: plan.requestedShifts,
      assignments: plan.assignments,
    );
  }

  /// Seçilen aralıkta (ay sınırını aşsa da) aynı roldeki başkalarının
  /// izinleriyle çakışma.
  LeaveClashReport _clashes(MonthPlan plan, DateTime s, DateTime e) {
    final plans = [
      for (final p in ref.read(monthPlanRepositoryProvider).getAll())
        if (p.year != plan.year || p.month != plan.month) p,
      plan,
    ];
    return LeaveOverlap.clashes(
      personId: person.id,
      start: s,
      end: e,
      plans: plans,
      people: ref.read(peopleProvider),
      limit: ref.read(leaveLimitsProvider)[person.role] ?? 0,
    );
  }

  /// Seçilen aralığın bu aya düşen günlerinden kişinin listede nöbeti
  /// olanlar.
  List<int> _shiftDaysIn(MonthPlan plan, DateTime s, DateTime e) {
    if (!plan.hasRoster) return const [];
    return [
      for (var d = 1; d <= plan.daysInMonth; d++)
        if (!DateTime(plan.year, plan.month, d).isBefore(s) &&
            !DateTime(plan.year, plan.month, d).isAfter(e) &&
            (plan.assignments[d]?.includes(person.id) ?? false))
          d,
    ];
  }

  /// Raporlu günlerdeki nöbetler: ayardaki tercihe göre boş bırakılır,
  /// "Ya şöyle olursa" ile dağıtılır ya da ("Sor") seçtirilir.
  Future<void> _handleSickShifts(List<int> days) async {
    final plan = ref.read(monthPlanProvider);
    final dates = days.map((d) => '$d').join(', ');
    final when =
        '$dates ${DateFormat.MMMM('tr_TR').format(DateTime(plan.year, plan.month))}';
    var action = ref.read(sickShiftActionProvider);
    if (action == SickShiftAction.ask) {
      final picked = await showDialog<SickShiftAction>(
        context: context,
        builder: (context) => SimpleDialog(
          key: const ValueKey('sick-shifts'),
          title: Text(
            'Raporlu günlerde ${person.name} için ${days.length} nöbet '
            'var ($when). Ne yapalım?',
          ),
          children: [
            SimpleDialogOption(
              key: const ValueKey('sick-vacate'),
              onPressed: () =>
                  Navigator.of(context).pop(SickShiftAction.vacate),
              child: const ListTile(
                leading: Icon(Icons.event_busy_outlined),
                title: Text('Boş bırak, ben yerleştiririm'),
                subtitle: Text(
                  'Koltuklar boş kalır; listede boş koltuğa dokunup '
                  'yerleştirirsin.',
                ),
              ),
            ),
            SimpleDialogOption(
              key: const ValueKey('sick-redistribute'),
              onPressed: () =>
                  Navigator.of(context).pop(SickShiftAction.redistribute),
              child: const ListTile(
                leading: Icon(Icons.auto_fix_high_outlined),
                title: Text('Otomatik dağıt'),
                subtitle: Text(
                  'En az değişiklikle başkalarına yazılır; önce '
                  'gösterilir.',
                ),
              ),
            ),
            SimpleDialogOption(
              key: const ValueKey('sick-keep'),
              onPressed: () => Navigator.of(context).pop(),
              child: const ListTile(
                leading: Icon(Icons.do_not_disturb_on_outlined),
                title: Text('Listeye dokunma'),
                subtitle: Text('Nöbetler kalır, kural uyarısı çıkar.'),
              ),
            ),
          ],
        ),
      );
      if (picked == null || !mounted) return;
      action = picked;
    }
    switch (action) {
      case SickShiftAction.vacate:
        final n = await ref
            .read(monthPlanProvider.notifier)
            .vacateShifts(
              person.id,
              days,
              title: 'Rapor: ${person.name} nöbetleri boş bırakıldı',
            );
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                '$n nöbet boş bırakıldı ($when). Listede boş koltuklara '
                'dokunup yerleştirebilirsin.',
              ),
            ),
          );
      case SickShiftAction.redistribute:
        final message = await Navigator.of(context).push<String>(
          MaterialPageRoute(
            builder: (_) => WhatIfPage(
              personId: person.id,
              sick: true,
              start: days.first,
              end: days.last,
            ),
          ),
        );
        if (message != null && mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(message)));
        }
      case SickShiftAction.ask:
        break;
    }
  }

  /// Etkisi ve çakışmalar gösterilir; "Yine de ekle" denirse true.
  Future<bool> _confirmImpact(
    LeaveImpactReport? impact,
    LeaveClashReport clash,
  ) async {
    final problem = impact?.verdict == LeaveVerdict.problem || clash.overLimit;
    final impactLines = impact == null || impact.verdict == LeaveVerdict.ok
        ? const <String>[]
        : impact.lines;
    final scheme = Theme.of(context).colorScheme;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('leave-impact'),
        icon: Icon(
          problem ? Icons.error_outline : Icons.info_outline,
          color: problem ? scheme.error : scheme.primary,
        ),
        title: Text(
          clash.overLimit
              ? 'İzin sınırı aşılıyor'
              : problem
              ? 'Bu izin listeyi zorlar'
              : impactLines.isEmpty
              ? 'İzin çakışıyor'
              : 'İzinden önce bakın',
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${person.name} · ${type.label}'),
              const SizedBox(height: 8),
              if (!clash.isEmpty) ...[
                Text(
                  'Çakışan izinler',
                  key: const ValueKey('leave-clash'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                for (final l in clash.lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• $l',
                      style: l.startsWith('Sınır')
                          ? TextStyle(color: scheme.error)
                          : null,
                    ),
                  ),
                if (impactLines.isNotEmpty) const SizedBox(height: 8),
              ],
              if (impactLines.isNotEmpty && !clash.isEmpty)
                Text(
                  'Listeye etkisi',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              for (final l in impactLines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• $l'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Yine de ekle'),
          ),
        ],
      ),
    );
    return go ?? false;
  }

  /// Sıralı gün listesini bitişik aralıklara ayırır: [1,2,3,7] → [(1,3),(7,7)].
  List<(int, int)> _ranges(List<int> days) {
    if (days.isEmpty) return const [];
    final sorted = [...days]..sort();
    final out = <(int, int)>[];
    var start = sorted.first;
    var prev = sorted.first;
    for (final d in sorted.skip(1)) {
      if (d == prev + 1) {
        prev = d;
      } else {
        out.add((start, prev));
        start = d;
        prev = d;
      }
    }
    out.add((start, prev));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(monthPlanProvider);
    final controller = ref.read(monthPlanProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final days = plan.leaveOf(person.id, type).toSet();
    final holidays = {
      for (final h in ref.watch(holidaysProvider))
        if (h.date.year == plan.year && h.date.month == plan.month)
          h.date.day: h,
    };
    final firstDay = DateTime(plan.year, plan.month);
    final lastDay = DateTime(plan.year, plan.month, plan.daysInMonth);
    final monthName = DateFormat.MMMM('tr_TR').format(firstDay);
    final locked = plan.isLocked;
    final start = _rangeStart;
    final canAdd = !locked && start != null;
    final dayMonth = DateFormat('d MMMM', 'tr_TR');
    // Aynı roldeki başkalarının bu ayki izinleri: gün → izinli sayısı.
    final othersOnLeave = {
      for (final e in LeaveOverlap.byDay(
        plans: [plan],
        from: firstDay,
        to: lastDay,
        people: [
          for (final p in ref.watch(peopleProvider))
            if (p.role == person.role && p.id != person.id) p,
        ],
      ).entries)
        e.key.day: e.value.length,
    };

    String rangeText(int a, int b) =>
        a == b ? '$a $monthName' : '$a–$b $monthName';

    String selectionText(DateTime a, DateTime b) {
      if (isSameDay(a, b)) return dayMonth.format(a);
      if (a.year == b.year && a.month == b.month) {
        return '${a.day}–${dayMonth.format(b)}';
      }
      return '${dayMonth.format(a)} – ${dayMonth.format(b)}';
    }

    Future<void> add() async {
      final s = start!;
      final e = _rangeEnd ?? s;
      // Rapor onaya bağlı değil: etki sorulmaz; nöbetleri ayrıca sorulur.
      final impact = type == LeaveType.sick ? null : _impact(plan, s, e);
      final sickShifts = type == LeaveType.sick
          ? _shiftDaysIn(plan, s, e)
          : const <int>[];
      final clash = type == LeaveType.sick ? null : _clashes(plan, s, e);
      final ask =
          (impact != null && impact.verdict != LeaveVerdict.ok) ||
          (clash != null && !clash.isEmpty);
      if (ask && !await _confirmImpact(impact, clash!)) return;
      final skipped = await controller.addLeaveDates(person.id, type, s, e);
      if (!context.mounted) return;
      setState(() {
        _rangeStart = null;
        _rangeEnd = null;
      });
      final monthYear = DateFormat.yMMMM('tr_TR');
      final multi = s.year != e.year || s.month != e.month;
      final message = skipped.isNotEmpty
          ? '${skipped.map(monthYear.format).join(', ')} kilitli olduğu için '
                'o aya izin yazılamadı.'
          : multi
          ? '${type.label} eklendi: ${selectionText(s, e)}. Diğer ayın günleri '
                'o ayın planına yazıldı.'
          : impact != null && impact.verdict == LeaveVerdict.ok
          ? '${type.label} eklendi. Sorun yok'
                '${impact.extraShifts >= 0.1 ? '; diğerlerine kişi başı ~${impact.extraPerPerson.toStringAsFixed(1).replaceAll('.', ',')} nöbet daha düşer.' : '.'}'
          : null;
      if (message != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
      if (sickShifts.isNotEmpty &&
          !skipped.any((m) => m.year == plan.year && m.month == plan.month)) {
        await _handleSickShifts(sickShifts);
      }
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${DateFormat.yMMMM('tr_TR').format(firstDay)} · ${person.role.label}',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          locked
              ? 'Bu ay kilitli; ${type.label.toLowerCase()} değiştirilemez.'
              : 'Başlangıç ve bitiş gününü seçin, sonra "İzin ekle"ye dokunun. '
                    'İzin sonraki aya taşıyorsa başlangıcı seçip yukarıdan '
                    'sonraki aya geçin ve bitişi orada seçin. '
                    'İzin günlerinde nöbet verilmez ve gereken saatten düşülür. '
                    '${type == LeaveType.annual && ref.watch(leaveBalancesProvider(plan.year))[person.id] != null ? '${plan.year} yıllık izni: ${LeaveBalances.label(ref.watch(leaveBalancesProvider(plan.year))[person.id]!)} (iş günü). ' : ''}'
                    '${switch (type) {
                      LeaveType.annual => 'İzinden önceki son nöbet, izinden önceki son iş '
                          'gününden bir önceki gündür (izin Pazartesi '
                          'başlıyorsa Perşembe). İzinden sonra ilk iş günü '
                          'nöbete girebilir.',
                      LeaveType.radiation => 'İzin başlangıcından önceki iki gün nöbet '
                          'tutulmaz. İzinden sonra ilk iş günü nöbete '
                          'girebilir (izin Cuma bitiyorsa Pazartesi).',
                      LeaveType.sick => 'Kişi raporun bittiği günden sonra nöbete girebilir.',
                    }}',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        TableCalendar<void>(
          locale: 'tr_TR',
          firstDay: firstDay,
          lastDay: lastDay,
          focusedDay: firstDay,
          startingDayOfWeek: StartingDayOfWeek.monday,
          availableGestures: AvailableGestures.none,
          headerVisible: false,
          // Aralık elle tutulur; başlangıç önceki ayda kalabilir.
          rangeSelectionMode: RangeSelectionMode.toggledOff,
          rangeStartDay: _rangeStart,
          rangeEndDay: _rangeEnd,
          calendarStyle: CalendarStyle(
            outsideDaysVisible: false,
            rangeHighlightColor: scheme.leaveBackground(type),
            withinRangeTextStyle: TextStyle(color: scheme.onSurface),
            rangeStartDecoration: BoxDecoration(
              color: scheme.leaveInk(type),
              shape: BoxShape.circle,
            ),
            rangeEndDecoration: BoxDecoration(
              color: scheme.leaveInk(type),
              shape: BoxShape.circle,
            ),
          ),
          onDaySelected: locked
              ? null
              : (day, _) => setState(() {
                  final d = DateTime(day.year, day.month, day.day);
                  final s = _rangeStart;
                  if (s == null || _rangeEnd != null) {
                    _rangeStart = d;
                    _rangeEnd = null;
                  } else if (d.isBefore(s)) {
                    _rangeStart = d;
                    _rangeEnd = s;
                  } else {
                    _rangeEnd = d;
                  }
                }),
          calendarBuilders: CalendarBuilders(
            // Aynı roldeki başkalarının izinli olduğu günlerde sayı rozeti.
            markerBuilder: (context, day, _) {
              final n = othersOnLeave[day.day];
              if (n == null) return null;
              return Positioned(
                right: 2,
                top: 2,
                child: Container(
                  key: ValueKey('others-leave-${day.day}'),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: scheme.tertiary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$n',
                    style: TextStyle(
                      color: scheme.onTertiary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              );
            },
            // Kayıtlı izin günleri her zaman izin renginde; seçim aralığı
            // yalnızca henüz kaydedilmemiş günlerde görünür.
            prioritizedBuilder: (context, day, _) => days.contains(day.day)
                ? _DayCell(
                    day: day.day,
                    background: scheme.leaveInk(type),
                    foreground: Colors.white,
                    holiday: holidays[day.day],
                    isWeekend:
                        day.weekday == DateTime.saturday ||
                        day.weekday == DateTime.sunday,
                  )
                : null,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                start == null
                    ? 'Aralık seçilmedi'
                    : _rangeEnd == null
                    ? 'Başlangıç: ${dayMonth.format(start)} · bitişi seçin'
                    : 'Seçilen: ${selectionText(start, _rangeEnd!)}',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            FilledButton.icon(
              onPressed: canAdd ? add : null,
              icon: const Icon(Icons.add),
              label: const Text('İzin ekle'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _Legend(
          items: [
            (scheme.leaveInk(type), type.label),
            if (othersOnLeave.isNotEmpty)
              (
                scheme.tertiary,
                'Rozet: o gün izinli diğer '
                    '${person.role == Role.nurse ? 'hemşireler' : 'teknikerler'}',
              ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('open-leave-map'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    LeaveMapPage(year: plan.year, role: person.role),
              ),
            ),
            icon: const Icon(Icons.grid_view_outlined),
            label: const Text('İzin haritası'),
          ),
        ),
        if (days.isNotEmpty) ...[
          const Divider(height: 32),
          Text(
            '${type.label} günleri (${days.length} gün)',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (a, b) in _ranges(days.toList()))
                Chip(
                  label: Text(rangeText(a, b)),
                  onDeleted: locked
                      ? null
                      : () =>
                            controller.removeLeaveRange(person.id, type, a, b),
                ),
            ],
          ),
        ],
        _HolidayList(holidays: holidays.values),
      ],
    );
  }
}

class _HolidayList extends StatelessWidget {
  const _HolidayList({required this.holidays});

  final Iterable<Holiday> holidays;

  @override
  Widget build(BuildContext context) {
    if (holidays.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        for (final h in holidays)
          Text(
            '${h.date.day} ${DateFormat.MMMM('tr_TR').format(h.date)}: '
            '${h.name}${h.isHalfDay ? ' (yarım gün)' : ''}',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.background,
    required this.foreground,
    required this.holiday,
    required this.isWeekend,
  });

  final int day;
  final Color? background;
  final Color? foreground;
  final Holiday? holiday;
  final bool isWeekend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = background != null;
    final bg =
        background ??
        (holiday != null
            ? scheme.holidayTint
            : isWeekend
            ? scheme.weekendTint
            : null);
    return Container(
      margin: const EdgeInsets.all(4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        // Tatil olan seçili gün de tatil olduğu anlaşılsın.
        border: holiday != null && selected
            ? Border.all(color: const Color(0xFFE0A030), width: 2)
            : null,
      ),
      child: Text(
        '$day',
        style: TextStyle(
          color: foreground ?? (selected ? Colors.white : null),
          fontWeight: selected ? FontWeight.bold : null,
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.items});

  /// Ekrana özel ilk öğeler; sonrasına tatil ve hafta sonu eklenir.
  final List<(Color, String)> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(child: Text(label)),
      ],
    );
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        for (final (color, label) in items) item(color, label),
        item(scheme.holidayTint, 'Resmi tatil'),
        item(scheme.weekendTint, 'Hafta sonu'),
      ],
    );
  }
}
