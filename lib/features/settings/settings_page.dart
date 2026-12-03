import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/backup_service.dart';
import '../../data/providers.dart';
import '../../data/weekly_file_backup.dart';
import '../../logic/next_month_reminder.dart';
import '../../models/models.dart';
import '../month/recurring_requests_page.dart';
import '../month/sick_shift_action.dart';
import 'pair_rules_page.dart';
import '../people/leave_limits.dart';
import '../month/unavailable_limit_provider.dart';
import '../../shared/notification_service.dart';
import '../../shared/platform_services.dart';
import '../../shared/widgets/brand_widgets.dart';
import '../month/month_reminder_notifications.dart';
import '../people/people_controller.dart';
import 'auto_backups_page.dart';
import 'backup_actions.dart';
import 'custom_shift_dialog.dart';
import 'report_info.dart';
import 'shift_reminder_notifications.dart';

/// Ayarlar sekmesi: nöbet kuralları, mesai hesabı, tema ve yedekleme.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  static String _hours(num v) => NumberFormat('#,##0.#', 'tr_TR').format(v);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(rosterSettingsProvider);
    final controller = ref.read(rosterSettingsProvider.notifier);
    final themeMode = ref.watch(themeModeProvider);
    final reminderDay = ref.watch(monthReminderDayProvider);
    final reminderTime = ref.watch(monthReminderTimeProvider);
    final reminderInterval = ref.watch(monthReminderIntervalProvider);
    final selfId = ref.watch(selfPersonProvider);
    final selfName = ref
        .watch(peopleProvider)
        .where((p) => p.id == selfId)
        .firstOrNull
        ?.name;
    final shiftTime = ref.watch(shiftReminderTimeProvider);
    final reportInfo = ref.watch(reportInfoProvider);
    final reminderTimeLabel = NextMonthReminder.timeLabel(
      reminderTime.hour,
      reminderTime.minute,
    );
    void update(RosterSettings next) => controller.update(next);

    return Scaffold(
      appBar: const BrandHeader(
        title: 'Ayarlar',
        subtitle: 'Nöbet planının kuralları',
      ),
      body: ListView(
        padding: brandListPadding,
        children: [
          const PillHeader('Nöbet kuralları'),
          GroupCard(
            children: [
              _NumberSetting(
                title: 'Günlük hemşire sayısı',
                value: s.nursesPerDay,
                min: 1,
                max: 4,
                onChanged: (v) => update(s.copyWith(nursesPerDay: v.toInt())),
              ),
              _NumberSetting(
                title: 'Günlük radyoloji teknikeri sayısı',
                subtitle: s.techsPerDay >= 2
                    ? 'İki tekniker: biri 24, biri 16B. 24 çalışan ertesi gün '
                          'çalışamaz; 16B çalışabilir.'
                    : null,
                value: s.techsPerDay,
                min: 0,
                max: 2,
                onChanged: (v) => update(s.copyWith(techsPerDay: v.toInt())),
              ),
              if (s.techsPerDay >= 2)
                _NumberSetting(
                  title: '16B vardiyası çalışma saati',
                  value: s.secondaryTechShiftHours,
                  min: 1,
                  max: 24,
                  suffix: 'sa',
                  onChanged: (v) =>
                      update(s.copyWith(secondaryTechShiftHours: v.toInt())),
                ),
              SwitchListTile(
                title: const Text('Art arda gün yasağı'),
                subtitle: const Text(
                  'Aynı kişiye art arda iki gün nöbet verilmez.',
                ),
                value: s.forbidConsecutiveDays,
                onChanged: (v) => update(s.copyWith(forbidConsecutiveDays: v)),
              ),
              _NumberSetting(
                title: 'Gün aşırı zincir: en fazla',
                subtitle: s.maxEveryOtherDayChain == 2
                    ? '3-5 olur, 3-5-7 olmaz.'
                    : 'Gün aşırı art arda en fazla ${s.maxEveryOtherDayChain} '
                          'nöbet.',
                value: s.maxEveryOtherDayChain,
                min: 1,
                max: 6,
                suffix: 'nöbet',
                onChanged: (v) =>
                    update(s.copyWith(maxEveryOtherDayChain: v.toInt())),
              ),
              SwitchListTile(
                title: const Text('Fazla nöbet sınırı'),
                subtitle: Text(
                  s.maxExtraOverAverage == null
                      ? 'Kapalı.'
                      : 'Kişi, grup ortalamasından en fazla '
                            '${s.maxExtraOverAverage} fazla nöbet tutar.',
                ),
                value: s.maxExtraOverAverage != null,
                onChanged: (v) => update(
                  v
                      ? s.copyWith(maxExtraOverAverage: 2)
                      : s.copyWith(clearMaxExtraOverAverage: true),
                ),
              ),
              if (s.maxExtraOverAverage != null)
                _NumberSetting(
                  title: 'Ortalamanın üstünde en fazla',
                  value: s.maxExtraOverAverage!,
                  min: 0,
                  max: 5,
                  suffix: 'nöbet',
                  onChanged: (v) =>
                      update(s.copyWith(maxExtraOverAverage: v.toInt())),
                ),
              SwitchListTile(
                title: const Text('Resmi tatili hafta sonu say'),
                subtitle: const Text(
                  'Tam gün tatiller hafta sonu nöbeti olarak sayılır.',
                ),
                value: s.holidayCountsAsWeekend,
                onChanged: (v) => update(s.copyWith(holidayCountsAsWeekend: v)),
              ),
              ListTile(
                key: const ValueKey('pair-rules'),
                leading: const Icon(Icons.people_alt_outlined),
                title: const Text('Birlikte / ayrı kuralları'),
                subtitle: Text(
                  s.pairRules.isEmpty
                      ? 'Kural yok. Aynı gün olmasın / mümkünse aynı gün; '
                            'yeni başlayanın yanına kıdemli.'
                      : '${s.pairRules.length} kural',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PairRulesPage(),
                  ),
                ),
              ),
              ListTile(
                key: const ValueKey('recurring-requests'),
                leading: const Icon(Icons.event_repeat),
                title: const Text('Kalıcı istekler'),
                subtitle: const Text(
                  'Her ay tekrar eden istenmeyen günler (ör. her Çarşamba).',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const RecurringRequestsPage(),
                  ),
                ),
              ),
              _NumberSetting(
                title: 'Kişi başı en fazla istenmeyen gün',
                subtitle: ref.watch(unavailableLimitProvider) == 0
                    ? 'Sınır yok.'
                    : 'Bir ayda. Aşılınca uyarı çıkar; herkesin isteği eşit '
                          'ağırlıkta olur.',
                value: ref.watch(unavailableLimitProvider),
                min: 0,
                max: 31,
                format: (v) => v == 0 ? 'Yok' : '${v.toInt()}',
                onChanged: (v) =>
                    ref.read(unavailableLimitProvider.notifier).set(v.toInt()),
              ),
              for (final r in Role.values)
                _NumberSetting(
                  title: r == Role.nurse
                      ? 'Aynı gün en fazla izinli hemşire'
                      : 'Aynı gün en fazla izinli tekniker',
                  subtitle: (ref.watch(leaveLimitsProvider)[r] ?? 0) == 0
                      ? 'Sınır yok. İzin eklerken çakışan izinler yine '
                            'gösterilir.'
                      : 'Aşılırsa izin eklerken uyarı çıkar; izin '
                            'haritasında kırmızı.',
                  value: ref.watch(leaveLimitsProvider)[r] ?? 0,
                  min: 0,
                  max: 20,
                  format: (v) => v == 0 ? 'Yok' : '${v.toInt()}',
                  onChanged: (v) =>
                      ref.read(leaveLimitsProvider.notifier).set(r, v.toInt()),
                ),
              ListTile(
                key: const ValueKey('sick-action'),
                title: const Text('Rapor girilince nöbetleri'),
                subtitle: const Text(
                  'Raporlu günlerdeki nöbetler boş mu kalsın (elle '
                  'yerleştirirsin), başkalarına mı dağıtılsın, yoksa her '
                  'seferinde sorulsun mu?',
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SegmentedButton<SickShiftAction>(
                  segments: [
                    for (final a in SickShiftAction.values)
                      ButtonSegment(value: a, label: Text(a.label)),
                  ],
                  selected: {ref.watch(sickShiftActionProvider)},
                  onSelectionChanged: (v) =>
                      ref.read(sickShiftActionProvider.notifier).set(v.single),
                ),
              ),
            ],
          ),
          const PillHeader('Mesai hesabı'),
          GroupCard(
            children: [
              _NumberSetting(
                title: 'Nöbet süresi',
                value: s.shiftHours,
                min: 1,
                max: 24,
                suffix: 'sa',
                onChanged: (v) => update(s.copyWith(shiftHours: v.toInt())),
              ),
              _NumberSetting(
                title: 'Günlük çalışma saati',
                subtitle: 'Tatil olmayan her hafta içi gün için.',
                value: s.dailyRequiredHours,
                min: 0.5,
                max: 12,
                step: 0.5,
                suffix: 'sa',
                format: _hours,
                onChanged: (v) => update(s.copyWith(dailyRequiredHours: v)),
              ),
              SwitchListTile(
                title: const Text('Arifeyi yarım gün say'),
                subtitle: Text(
                  s.halfDayHolidayIsHalfWorkday
                      ? 'Arife günü ${_hours(s.halfDayRequiredHours)} saat sayılır.'
                      : 'Arife tam iş günü sayılır.',
                ),
                value: s.halfDayHolidayIsHalfWorkday,
                onChanged: (v) =>
                    update(s.copyWith(halfDayHolidayIsHalfWorkday: v)),
              ),
              if (s.halfDayHolidayIsHalfWorkday)
                _NumberSetting(
                  title: 'Arife günü çalışma saati',
                  value: s.halfDayRequiredHours,
                  min: 0,
                  max: 12,
                  step: 0.5,
                  suffix: 'sa',
                  format: _hours,
                  onChanged: (v) => update(s.copyWith(halfDayRequiredHours: v)),
                ),
              ListTile(
                leading: const Icon(Icons.restart_alt),
                title: const Text('Varsayılanlara dön'),
                onTap: () => controller.reset(),
              ),
            ],
          ),
          const PillHeader('Nöbet ücreti (tahmini)'),
          GroupCard(
            children: [
              ListTile(
                key: const ValueKey('pay-rate'),
                leading: const Icon(Icons.payments_outlined),
                title: const Text('Nöbet saat ücreti'),
                subtitle: const Text(
                  'Brüt, normal nöbet saati için (Temmuz–Aralık 2026 '
                  'lisans/önlisans: yaklaşık 156 ₺). Girilince listenin '
                  'özetinde ve karnede tahmini ücret görünür.',
                ),
                trailing: Text(
                  s.shiftHourlyRate > 0
                      ? '${NumberFormat('#,##0.00', 'tr_TR').format(s.shiftHourlyRate)} ₺'
                      : 'Girilmedi',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                onTap: () => _editPayRate(context, ref),
              ),
              SwitchListTile(
                title: const Text('Riskli birim'),
                subtitle: const Text(
                  'Yoğun bakım, acil gibi birimlerde ücret ×1,5.',
                ),
                value: s.riskyUnit,
                onChanged: (v) => update(s.copyWith(riskyUnit: v)),
              ),
              ListTile(
                key: const ValueKey('pay-cap'),
                leading: const Icon(Icons.timer_outlined),
                title: const Text('Aylık saat sınırı'),
                subtitle: const Text('Ayda en fazla ödenen fazla nöbet saati.'),
                trailing: Text(
                  s.payHourCap > 0 ? '${s.payHourCap} saat' : 'Sınır yok',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                onTap: () => _editPayCap(context, ref),
              ),
              const ListTile(
                dense: true,
                title: Text(
                  'Hesap: gereken saati aşan saatler ödenir (ayda en fazla '
                  'saat sınırı kadar); resmi tatil ve bayram nöbet saatleri ×1,25; '
                  'yalnız damga vergisi (binde 7,59) düşülür. Kurumun '
                  'bordrosu farklı olabilir; bu bir tahmindir.',
                ),
              ),
            ],
          ),
          const PillHeader('Özel mesailer'),
          GroupCard(
            children: [
              for (final c in s.customShifts)
                ListTile(
                  key: ValueKey('custom-shift-${c.code}'),
                  leading: CircleAvatar(
                    radius: 18,
                    child: Text(
                      c.code,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text(c.code),
                  subtitle: Text(c.description),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _editCustomShift(context, ref, c),
                ),
              ListTile(
                key: const ValueKey('custom-shift-add'),
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('Yeni mesai tanımla'),
                subtitle: const Text(
                  'Ad, başlangıç saati ve süre (ör. 19A, 13:00, 19 saat). '
                  'Listede hücreye dokununca seçilir.',
                ),
                onTap: () => _editCustomShift(context, ref, null),
              ),
            ],
          ),
          const PillHeader('Fazla mesai raporu'),
          GroupCard(
            children: [
              ListTile(
                key: const ValueKey('report-info'),
                leading: const Icon(Icons.badge_outlined),
                title: const Text('Kurum ve imza bilgileri'),
                subtitle: Text(
                  reportInfo.institution.isEmpty
                      ? 'Girilmedi. Raporun başlığında ve imza alanlarında '
                            'görünür.'
                      : [
                          reportInfo.institution,
                          if (reportInfo.unit.isNotEmpty) reportInfo.unit,
                        ].join(' · '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _editReportInfo(context, ref),
              ),
            ],
          ),
          const PillHeader('Görünüm'),
          GroupCard(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('Sistem'),
                      icon: Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Açık'),
                      icon: Icon(Icons.light_mode),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Koyu'),
                      icon: Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (v) =>
                      ref.read(themeModeProvider.notifier).set(v.single),
                ),
              ),
            ],
          ),
          const PillHeader('Bildirimler'),
          GroupCard(
            children: [
              SwitchListTile(
                key: const ValueKey('month-reminder-switch'),
                secondary: const Icon(Icons.notifications_active_outlined),
                title: const Text('Ay başı hatırlatması'),
                subtitle: Text(
                  'Her ayın ${NextMonthReminder.dayLabel(reminderDay)} saat '
                  '$reminderTimeLabel\'da, gelecek ayın listesi henüz oluşturulmadıysa '
                  'elektroşok sesiyle bildirim gelir.',
                ),
                isThreeLine: true,
                value: ref.watch(monthReminderEnabledProvider),
                onChanged: (v) =>
                    ref.read(monthReminderEnabledProvider.notifier).set(v),
              ),
              ListTile(
                key: const ValueKey('month-reminder-day'),
                leading: const Icon(Icons.event_outlined),
                title: const Text('Bildirim günü'),
                subtitle: Text(
                  'Her ayın ${NextMonthReminder.dayLabel(reminderDay)}. Ay '
                  'ekranındaki hatırlatma da bu günden itibaren çıkar.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickReminderDay(context, ref, reminderDay),
              ),
              ListTile(
                key: const ValueKey('month-reminder-time'),
                leading: const Icon(Icons.schedule),
                title: const Text('Bildirim saati'),
                subtitle: Text(reminderTimeLabel),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickReminderTime(context, ref, reminderTime),
              ),
              ListTile(
                key: const ValueKey('month-reminder-interval'),
                leading: const Icon(Icons.repeat),
                title: const Text('Tekrar aralığı'),
                subtitle: Text(
                  '${NextMonthReminder.intervalLabel(reminderInterval)}, '
                  '"Başladım" deyene ya da liste oluşturulana kadar.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    _pickReminderInterval(context, ref, reminderInterval),
              ),
              ListTile(
                key: const ValueKey('self-person'),
                leading: const Icon(Icons.person_pin_circle_outlined),
                title: const Text('Kendi nöbet hatırlatmam'),
                subtitle: Text(
                  selfName == null
                      ? 'Kapalı. Kim olduğunu seçersen nöbetlerinden önceki '
                            'akşam bildirim gelir.'
                      : '$selfName · nöbetten önceki gün '
                            '${NextMonthReminder.timeLabel(shiftTime.hour, shiftTime.minute)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickSelf(context, ref),
              ),
              if (selfName != null)
                ListTile(
                  key: const ValueKey('shift-reminder-time'),
                  leading: const Icon(Icons.alarm),
                  title: const Text('Nöbet hatırlatma saati'),
                  subtitle: Text(
                    'Önceki gün ${NextMonthReminder.timeLabel(shiftTime.hour, shiftTime.minute)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final picked = await _askTime(
                      context,
                      TimeOfDay(hour: shiftTime.hour, minute: shiftTime.minute),
                      'Nöbet hatırlatma saati',
                    );
                    if (picked != null) {
                      await ref
                          .read(shiftReminderTimeProvider.notifier)
                          .set(picked.hour, picked.minute);
                    }
                  },
                ),
              ListTile(
                leading: const Icon(Icons.volume_up_outlined),
                title: const Text('Bildirimi dene'),
                subtitle: const Text('Şimdi bir deneme bildirimi gelir.'),
                onTap: () => _testNotification(context, ref),
              ),
            ],
          ),
          const PillHeader('Yedekleme'),
          GroupCard(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Text(
                  'Veriler yalnızca bu telefonda saklanır. Telefon değişirse ya da '
                  'uygulama silinirse kaybolmasın diye düzenli yedek alın.',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.upload_file),
                title: const Text('Yedeği dışa aktar'),
                subtitle: Text(
                  'Tüm veriler tek bir JSON dosyası olarak.\n'
                  '${_lastBackupText(ref.watch(backupStatusProvider).lastBackup)}',
                ),
                isThreeLine: true,
                onTap: () => exportBackup(context, ref),
              ),
              ListTile(
                leading: const Icon(Icons.restore),
                title: const Text('Yedekten geri yükle'),
                subtitle: const Text('Mevcut verilerin üzerine yazar.'),
                onTap: () => _restore(context, ref),
              ),
              ListTile(
                leading: const Icon(Icons.history_toggle_off),
                title: const Text('Otomatik yedekler'),
                subtitle: const Text(
                  'Her değişiklikte telefona kendiliğinden alınır; yanlışlıkla '
                  'silinen ya da bozulan veriyi geri getirir.',
                ),
                isThreeLine: true,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AutoBackupsPage(),
                  ),
                ),
              ),
              ListTile(
                key: const ValueKey('weekly-backup'),
                leading: const Icon(Icons.folder_copy_outlined),
                title: const Text('Haftalık yedek dosyası'),
                subtitle: Text(
                  '${switch (ref.watch(weeklyBackupDateProvider).value) {
                    final d? => 'Son: ${DateFormat('d MMMM y', 'tr_TR').format(d)}. ',
                    null => 'Henüz yazılmadı. ',
                  }}'
                  'Haftada bir kendiliğinden yazılır: Dosyalar › iPhone\'umda '
                  '› Sabaha Kadar › Yedekler. Telefonun iCloud yedeğine de girer.',
                ),
                isThreeLine: true,
                trailing: TextButton(
                  onPressed: () async {
                    final wrote = await writeWeeklyBackupNow(ref);
                    if (context.mounted) {
                      _notify(
                        context,
                        wrote
                            ? 'Yedek dosyası yazıldı.'
                            : 'Yedeklenecek veri yok.',
                      );
                    }
                  },
                  child: const Text('Şimdi yaz'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _lastBackupText(DateTime? last) => last == null
      ? 'Henüz yedek alınmadı.'
      : 'Son yedek: ${DateFormat('d MMMM y', 'tr_TR').format(last)}';

  static Future<void> _pickReminderDay(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final day = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bildirim günü'),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var d = 1; d <= NextMonthReminder.maxDay; d++)
                ChoiceChip(
                  key: ValueKey('reminder-day-$d'),
                  label: SizedBox(
                    width: 24,
                    child: Text('$d', textAlign: TextAlign.center),
                  ),
                  showCheckmark: false,
                  selected: d == current,
                  onSelected: (_) => Navigator.of(context).pop(d),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Vazgeç'),
          ),
        ],
      ),
    );
    if (day != null) await ref.read(monthReminderDayProvider.notifier).set(day);
  }

  static Future<void> _pickReminderInterval(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final hours = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Tekrar aralığı'),
        children: [
          RadioGroup<int>(
            groupValue: current,
            onChanged: (v) => Navigator.of(context).pop(v),
            child: Column(
              children: [
                for (final h in NextMonthReminder.intervals)
                  RadioListTile<int>(
                    key: ValueKey('reminder-interval-$h'),
                    value: h,
                    title: Text(NextMonthReminder.intervalLabel(h)),
                    subtitle: h < 24
                        ? const Text('Gece 22:00\'den sonra susar.')
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (hours != null) {
      await ref.read(monthReminderIntervalProvider.notifier).set(hours);
    }
  }

  /// Raporun kurum, birim ve imza bilgilerini düzenler.
  static Future<void> _editReportInfo(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final info = await showDialog<ReportInfo>(
      context: context,
      builder: (_) => _ReportInfoDialog(ref.read(reportInfoProvider)),
    );
    if (info != null) await ref.read(reportInfoProvider.notifier).set(info);
  }

  /// 24 saat biçiminde saat seçici.
  static Future<TimeOfDay?> _askTime(
    BuildContext context,
    TimeOfDay initial,
    String help,
  ) => showTimePicker(
    context: context,
    initialTime: initial,
    helpText: help,
    cancelText: 'Vazgeç',
    confirmText: 'Tamam',
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );

  /// "Ben kimim?": nöbet hatırlatmasının kurulacağı kişi ya da kapalı.
  static Future<void> _pickSelf(BuildContext context, WidgetRef ref) async {
    final people = ref.read(peopleProvider).where((p) => p.isActive).toList();
    final current = ref.read(selfPersonProvider);
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Sen kimsin?'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(''),
            child: Text(
              'Kapalı',
              style: TextStyle(
                fontWeight: current == null ? FontWeight.w700 : null,
              ),
            ),
          ),
          for (final p in people)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(p.id),
              child: Text(
                p.name,
                style: TextStyle(
                  fontWeight: p.id == current ? FontWeight.w700 : null,
                ),
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await ref
        .read(selfPersonProvider.notifier)
        .set(picked.isEmpty ? null : picked);
  }

  static Future<void> _pickReminderTime(
    BuildContext context,
    WidgetRef ref,
    ({int hour, int minute}) current,
  ) async {
    final picked = await _askTime(
      context,
      TimeOfDay(hour: current.hour, minute: current.minute),
      'Bildirim saati',
    );
    if (picked != null) {
      await ref
          .read(monthReminderTimeProvider.notifier)
          .set(picked.hour, picked.minute);
    }
  }

  static Future<void> _testNotification(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final service = ref.read(notificationServiceProvider);
    try {
      final allowed = await service.requestPermission();
      if (!allowed) {
        if (context.mounted) {
          _notify(
            context,
            'Bildirim izni yok. Telefonun Ayarlar > Bildirimler > Sabaha Kadar '
            'bölümünden izin verin.',
          );
        }
        return;
      }
      await service.show(
        id: monthReminderFirstId - 1,
        title: 'Sabaha Kadar',
        body: 'Deneme: ay başı hatırlatması böyle gelecek.',
      );
    } catch (e) {
      if (context.mounted) _notify(context, 'Bildirim gönderilemedi: $e');
    }
  }

  static void _notify(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final bytes = await ref.read(platformServicesProvider).pickJsonFile();
    if (bytes == null || !context.mounted) return;

    final Map<String, dynamic> backup;
    try {
      backup = BackupService.parse(utf8.decode(bytes));
    } on BackupFormatException catch (e) {
      _notify(context, e.message);
      return;
    } on FormatException {
      _notify(context, 'Dosya okunamadı.');
      return;
    }

    await confirmAndRestore(context, ref, backup);
  }
}

/// − değer + biçiminde sayı ayarı.
/// Nöbet saat ücretini sorar (boş ya da 0 → kapalı).
Future<void> _editPayRate(BuildContext context, WidgetRef ref) async {
  final s = ref.read(rosterSettingsProvider);
  final text = TextEditingController(
    text: s.shiftHourlyRate > 0
        ? s.shiftHourlyRate.toString().replaceAll('.', ',')
        : '',
  );
  final result = await showDialog<double>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Nöbet saat ücreti'),
      content: TextField(
        key: const ValueKey('pay-rate-field'),
        controller: text,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          suffixText: '₺ / saat',
          hintText: 'ör. 156,35',
          helperText: 'Boş bırakılırsa ücret tahmini kapanır.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(
            context,
          ).pop(double.tryParse(text.text.trim().replaceAll(',', '.')) ?? 0),
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
  // Pencere kapanış animasyonu bitmeden denetleyici atılmasın.
  WidgetsBinding.instance.addPostFrameCallback((_) => text.dispose());
  if (result == null) return;
  await ref
      .read(rosterSettingsProvider.notifier)
      .update(s.copyWith(shiftHourlyRate: result < 0 ? 0 : result));
}

/// Aylık ücretli saat sınırını sorar (boş ya da 0 → sınır yok).
Future<void> _editPayCap(BuildContext context, WidgetRef ref) async {
  final s = ref.read(rosterSettingsProvider);
  final text = TextEditingController(
    text: s.payHourCap > 0 ? '${s.payHourCap}' : '',
  );
  final result = await showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Aylık saat sınırı'),
      content: TextField(
        key: const ValueKey('pay-cap-field'),
        controller: text,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          suffixText: 'saat',
          helperText: 'Boş bırakılırsa sınır yok.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop(int.tryParse(text.text.trim()) ?? 0),
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) => text.dispose());
  if (result == null) return;
  await ref
      .read(rosterSettingsProvider.notifier)
      .update(s.copyWith(payHourCap: result < 0 ? 0 : result));
}

/// Özel mesai ekler, düzenler ya da siler.
Future<void> _editCustomShift(
  BuildContext context,
  WidgetRef ref,
  CustomShift? initial,
) async {
  final s = ref.read(rosterSettingsProvider);
  final result = await showDialog<CustomShift>(
    context: context,
    builder: (_) => CustomShiftDialog(
      initial: initial,
      others: [
        for (final c in s.customShifts)
          if (c.code != initial?.code) c,
      ],
    ),
  );
  if (result == null) return;
  final list = [...s.customShifts];
  final i = initial == null
      ? -1
      : list.indexWhere((c) => c.code == initial.code);
  if (identical(result, CustomShiftDialog.deleted)) {
    if (i >= 0) list.removeAt(i);
  } else if (i >= 0) {
    list[i] = result;
  } else {
    list.add(result);
  }
  await ref
      .read(rosterSettingsProvider.notifier)
      .update(s.copyWith(customShifts: list));
}

class _NumberSetting extends StatelessWidget {
  const _NumberSetting({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.subtitle,
    this.step = 1,
    this.suffix,
    this.format,
  });

  final String title;
  final String? subtitle;
  final num value;
  final num min;
  final num max;
  final num step;
  final String? suffix;
  final String Function(num)? format;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = format?.call(value) ?? '$value';
    return ListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: BrandStepper(
        label: suffix == null ? text : '$text $suffix',
        decrementTooltip: '$title azalt',
        incrementTooltip: '$title artır',
        onDecrement: value - step < min
            ? null
            : () => onChanged((value - step).toDouble()),
        onIncrement: value + step > max
            ? null
            : () => onChanged((value + step).toDouble()),
      ),
    );
  }
}

/// Kurum ve imza bilgileri formu; kaydedilince yeni bilgiyi döner.
class _ReportInfoDialog extends StatefulWidget {
  const _ReportInfoDialog(this.info);

  final ReportInfo info;

  @override
  State<_ReportInfoDialog> createState() => _ReportInfoDialogState();
}

class _ReportInfoDialogState extends State<_ReportInfoDialog> {
  late final _fields = <String, TextEditingController>{
    'Kurum (hastane) adı': TextEditingController(text: widget.info.institution),
    'Birim': TextEditingController(text: widget.info.unit),
    'Hazırlayan ad soyad': TextEditingController(text: widget.info.preparedBy),
    'Hazırlayan unvan': TextEditingController(text: widget.info.preparedTitle),
    'Onaylayan ad soyad': TextEditingController(text: widget.info.approvedBy),
    'Onaylayan unvan': TextEditingController(text: widget.info.approvedTitle),
  };

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    List<String> values() => [for (final c in _fields.values) c.text.trim()];
    return AlertDialog(
      title: const Text('Kurum ve imza bilgileri'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final MapEntry(key: label, value: c) in _fields.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  key: ValueKey('report-$label'),
                  controller: c,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(labelText: label),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            final v = values();
            Navigator.of(context).pop(
              ReportInfo(
                institution: v[0],
                unit: v[1],
                preparedBy: v[2],
                preparedTitle: v[3],
                approvedBy: v[4],
                approvedTitle: v[5],
              ),
            );
          },
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
