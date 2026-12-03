import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/providers.dart';
import '../../logic/leave_overlap.dart';
import '../../logic/turkish_dates.dart';
import '../../models/models.dart';
import '../../shared/app_colors.dart';
import '../../shared/person_colors.dart';
import '../holidays/holidays_controller.dart';
import '../month/month_plan_controller.dart';
import 'leave_limits.dart';
import 'people_controller.dart';

/// İzin haritası: yılın her günü kaç kişinin izinli olduğu renkle (yıllık
/// izin, şua, rapor). Rol süzülür; sınırı aşan gün kırmızı. Güne dokununca
/// izinliler listelenir.
class LeaveMapPage extends ConsumerStatefulWidget {
  const LeaveMapPage({super.key, required this.year, this.role});

  final int year;

  /// Başta seçili rol; null = herkes.
  final Role? role;

  @override
  ConsumerState<LeaveMapPage> createState() => _LeaveMapPageState();
}

class _LeaveMapPageState extends ConsumerState<LeaveMapPage> {
  late int _year = widget.year;
  late Role? _role = widget.role;

  @override
  Widget build(BuildContext context) {
    ref.watch(monthPlanProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final people = ref.watch(peopleProvider);
    final byId = {for (final p in people) p.id: p};
    final limits = ref.watch(leaveLimitsProvider);
    final roles = {for (final p in people) p.role};
    final role = roles.length > 1 ? _role : null;
    final selected = [
      for (final p in people)
        if (role == null || p.role == role) p,
    ];
    final map = LeaveOverlap.forYear(
      year: _year,
      plans: ref.watch(monthPlanRepositoryProvider).getAll(),
      people: selected,
    );
    final holidays = {
      for (final h in ref.watch(holidaysProvider))
        if (h.date.year == _year && !h.isHalfDay)
          DateTime(h.date.year, h.date.month, h.date.day),
    };

    bool over(List<LeaveEntry> entries) {
      for (final r in Role.values) {
        final limit = limits[r] ?? 0;
        if (limit <= 0) continue;
        final n = entries.where((e) => byId[e.personId]?.role == r).length;
        if (n > limit) return true;
      }
      return false;
    }

    final overDays = [
      for (final e in map.entries)
        if (over(e.value)) e.key,
    ]..sort();
    final busiest = LeaveOverlap.busiest(map);
    final limitText = [
      for (final r in Role.values)
        if ((limits[r] ?? 0) > 0 && (role == null || role == r))
          '${r.pluralLabel.toLowerCase()} en fazla ${limits[r]}',
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('İzin haritası'),
        actions: [
          IconButton(
            key: const ValueKey('leave-map-prev'),
            tooltip: 'Önceki yıl',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => setState(() => _year--),
          ),
          Center(
            child: Text(
              '$_year',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.appBarTheme.foregroundColor,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('leave-map-next'),
            tooltip: 'Sonraki yıl',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => setState(() => _year++),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (roles.length > 1) ...[
            SegmentedButton<Role?>(
              key: const ValueKey('leave-map-role'),
              segments: [
                const ButtonSegment(value: null, label: Text('Herkes')),
                for (final r in Role.values)
                  ButtonSegment(
                    value: r,
                    label: Text(r == Role.nurse ? 'Hemşireler' : 'Teknikerler'),
                  ),
              ],
              selected: {role},
              onSelectionChanged: (v) => setState(() => _role = v.single),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            map.isEmpty
                ? '$_year yılında girilmiş izin yok.'
                : '$_year yılında ${map.length} günde izinli var'
                      '${busiest.isEmpty ? '' : '; en kalabalık gün ${busiest.first.value.length} kişi'}.'
                      '${limitText.isEmpty ? ' Aynı gün izin sınırı yok (Ayarlar > Nöbet kuralları).' : ' Sınır: ${limitText.join(', ')}.'}',
            style: theme.textTheme.bodyMedium,
          ),
          if (overDays.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Sınırı aşan günler: ${LeaveOverlap.daysText(overDays)}.',
              key: const ValueKey('leave-map-over'),
              style: TextStyle(color: scheme.error),
            ),
          ],
          const SizedBox(height: 12),
          _MapLegend(),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth >= 720
                  ? 3
                  : c.maxWidth >= 300
                  ? 2
                  : 1;
              const gap = 12.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var m = 1; m <= 12; m++)
                    SizedBox(
                      width: w,
                      child: _MiniMonth(
                        year: _year,
                        month: m,
                        map: map,
                        holidays: holidays,
                        isOver: over,
                        onTap: (d) => _showDay(d, map[d] ?? const [], byId),
                      ),
                    ),
                ],
              );
            },
          ),
          if (busiest.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('En kalabalık günler', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final e in busiest)
              ListTile(
                key: ValueKey('leave-busy-${e.key.month}-${e.key.day}'),
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: over(e.value)
                      ? scheme.error
                      : scheme.primary,
                  foregroundColor: Colors.white,
                  child: Text('${e.value.length}'),
                ),
                title: Text(DateFormat('d MMMM EEEE', 'tr_TR').format(e.key)),
                subtitle: Text(
                  e.value
                      .map((x) => byId[x.personId]?.name ?? x.personId)
                      .join(', '),
                ),
                onTap: () => _showDay(e.key, e.value, byId),
              ),
          ],
        ],
      ),
    );
  }

  void _showDay(
    DateTime day,
    List<LeaveEntry> entries,
    Map<String, Person> byId,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        return SafeArea(
          child: ListView(
            key: const ValueKey('leave-day-sheet'),
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text(
                DateFormat('d MMMM y EEEE', 'tr_TR').format(day),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                const Text('Bu gün kimse izinli değil.')
              else
                for (final e in entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: byId[e.personId] == null
                        ? const CircleAvatar(child: Icon(Icons.person))
                        : PersonAvatar.of(byId[e.personId]!),
                    title: Text(byId[e.personId]?.name ?? e.personId),
                    subtitle: Text(
                      '${byId[e.personId]?.role.label ?? ''} · ${e.type.label}',
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.leaveInk(e.type),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        e.type.shortLabel,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

/// İzinli sayısına göre gün rengi.
Color _heat(ColorScheme scheme, int n, bool over) {
  if (over) return scheme.error;
  return switch (n) {
    0 => Colors.transparent,
    1 => scheme.primary.withValues(alpha: 0.25),
    2 => scheme.primary.withValues(alpha: 0.55),
    _ => scheme.primary.withValues(alpha: 0.9),
  };
}

class _MapLegend extends StatelessWidget {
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
            border: Border.all(color: scheme.outlineVariant),
          ),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      children: [
        item(_heat(scheme, 1, false), '1 kişi'),
        item(_heat(scheme, 2, false), '2 kişi'),
        item(_heat(scheme, 3, false), '3+ kişi'),
        item(scheme.error, 'Sınır aşıldı'),
      ],
    );
  }
}

class _MiniMonth extends StatelessWidget {
  const _MiniMonth({
    required this.year,
    required this.month,
    required this.map,
    required this.holidays,
    required this.isOver,
    required this.onTap,
  });

  final int year;
  final int month;
  final Map<DateTime, List<LeaveEntry>> map;
  final Set<DateTime> holidays;
  final bool Function(List<LeaveEntry>) isOver;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final days = DateTime(year, month + 1, 0).day;
    final lead = DateTime(year, month).weekday - 1;
    final total = map.keys.where((d) => d.month == month).length;
    return Container(
      key: ValueKey('leave-month-$month'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  turkishMonthNames[month - 1],
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (total > 0)
                Text(
                  '$total gün',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final w in const ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'])
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          for (var row = 0; row * 7 < lead + days; row++)
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: () {
                        final d = row * 7 + col - lead + 1;
                        if (d < 1 || d > days) return const SizedBox();
                        final date = DateTime(year, month, d);
                        final entries = map[date] ?? const [];
                        final over = isOver(entries);
                        final bg = _heat(scheme, entries.length, over);
                        final strong = over || entries.length >= 2;
                        final off = col >= 5 || holidays.contains(date);
                        return InkWell(
                          key: ValueKey('leave-day-$month-$d'),
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => onTap(date),
                          child: Container(
                            margin: const EdgeInsets.all(1.5),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: FittedBox(
                              child: Text(
                                '$d',
                                style: TextStyle(
                                  fontSize: 12,
                                  // Hafta sonu ve tatil soluk yazıyla;
                                  // zemin yalnız izinli sayısını gösterir.
                                  color: strong
                                      ? Colors.white
                                      : holidays.contains(date) &&
                                            entries.isEmpty
                                      ? const Color(0xFFC08020)
                                      : off && entries.isEmpty
                                      ? scheme.onSurfaceVariant.withValues(
                                          alpha: 0.6,
                                        )
                                      : null,
                                  fontWeight: entries.isNotEmpty
                                      ? FontWeight.w700
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        );
                      }(),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
