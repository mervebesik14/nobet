import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../logic/ocr_text.dart';
import '../../logic/request_parser.dart';
import '../../logic/turkish_collation.dart';
import '../../logic/turkish_dates.dart';
import '../../logic/unavailable_limit.dart';
import '../../models/models.dart';
import '../../shared/platform_services.dart';
import '../../shared/widgets/brand_widgets.dart';
import '../people/people_controller.dart';
import 'month_open_providers.dart';
import 'month_plan_controller.dart';
import 'unavailable_limit_provider.dart';

/// İstek toplama: kişilere hazır mesajı gönder, gelen cevapları yapıştır,
/// okunanları gözden geçirip seçili aya ekle.
class RequestCollectPage extends ConsumerStatefulWidget {
  const RequestCollectPage({super.key});

  @override
  ConsumerState<RequestCollectPage> createState() => _RequestCollectPageState();
}

class _RequestCollectPageState extends ConsumerState<RequestCollectPage> {
  final _input = TextEditingController();
  RequestParseResult? _result;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _notify(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _read(MonthPlan plan, List<Person> people) {
    final result = RequestParser.parse(
      text: _input.text,
      people: people,
      year: plan.year,
      month: plan.month,
    );
    setState(() => _result = result);
    // Ay başı sihirbazındaki cevap takibi için: yazanlar işaretlenir.
    if (result.replied.isNotEmpty) {
      ref.read(requestRepliesProvider.notifier).mark(result.replied);
    }
  }

  Future<void> _paste(MonthPlan plan, List<Person> people) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      _notify('Panoda metin yok.');
      return;
    }
    _input.text = _input.text.trim().isEmpty
        ? text
        : '${_input.text.trimRight()}\n$text';
    _read(plan, people);
  }

  /// WhatsApp ekran görüntüsünü okur, metni kutuya ekler. Gönderen adı
  /// görüntüde yoksa (ör. sohbet başlığı kırpılmış) kimden olduğu sorulur.
  Future<void> _screenshot(MonthPlan plan, List<Person> people) async {
    final services = ref.read(platformServicesProvider);
    final List<String> lines;
    try {
      final file = await services.pickScanFile(photos: true);
      if (file == null || !mounted) return;
      final boxes = await services.recognizeText(file.bytes);
      lines = OcrText.lines(
        boxes,
        ignore: RequestParser.message(year: plan.year, month: plan.month),
      );
    } on UnsupportedError catch (e) {
      _notify(e.message ?? 'Bu cihazda okunamıyor.');
      return;
    } catch (e) {
      _notify('Okunamadı: $e');
      return;
    }
    if (!mounted) return;
    if (lines.isEmpty) {
      _notify('Görüntüde yazı bulunamadı.');
      return;
    }
    var text = lines.join('\n');
    final found = RequestParser.parse(
      text: text,
      people: people,
      year: plan.year,
      month: plan.month,
    ).replied;
    if (found.isEmpty) {
      final sorted = [...people]
        ..sort((a, b) => compareTurkish(a.name, b.name));
      final who = await showDialog<Person>(
        context: context,
        builder: (context) => SimpleDialog(
          key: const ValueKey('screenshot-who'),
          title: const Text('Bu mesajlar kimden?'),
          children: [
            for (final p in sorted)
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(p),
                child: Text(p.name),
              ),
          ],
        ),
      );
      if (who == null || !mounted) return;
      text = '${who.name}: $text';
    }
    _input.text = _input.text.trim().isEmpty
        ? text
        : '${_input.text.trimRight()}\n$text';
    _read(plan, people);
    _notify('Ekran görüntüsü okundu; kutudaki metni kontrol edebilirsin.');
  }

  Future<void> _apply() async {
    final result = _result;
    if (result == null || result.requests.isEmpty) return;
    final ok = await ref
        .read(monthPlanProvider.notifier)
        .applyRequests(result.requests);
    if (!mounted) return;
    if (!ok) {
      _notify('Bu ay kilitli; istekler eklenemedi.');
      return;
    }
    _notify('${result.requests.length} kişinin istekleri eklendi.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(monthPlanProvider);
    final people = ref
        .watch(peopleProvider)
        .where((p) => p.worksInMonth(plan.year, plan.month))
        .toList();
    final message = RequestParser.message(year: plan.year, month: plan.month);
    final theme = Theme.of(context);
    final result = _result;
    final monthName = turkishMonthNames[plan.month - 1];

    return Scaffold(
      appBar: AppBar(title: Text('$monthName istekleri')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const PillHeader('1 · Mesajı gönder'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(message, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => ref
                            .read(platformServicesProvider)
                            .shareText(message),
                        icon: const Icon(Icons.share),
                        label: const Text('Paylaş'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: message));
                          _notify('Mesaj kopyalandı.');
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('Kopyala'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const PillHeader('2 · Cevapları yapıştır'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'WhatsApp\'ta mesajları seçip kopyalayın (ya da '
                    '"Ad: 3, 5" diye yazın) ve buraya yapıştırın. Ekran '
                    'görüntüsü geldiyse "Ekran görüntüsünden oku".',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const ValueKey('requests-input'),
                    controller: _input,
                    minLines: 4,
                    maxLines: 12,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: 'Emre Dinç: 3, 7, 12-14 olmaz, izin 20-24',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('requests-screenshot'),
                        onPressed: () => _screenshot(plan, people),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Ekran görüntüsünden oku'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _paste(plan, people),
                        icon: const Icon(Icons.content_paste),
                        label: const Text('Panodan yapıştır'),
                      ),
                      FilledButton.icon(
                        onPressed: () => _read(plan, people),
                        icon: const Icon(Icons.manage_search),
                        label: const Text('Oku'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (result != null) ..._preview(result, people, theme),
        ],
      ),
    );
  }

  List<Widget> _preview(
    RequestParseResult result,
    List<Person> people,
    ThemeData theme,
  ) {
    String name(String id) => people
        .firstWhere(
          (p) => p.id == id,
          orElse: () => Person(id: id, name: id, role: Role.nurse),
        )
        .name;
    final waiting = [
      for (final p in people)
        if (!result.replied.contains(p.id)) p.name,
    ];
    final limit = ref.watch(unavailableLimitProvider);
    final over = UnavailableLimit.afterRequests(
      ref.watch(monthPlanProvider),
      result.requests,
      limit,
    );
    final noRequest = [
      for (final id in result.replied)
        if (!result.requests.containsKey(id)) name(id),
    ];
    return [
      PillHeader('3 · Okunanlar', trailing: '${result.requests.length} kişi'),
      if (result.requests.isEmpty)
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Gün okunamadı.'),
            subtitle: Text(
              'Satırların başında kişinin adı olmalı (ör. "Emre Dinç: 3, 5").',
            ),
          ),
        )
      else
        GroupCard(
          children: [
            for (final MapEntry(key: id, value: r) in result.requests.entries)
              ListTile(
                key: ValueKey('request-$id'),
                title: Text(name(id)),
                subtitle: Text(
                  [
                    if (r.unavailable.isNotEmpty)
                      'İstemiyor: ${RequestParser.compactDays(r.unavailable)}',
                    for (final MapEntry(key: type, value: days)
                        in r.leaves.entries)
                      '${type.label}: ${RequestParser.compactDays(days)}',
                    if (r.preferred.isNotEmpty)
                      'Tercih: ${RequestParser.compactDays(r.preferred)}',
                    if (r.overtime) 'Fazla mesai istiyor',
                  ].join('\n'),
                ),
                trailing: over.containsKey(id)
                    ? Tooltip(
                        message: 'İstenmeyen gün sınırı aşılıyor',
                        child: Icon(
                          Icons.warning_amber_rounded,
                          color: theme.colorScheme.error,
                        ),
                      )
                    : null,
              ),
          ],
        ),
      if (over.isNotEmpty)
        _Note(
          key: const ValueKey('requests-over-limit'),
          icon: Icons.rule,
          text:
              'İstenmeyen gün sınırı ($limit) aşılıyor: '
              '${over.entries.map((e) => '${name(e.key)} ${e.value} gün').join(', ')}. '
              'Eklenir ama kişiyle konuşup azaltmasını isteyebilirsin.',
          color: theme.colorScheme.error,
        ),
      if (noRequest.isNotEmpty)
        _Note(
          icon: Icons.check_circle_outline,
          text: 'Uygun olmayan günü yok: ${noRequest.join(', ')}',
        ),
      if (waiting.isNotEmpty)
        _Note(
          icon: Icons.hourglass_empty,
          text: 'Henüz yazmayanlar: ${waiting.join(', ')}',
        ),
      for (final w in result.warnings)
        _Note(icon: Icons.warning_amber_rounded, text: w),
      if (result.unmatched.isNotEmpty)
        _Note(
          icon: Icons.help_outline,
          text:
              'Kime ait olduğu anlaşılamadı:\n'
              '${result.unmatched.take(5).join('\n')}'
              '${result.unmatched.length > 5 ? '\n…' : ''}',
          color: theme.colorScheme.error,
        ),
      if (result.requests.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: FilledButton.icon(
            key: const ValueKey('apply-requests'),
            onPressed: _apply,
            icon: const Icon(Icons.playlist_add_check),
            label: const Text('Ay Planı\'na ekle'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ),
    ];
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: c),
            ),
          ),
        ],
      ),
    );
  }
}
