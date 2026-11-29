import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:nobet_listesi/data/hive_boxes.dart';
import 'package:nobet_listesi/data/holiday_repository.dart';
import 'package:nobet_listesi/features/roster/roster_page.dart';
import 'package:nobet_listesi/data/roster_history_repository.dart';
import 'package:nobet_listesi/features/month/month_plan_controller.dart';
import 'package:nobet_listesi/models/models.dart';
import 'package:nobet_listesi/shared/providers.dart';

import '../../helpers.dart';

const _nurses = ['Ayşe', 'Banu', 'Cemile', 'Derya', 'Elif', 'Fatma', 'Gül'];
const _techs = ['Ali', 'Burak', 'Can', 'Deniz'];

/// 7 hemşire + 4 tekniker; Hale (n7) yedek hemşire, hiç nöbeti yok. 5
/// Ekim'den itibaren pasif: testler ona 3 Ekim'de nöbet verir; pasif günler
/// boşluğu kestiği için ay sonu boşluk uyarısı çıkmaz, kurala uygun aday
/// kalır.
final _people = [
  for (var i = 0; i < _nurses.length; i++)
    Person(id: 'n$i', name: _nurses[i], role: Role.nurse),
  Person(
    id: 'n7',
    name: 'Hale',
    role: Role.nurse,
    inactiveFrom: DateTime(2026, 10, 5),
  ),
  for (var i = 0; i < _techs.length; i++)
    Person(id: 't$i', name: _techs[i], role: Role.radiologyTech),
];

/// Kurala uygun dönüşüm: d günü hemşireler (2d, 2d+1) mod 7, tekniker d mod 4.
/// Ör. Ayşe (n0): 3, 7, 10...; Banu: 4, 7, 11; Derya: 1, 5, 8;
/// Gül: 3, 6, 10; Ali (t0): 4, 8, 12...
Map<int, DayAssignment> _rotation() => {
  for (var d = 1; d <= 31; d++)
    d: DayAssignment(
      day: d,
      nurseIds: ['n${(2 * d) % 7}', 'n${(2 * d + 1) % 7}'],
      techId: 't${d % 4}',
    ),
};

void main() {
  late HiveBoxes boxes;

  setUpAll(() => initializeDateFormatting('tr_TR'));

  setUp(() async {
    boxes = await openTestBoxes();
    await HolidayRepository(boxes.holidays, boxes.meta).ensureYearSeeded(2026);
    for (final p in _people) {
      await boxes.people.put(p.id, p);
    }
  });

  tearDown(() => Hive.close());

  Future<void> pumpRoster(
    WidgetTester tester, {
    Map<String, List<int>> unavailable = const {},
    Map<String, List<int>> annualLeave = const {},
    bool locked = false,
  }) async {
    await boxes.monthPlans.put(
      '2026-10',
      MonthPlan(
        year: 2026,
        month: 10,
        assignments: _rotation(),
        unavailableDays: unavailable,
        annualLeave: annualLeave,
        isLocked: locked,
        seed: 1,
      ),
    );
    tester.view.physicalSize = const Size(3400, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...boxOverrides(boxes),
          todayProvider.overrideWithValue(DateTime(2026, 10, 11)),
          rosterRunnerProvider.overrideWithValue((g) async => g.generate()),
          // Aday seçimi ayrı testte; burada tek liste.
          rosterOptionCountProvider.overrideWithValue(1),
        ],
        child: const MaterialApp(home: RosterPage()),
      ),
    );
  }

  MonthPlan saved() => boxes.monthPlans.get('2026-10')!;

  /// Liste altındaki kural ihlali kutularını açar (kapalı gelir).
  Future<void> openViolations(WidgetTester tester) async {
    final toggle = find.byKey(const ValueKey('violations-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
  }

  Finder cell(String id, int day) => find.byKey(ValueKey('cell-$id-$day'));
  Finder sheet() => find.byType(BottomSheet);
  Finder inSheet(String text) =>
      find.descendant(of: sheet(), matching: find.text(text));

  Color? cellColor(WidgetTester tester, String id, int day) {
    final container = tester.widget<Container>(
      find
          .descendant(of: cell(id, day), matching: find.byType(Container))
          .first,
    );
    return (container.decoration as BoxDecoration?)?.color;
  }

  testWidgets('başlangıçta kural ihlali yok', (tester) async {
    await pumpRoster(tester);
    expect(find.text('Kural ihlali yok'), findsOneWidget);
  });

  testWidgets('nöbete dokun: uygun aday üstte, seçince değişir', (
    tester,
  ) async {
    await pumpRoster(tester);

    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(inSheet('Ayşe · 3 Ekim Cumartesi'), findsOneWidget);
    expect(inSheet('Nöbeti kaldır'), findsOneWidget);
    expect(inSheet('Yerine atanabilecekler'), findsOneWidget);

    // Hale kurala uygun → adaylar arasında ilk sırada, uyarısız.
    final tiles = tester
        .widgetList<ListTile>(
          find.descendant(of: sheet(), matching: find.byType(ListTile)),
        )
        .toList();
    final titles = [for (final t in tiles) (t.title as Text?)?.data];
    // Hale, seçeneklerden ("Nöbeti kaldır", "7A'ya çevir") hemen sonra.
    expect(titles.indexOf('Hale'), titles.indexOf("7A'ya çevir") + 1);
    // Diğerleri uyarılı: Banu 4'ünde nöbetçi.
    expect(
      find.descendant(
        of: sheet(),
        matching: find.text('Banu 3 ve 4 Ekim art arda nöbette.'),
      ),
      findsOneWidget,
    );

    await tester.tap(inSheet('Hale'));
    await tester.pumpAndSettle();

    expect(saved().assignments[3]!.nurseIds, ['n6', 'n7']);
    expect(find.text('Kural ihlali yok'), findsOneWidget);
  });

  testWidgets('kural bozan seçim: ihlal listesi ve renkli hücreler', (
    tester,
  ) async {
    await pumpRoster(tester);
    final normal = cellColor(tester, 'n3', 8);

    await tester.tap(cell('n0', 7));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: sheet(),
        matching: find.textContaining('Derya 7 ve 8 Ekim art arda nöbette.'),
      ),
      findsOneWidget,
    );
    await tester.tap(inSheet('Derya'));
    await tester.pumpAndSettle();

    expect(saved().assignments[7]!.nurseIds, ['n3', 'n1']);
    await openViolations(tester);
    expect(find.text('Diğer kural ihlalleri (2)'), findsOneWidget);
    expect(find.text('• Derya 7 ve 8 Ekim art arda nöbette.'), findsOneWidget);
    // Ayşe'nin 7 Ekim nöbeti kalkınca 3 ile 10 arası 6 gün boş kalır.
    expect(
      find.text('• Ayşe 3 ve 10 Ekim arasında 6 gün boş (en fazla 5).'),
      findsOneWidget,
    );
    expect(cellColor(tester, 'n3', 8), isNot(normal));
    expect(cellColor(tester, 'n3', 7), cellColor(tester, 'n3', 8));
  });

  testWidgets('nöbeti kaldır → Eksik; boş koltuğa dokunup doldur', (
    tester,
  ) async {
    await pumpRoster(tester);

    await tester.tap(cell('t0', 4));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Nöbeti kaldır'));
    await tester.pumpAndSettle();

    expect(saved().assignments[4]!.techId, isNull);
    await openViolations(tester);
    expect(find.text('• 4 Ekim: 1 radyoloji teknikeri eksik.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('missing-4')));
    await tester.pumpAndSettle();
    expect(inSheet('4 Ekim Pazar · boş koltuk'), findsOneWidget);
    await tester.tap(inSheet('Ali (Radyoloji Teknikeri)'));
    await tester.pumpAndSettle();

    expect(saved().assignments[4]!.techId, 't0');
    expect(find.text('Kural ihlali yok'), findsOneWidget);
  });

  testWidgets('ihlaller ayrı kutularda; boş günler en üstte', (tester) async {
    await pumpRoster(
      tester,
      unavailable: {
        'n7': [3],
      },
    );

    // İstemediği güne atama: Hale 3 Ekim'de Ayşe'nin yerine.
    await tester.tap(cell('n7', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Ayşe yerine ata'));
    await tester.pumpAndSettle();
    // Boş gün: 4 Ekim'de Banu'nun nöbeti kaldırılır.
    await tester.tap(cell('n1', 4));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Nöbeti kaldır'));
    await tester.pumpAndSettle();

    await openViolations(tester);
    expect(find.text('Boş günler (1)'), findsOneWidget);
    expect(find.text('• 4 Ekim: 1 hemşire eksik.'), findsOneWidget);
    // Boş günün altında kimin neden yazılamadığı açıklanır; nöbeti
    // kaldırılan Banu kurallara uyduğu için yeniden eklenebilir.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('violations-missing')),
        matching: find.textContaining(
          'Banu: kurallara uyuyor, elle eklenebilir',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.text('İzinli / istemediği günde çalışanlar (1)'),
      findsOneWidget,
    );
    expect(find.text('Diğer kural ihlalleri (1)'), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('violations-missing'))).dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('violations-unavailable')))
            .dy,
      ),
    );
  });

  testWidgets('boş hücreye dokun: istemediği güne atanınca uyarı', (
    tester,
  ) async {
    await pumpRoster(
      tester,
      unavailable: {
        'n7': [3],
      },
    );

    await tester.tap(cell('n7', 3));
    await tester.pumpAndSettle();
    expect(inSheet('Bu güne ata'), findsOneWidget);
    expect(inSheet('Gül yerine ata'), findsOneWidget);
    expect(inSheet('Ayşe yerine ata'), findsOneWidget);
    expect(
      find.descendant(
        of: sheet(),
        matching: find.text('Hale istemediği güne (3 Ekim) atandı.'),
      ),
      findsNWidgets(2),
    );

    await tester.tap(inSheet('Ayşe yerine ata'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n7']);
    await openViolations(tester);
    expect(
      find.text('• Hale istemediği güne (3 Ekim) atandı.'),
      findsOneWidget,
    );
  });

  testWidgets('yıllık izin öncesi güne atanan kişi için doğru neden yazar', (
    tester,
  ) async {
    // 16 Ekim Cuma nöbetçisinin 19 Ekim Pazartesi yıllık izni başlıyor:
    // son nöbeti Perşembe olmalı, Cuma kapalı ama "istemediği gün" değil.
    final id = _rotation()[16]!.nurseIds.first;
    await pumpRoster(
      tester,
      annualLeave: {
        id: [19, 20],
      },
    );
    final name = boxes.people.get(id)!.name;
    await tester.pumpAndSettle();
    await openViolations(tester);
    expect(
      find.textContaining('$name yıllık izninden hemen önceki güne (16 Ekim)'),
      findsOneWidget,
    );
    expect(find.textContaining('$name istemediği'), findsNothing);
    expect(
      find.textContaining('İzinli / istemediği günde çalışanlar'),
      findsOneWidget,
    );
  });

  testWidgets('Bu güne ata: dolu günde en uygun kişinin yerine atar', (
    tester,
  ) async {
    await pumpRoster(tester);

    // 3 Ekim: Gül (n6) ve Ayşe (n0); ikisinin de 9 nöbeti var, ilki seçilir.
    await tester.tap(cell('n7', 3));
    await tester.pumpAndSettle();
    expect(inSheet('Bu güne ata'), findsOneWidget);
    expect(inSheet('Gül yerine atanır.'), findsOneWidget);
    expect(inSheet('Koltuk seç'), findsOneWidget);

    await tester.tap(inSheet('Bu güne ata'));
    await tester.pumpAndSettle();
    expect(sheet(), findsNothing);
    final nurses = saved().assignments[3]!.nurseIds;
    expect(nurses, containsAll(['n7', 'n0']));
    expect(nurses, isNot(contains('n6')));
  });

  testWidgets('Bu güne ata: boş koltuk varsa oraya atar', (tester) async {
    await pumpRoster(tester);

    // Önce 3 Ekim'de Ayşe'nin nöbetini kaldır: bir hemşire koltuğu boşalır.
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Nöbeti kaldır'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6']);

    await tester.tap(cell('n7', 3));
    await tester.pumpAndSettle();
    expect(inSheet('Boş koltuğa atanır.'), findsOneWidget);
    await tester.tap(inSheet('Bu güne ata'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, containsAll(['n6', 'n7']));
    expect(find.text('Kural ihlali yok'), findsOneWidget);
  });

  testWidgets('uzun bas → takas modu; ikinci nöbete dokununca takas', (
    tester,
  ) async {
    await pumpRoster(tester);

    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Başka bir nöbetle takas et'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Takas: Ayşe – 3 Ekim seçildi.'),
      findsOneWidget,
    );

    // Farklı görev reddedilir, mod sürer.
    await tester.tap(cell('t0', 4));
    await tester.pumpAndSettle();
    expect(
      find.text('Takas yalnızca aynı görevdeki kişiler arasında yapılır.'),
      findsOneWidget,
    );

    await tester.tap(cell('n1', 4));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n1']);
    expect(saved().assignments[4]!.nurseIds, ['n0', 'n2']);
    expect(
      find.text('Ayşe 3 Ekim ↔ Banu 4 Ekim takas edildi.'),
      findsOneWidget,
    );
    expect(find.textContaining('Takas:'), findsNothing);

    // Takas defterinde görünür.
    await tester.tap(find.byTooltip('Paylaş'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Takas defteri'));
    await tester.pumpAndSettle();
    expect(find.text('Ayşe 3 Ekim ↔ Banu 4 Ekim'), findsOneWidget);
    expect(find.text('1 takas · 0 diğer'), findsOneWidget);
  });

  testWidgets('basılı tut → Değiştir: elle başkasını yaz', (tester) async {
    await pumpRoster(tester);

    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(find.text('Değiştir'), findsOneWidget);
    await tester.tap(find.text('Değiştir'));
    await tester.pumpAndSettle();
    expect(inSheet('Nöbeti kaldır'), findsOneWidget);
    await tester.tap(inSheet('Hale'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n7']);

    // Boş hemşire hücresinde basılı tut: 24 ya da 16A yaz.
    await tester.longPress(cell('n0', 4));
    await tester.pumpAndSettle();
    expect(find.text('16A yaz'), findsOneWidget);
    await tester.tap(find.text('24 nöbet yaz'));
    await tester.pumpAndSettle();
    expect(inSheet('Bu güne ata'), findsOneWidget);
  });

  testWidgets('hemşire 16A: yazılır, 24\'e ve 16A\'ya çevrilir', (
    tester,
  ) async {
    await pumpRoster(tester);
    // 3 Ekim'de n0 nöbetçi: 16A'ya çevir.
    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nurse-16a-toggle')));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.shift16aIds, ['n0']);
    expect(saved().assignments[3]!.shiftCode('n0'), '16A');
    expect(
      find.descendant(of: cell('n0', 3), matching: find.text('16A')),
      findsOneWidget,
    );

    // Geri 24'e.
    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(find.text("24'e çevir"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nurse-16a-toggle')));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.shift16aIds, isEmpty);

    // Boş hücreye 16A yaz: koltuk doluysa kimin yerine diye sorulur.
    final day4 = saved().assignments[4]!.nurseIds;
    await tester.longPress(cell('n0', 4));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nurse-16a-write')));
    await tester.pumpAndSettle();
    expect(find.text('Kimin yerine 16A?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text(_nurses[int.parse(day4.first.substring(1))]),
      ),
    );
    await tester.pumpAndSettle();
    if (find.text('Yine de yap').evaluate().isNotEmpty) {
      await tester.tap(find.text('Yine de yap'));
      await tester.pumpAndSettle();
    }
    final a = saved().assignments[4]!;
    expect(a.nurseIds, contains('n0'));
    expect(a.nurseIds, isNot(contains(day4.first)));
    expect(a.shift16aIds, ['n0']);
  });

  testWidgets("tekniker 16A: 24'ü 16A'ya çevrilir, boş hücreye yazılır", (
    tester,
  ) async {
    await pumpRoster(tester);
    // 3 Ekim'de t3 24 nöbette: 16A'ya çevir.
    await tester.longPress(cell('t3', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nurse-16a-toggle')));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.shiftCode('t3'), '16A');
    expect(
      find.descendant(of: cell('t3', 3), matching: find.text('16A')),
      findsOneWidget,
    );

    // Boş tekniker hücresine 16A yaz: koltuk dolu, kimin yerine sorulur;
    // 24 koltuğundakinin (t1) yerine.
    await tester.longPress(cell('t0', 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nurse-16a-write')));
    await tester.pumpAndSettle();
    expect(find.text('Kimin yerine 16A?'), findsOneWidget);
    await tester.tap(find.widgetWithText(SimpleDialogOption, 'Burak'));
    await tester.pumpAndSettle();
    Future<void> confirm() async {
      if (find.text('Yine de yap').evaluate().isNotEmpty) {
        await tester.tap(find.text('Yine de yap'));
        await tester.pumpAndSettle();
      }
    }

    await confirm();
    var a = saved().assignments[5]!;
    expect(a.techId, 't0');
    expect(a.shift16aIds, ['t0']);

    // Bir başkası kimsenin yerine geçmeden fazla kişi olarak 16A.
    await tester.longPress(cell('t2', 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nurse-16a-write')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('write-extra')));
    await tester.pumpAndSettle();
    await confirm();
    a = saved().assignments[5]!;
    expect(a.techId, 't0');
    expect(a.extraTechIds, ['t2']);
    expect(a.shiftCode('t2'), '16A');
    expect(
      find.descendant(of: cell('t2', 5), matching: find.text('16A')),
      findsOneWidget,
    );
  });

  testWidgets('hafta sonu: biri 7A, biri fazla kişi olarak 16A, biri 24', (
    tester,
  ) async {
    await pumpRoster(tester);
    Future<void> confirm() async {
      if (find.text('Yine de yap').evaluate().isNotEmpty) {
        await tester.tap(find.text('Yine de yap'));
        await tester.pumpAndSettle();
      }
    }

    // 3 Ekim Cumartesi (Gül, Ayşe 24'te): Cemile'ye 7A.
    expect(saved().assignments[3]!.includes('n2'), isFalse);
    await tester.tap(cell('n2', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('7A yaz'));
    await tester.pumpAndSettle();
    await confirm();
    expect(saved().techDayShifts['n2'], [3]);

    // Derya'ya 16A: kimsenin yerine değil, fazla kişi olarak.
    await tester.longPress(cell('n3', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nurse-16a-write')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('write-extra')));
    await tester.pumpAndSettle();
    await confirm();
    var a = saved().assignments[3]!;
    expect(a.nurseIds, ['n6', 'n0', 'n3']);
    expect(a.shiftCode('n3'), '16A');
    expect(a.shiftCode('n0'), '24');

    // Boş hücreye dokun → "Fazla kişi olarak ekle": Elif de 24.
    await tester.tap(cell('n4', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Fazla kişi olarak ekle'));
    await tester.pumpAndSettle();
    await confirm();
    a = saved().assignments[3]!;
    expect(a.nurseIds, ['n6', 'n0', 'n3', 'n4']);
    expect(saved().techDayShifts['n2'], [3]);
    expect(
      find.descendant(of: cell('n2', 3), matching: find.text('7A')),
      findsOneWidget,
    );
  });

  testWidgets('özel mesai: dokununca 19A yazılır, çevrilir; ek mesai G', (
    tester,
  ) async {
    await boxes.settings.put(
      'roster',
      const RosterSettings(
        customShifts: [
          CustomShift(code: '19A', startMinute: 780, hours: 19),
          CustomShift(code: 'G', hours: 6, fillsSeat: false),
        ],
      ),
    );
    await pumpRoster(tester);

    // 3 Ekim'de Ayşe nöbetçi: 19A olarak değiştir.
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('19A olarak değiştir'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.shiftCode('n0'), '19A');
    expect(
      find.descendant(of: cell('n0', 3), matching: find.text('19A')),
      findsOneWidget,
    );

    // Geri 24.
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('24 olarak değiştir'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.customShifts, isEmpty);

    // Boş hücreye ek mesai G: koltuk doldurmaz.
    await tester.tap(cell('n0', 4));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('G yaz'));
    await tester.pumpAndSettle();
    final a = saved().assignments[4]!;
    expect(a.extraShifts, {'n0': 'G'});
    expect(a.includes('n0'), isFalse);
    expect(
      find.descendant(of: cell('n0', 4), matching: find.text('G')),
      findsOneWidget,
    );

    // Kaldır.
    await tester.tap(cell('n0', 4));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('G mesaisini kaldır'));
    await tester.pumpAndSettle();
    expect(saved().assignments[4]!.extraShifts, isEmpty);

    // Boş hücreye 19A yaz: koltuk doluysa kimin yerine diye sorulur.
    final day4 = saved().assignments[4]!.nurseIds;
    await tester.tap(cell('n0', 4));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('19A yaz'));
    await tester.pumpAndSettle();
    expect(find.text('Kimin yerine 19A?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text(_nurses[int.parse(day4.first.substring(1))]),
      ),
    );
    await tester.pumpAndSettle();
    if (find.text('Yine de yap').evaluate().isNotEmpty) {
      await tester.tap(find.text('Yine de yap'));
      await tester.pumpAndSettle();
    }
    expect(saved().assignments[4]!.shiftCode('n0'), '19A');
  });

  testWidgets('takas yapısal olarak olamıyorsa açıklar', (tester) async {
    await pumpRoster(tester);

    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Başka bir nöbetle takas et'));
    await tester.pumpAndSettle();
    // Gül 3'ünde zaten nöbetçi.
    await tester.tap(cell('n6', 6));
    await tester.pumpAndSettle();
    expect(
      find.text('Takas yapılamaz: İkinci kişi ilk gün zaten nöbetçi.'),
      findsOneWidget,
    );
    expect(saved().assignments, _rotation());
  });

  testWidgets('takas modu iptal edilebilir', (tester) async {
    await pumpRoster(tester);
    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Başka bir nöbetle takas et'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Takas:'), findsNothing);

    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(sheet(), findsOneWidget);
  });

  testWidgets('kilitli listede düzenleme yapılmaz', (tester) async {
    await pumpRoster(tester, locked: true);

    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(sheet(), findsNothing);
    expect(
      find.text('Liste kilitli; düzenlemek için kilidi açın.'),
      findsOneWidget,
    );

    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(find.text('Başka bir nöbetle takas et'), findsNothing);
    expect(find.textContaining('Takas:'), findsNothing);
  });

  testWidgets('özet tablo düzenlemeyle anında güncellenir', (tester) async {
    await pumpRoster(tester);
    final summary = find.byType(DataTable);

    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Hale'));
    await tester.pumpAndSettle();

    final table = tester.widget<DataTable>(summary);
    final hale = table.rows.firstWhere(
      (r) => (r.cells.first.child as Text).data == 'Hale',
    );
    expect((hale.cells[2].child as Text).data, '1'); // toplam nöbet
    expect((hale.cells[8].child as Text).data, '24'); // çalışılan saat
  });

  group('değişiklik geçmişi', () {
    testWidgets('bildirimdeki "Geri al" son değişikliği geri alır', (
      tester,
    ) async {
      await pumpRoster(tester);
      await tester.tap(cell('n0', 3));
      await tester.pumpAndSettle();
      await tester.tap(inSheet('Hale'));
      await tester.pumpAndSettle();
      expect(saved().assignments[3]!.nurseIds, ['n6', 'n7']);
      expect(find.text('Değişiklik kaydedildi.'), findsOneWidget);

      await tester.tap(find.text('Geri al'));
      await tester.pumpAndSettle();
      expect(saved().assignments, _rotation());
      expect(boxes.history.get('2026-10'), isNull);
    });

    testWidgets('geçmiş ekranı kayıtları gösterir; eskisine dönülür', (
      tester,
    ) async {
      await pumpRoster(tester);
      // 1) Ayşe yerine Hale (3 Ekim), 2) Banu'nun 4 Ekim nöbeti kaldırılır.
      await tester.tap(cell('n0', 3));
      await tester.pumpAndSettle();
      await tester.tap(inSheet('Hale'));
      await tester.pumpAndSettle();
      await tester.tap(cell('n1', 4));
      await tester.pumpAndSettle();
      await tester.tap(inSheet('Nöbeti kaldır'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Değişiklik geçmişi'));
      await tester.pumpAndSettle();
      expect(find.text('• 3 Ekim: Ayşe yerine Hale'), findsOneWidget);
      expect(find.text('• 4 Ekim: Banu çıkarıldı'), findsOneWidget);
      // En yeni üstte.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('edit-1'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('edit-0'))).dy),
      );

      // İlk değişikliğe kadar geri: ikisi de geri alınır.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('edit-0')),
          matching: find.text('Geri al'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('sonraki 1 değişiklik'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Geri al'));
      await tester.pumpAndSettle();

      expect(saved().assignments, _rotation());
      expect(find.text('Bu ay için değişiklik kaydı yok.'), findsOneWidget);
    });

    testWidgets('kilitli ayda geri alınamaz', (tester) async {
      await pumpRoster(tester);
      await tester.tap(cell('n0', 3));
      await tester.pumpAndSettle();
      await tester.tap(inSheet('Hale'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kilitle'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Değişiklik geçmişi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Liste kilitli'), findsOneWidget);
      final button = tester.widget<TextButton>(
        find
            .ancestor(
              of: find.descendant(
                of: find.byKey(const ValueKey('edit-0')),
                matching: find.text('Geri al'),
              ),
              matching: find.byWidgetPredicate((w) => w is TextButton),
            )
            .first,
      );
      expect(button.onPressed, isNull);
    });
  });

  testWidgets('kurallara göre düzelt: ihlal giderilir, geri alınabilir', (
    tester,
  ) async {
    // Ayşe (n0) 3 Ekim'i istemiyor ama listede o gün nöbetçi.
    await pumpRoster(
      tester,
      unavailable: {
        'n0': [3],
      },
    );
    expect(saved().assignments[3]!.nurseIds, contains('n0'));
    // Kural ihlali yokken düğme görünmez; burada var.
    await tester.tap(find.text('Kurallara göre düzelt'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    final fixed = saved();
    expect(fixed.assignments[3]!.nurseIds, isNot(contains('n0')));
    expect(fixed.assignments[3]!.nurseIds, hasLength(2));
    expect(find.textContaining('nöbet değişti.'), findsOneWidget);
    expect(
      RosterHistoryRepository(boxes.history).load(2026, 10).last.title,
      'Kurallara göre düzeltildi',
    );

    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(saved().assignments, _rotation());
  });

  testWidgets('serbest düzenleme: dokununca ekler / siler, kural engellemez', (
    tester,
  ) async {
    await pumpRoster(tester);
    await tester.tap(find.text('Serbest düzenleme'));
    await tester.pumpAndSettle();

    // 3 Ekim dolu (Gül, Ayşe); Hale üçüncü hemşire olarak eklenir.
    await tester.tap(cell('n7', 3));
    await tester.pumpAndSettle();
    expect(sheet(), findsNothing);
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n0', 'n7']);
    expect(find.text('Hale 3 Ekim nöbetine yazıldı.'), findsOneWidget);
    await openViolations(tester);
    expect(find.text('• 3 Ekim: 1 fazla hemşire yazılı.'), findsOneWidget);

    // Ayşe'nin nöbetine dokununca 7A'ya döner (hafta sonu da), bir daha
    // dokununca silinir.
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n7']);
    expect(saved().techDayShifts, {
      'n0': [3],
    });
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(saved().techDayShifts['n0'] ?? const <int>[], isEmpty);

    // Kapatınca dokunma yine seçenekleri açar.
    await tester.tap(find.text('Serbest düzenleme'));
    await tester.pumpAndSettle();
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(sheet(), findsOneWidget);
  });

  testWidgets('serbest düzenleme: hafta içi boş → 24 → 7A → boş', (
    tester,
  ) async {
    await pumpRoster(tester);
    await tester.tap(find.text('Serbest düzenleme'));
    await tester.pumpAndSettle();

    // 14 Ekim Çarşamba: Ayşe'nin 24'ü → ek 7A → boş → yine 24.
    await tester.tap(cell('n0', 14));
    await tester.pumpAndSettle();
    expect(saved().assignments[14]!.nurseIds, isNot(contains('n0')));
    expect(saved().techDayShifts, {
      'n0': [14],
    });
    expect(
      find.descendant(of: cell('n0', 14), matching: find.text('7A')),
      findsOneWidget,
    );

    await tester.tap(cell('n0', 14));
    await tester.pumpAndSettle();
    expect(saved().techDayShifts, isEmpty);
    expect(saved().assignments[14]!.nurseIds, isNot(contains('n0')));

    await tester.tap(cell('n0', 14));
    await tester.pumpAndSettle();
    expect(saved().assignments[14]!.nurseIds, contains('n0'));
  });

  testWidgets('Neden bu nöbet? açıklaması basılı tutunca ve dokununca', (
    tester,
  ) async {
    await pumpRoster(
      tester,
      unavailable: {
        'n2': [3],
      },
    );
    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('why-shift')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('why-sheet'));
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Ayşe · 3 Ekim Cumartesi'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Neden başkası değil?')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('istemediği gün')),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Dokununca açılan sayfada da var.
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Neden bu nöbet?'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('why-sheet')), findsOneWidget);
  });

  testWidgets('yazarak düzenle: komutlar önizlenir, tek seferde uygulanır', (
    tester,
  ) async {
    await pumpRoster(tester);
    await tester.tap(find.byKey(const ValueKey('text-edit')));
    await tester.pumpAndSettle();
    // 3 Ekim: Gül (n6) ve Ayşe (n0); Hale (n7) yerine geçer. Zeynep yok.
    await tester.enterText(
      find.byKey(const ValueKey('text-edit-input')),
      "Ayşe 3'ü Hale'yle değiştir\nZeynep 4",
    );
    await tester.pumpAndSettle();
    expect(find.text('3 Ekim: Ayşe yerine Hale'), findsOneWidget);
    expect(find.text('Kişi adı bulunamadı.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('text-edit-apply')));
    await tester.pumpAndSettle();
    if (find.text('Yine de yap').evaluate().isNotEmpty) {
      await tester.tap(find.text('Yine de yap'));
      await tester.pumpAndSettle();
    }
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n7']);
    expect(find.text('3 Ekim: Ayşe yerine Hale'), findsOneWidget); // bildirim
    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n0']);
  });

  testWidgets('gelemiyor: yedek yazılır, rapor işlenir', (tester) async {
    await pumpRoster(tester);
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Gelemiyor: yedeği yaz'));
    await tester.pumpAndSettle();
    expect(find.text('Önerilen yedek'), findsOneWidget);
    final first = tester
        .widgetList<ListTile>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(ListTile),
          ),
        )
        .first;
    final backupId = (first.key! as ValueKey<String>).value.substring(7);
    await tester.tap(find.byWidget(first));
    await tester.pumpAndSettle();
    expect(find.textContaining('haber verilsin mi?'), findsOneWidget);
    await tester.tap(find.text('Sonra'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6', backupId]);
    expect(saved().leaveOf('n0', LeaveType.sick), [3]);
  });

  testWidgets('gelemiyor: boş bırak, kimseye yazılmaz', (tester) async {
    await pumpRoster(tester);
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Gelemiyor: yedeği yaz'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('backup-vacate')));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6']);
    expect(saved().leaveOf('n0', LeaveType.sick), [3]);
    expect(find.textContaining('koltuk boş'), findsWidgets);
  });

  testWidgets('ya şöyle olursa: raporda nöbetleri boş bırak', (tester) async {
    await pumpRoster(tester);
    await tester.tap(find.byKey(const ValueKey('what-if')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('what-if-person')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ayşe').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rapor'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('what-if-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('what-if-vacate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('what-if-try')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.textContaining('boş kalır; kimseye yazılmaz'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('what-if-apply')));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6']);
    expect(saved().leaveOf('n0', LeaveType.sick), [3]);
  });

  testWidgets('ya şöyle olursa: kaydetmeden dener, uygulayınca kaydeder', (
    tester,
  ) async {
    await pumpRoster(tester);
    await tester.tap(find.byKey(const ValueKey('what-if')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('what-if-person')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ayşe').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('what-if-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('what-if-try')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.textContaining('nöbet değişir'), findsOneWidget);
    // Henüz kaydedilmedi.
    expect(saved().assignments[3]!.nurseIds, contains('n0'));
    expect(saved().annualLeaveOf('n0'), isEmpty);

    await tester.tap(find.byKey(const ValueKey('what-if-apply')));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, isNot(contains('n0')));
    expect(saved().assignments[3]!.nurseIds, hasLength(2));
    expect(saved().annualLeaveOf('n0'), [3]);
    expect(find.textContaining('uygulandı'), findsOneWidget);
  });

  testWidgets('kişi takvimi: kişi seçilir, günlere dokunarak girilir', (
    tester,
  ) async {
    await pumpRoster(tester);
    await tester.tap(find.byKey(const ValueKey('person-calendar')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Yukarıdan bir kişi seçin'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pick-person-n0')));
    await tester.pumpAndSettle();

    // 3 Ekim Cmt nöbeti: dokununca 7A'ya döner (hafta sonu da), bir daha
    // dokununca silinir.
    await tester.tap(find.byKey(const ValueKey('pcal-3')));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, isNot(contains('n0')));
    expect(saved().techDayShifts['n0'], [3]);
    await tester.tap(find.byKey(const ValueKey('pcal-3')));
    await tester.pumpAndSettle();
    expect(saved().techDayShifts['n0'] ?? const <int>[], isEmpty);

    // 5 Ekim Pzt dolu (n3, n4): kimin yerine sorulur.
    await tester.tap(find.byKey(const ValueKey('pcal-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('instead-n3')));
    await tester.pumpAndSettle();
    expect(saved().assignments[5]!.nurseIds, contains('n0'));
    expect(saved().assignments[5]!.nurseIds, isNot(contains('n3')));

    // Hafta içi: 24 → 7A → boş.
    await tester.tap(find.byKey(const ValueKey('pcal-5')));
    await tester.pumpAndSettle();
    expect(saved().techDayShifts['n0'], [5]);
    expect(saved().assignments[5]!.nurseIds, isNot(contains('n0')));
    await tester.tap(find.byKey(const ValueKey('pcal-5')));
    await tester.pumpAndSettle();
    expect(saved().techDayShifts['n0'], isNull);

    // Basılı tut: 7 Ekim nöbeti 16A'ya çevrilir.
    await tester.longPress(find.byKey(const ValueKey('pcal-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-16A')));
    await tester.pumpAndSettle();
    expect(saved().assignments[7]!.shiftCode('n0'), '16A');
  });

  testWidgets('takas önerileri: kurala uyan takas listelenir ve uygulanır', (
    tester,
  ) async {
    await pumpRoster(tester);
    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('swap-suggest')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('swap-sheet'));
    expect(sheet, findsOneWidget);
    final first = find
        .descendant(
          of: sheet,
          matching: find.widgetWithText(FilledButton, 'Takas'),
        )
        .first;
    final tile = tester.widget<ListTile>(
      find.ancestor(of: first, matching: find.byType(ListTile)).first,
    );
    final parts = (tile.key! as ValueKey<String>).value.split('-');
    final other = parts[1];
    final otherDay = int.parse(parts[2]);
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, contains(other));
    expect(saved().assignments[otherDay]!.nurseIds, contains('n0'));
    expect(find.textContaining('Takas: Ayşe 3 Ekim'), findsOneWidget);
  });

  testWidgets('basılı tut → Sil: nöbet doğrudan silinir', (tester) async {
    await pumpRoster(tester);
    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(find.text('Sil'), findsOneWidget);
    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6']);
    expect(find.text('Ayşe 3 Ekim nöbetinden çıkarıldı.'), findsOneWidget);
  });

  testWidgets(
    'serbest düzenlemede basılı tut → Değiştir silmez, seçenek açar',
    (tester) async {
      await pumpRoster(tester);
      await tester.tap(find.text('Serbest düzenleme'));
      await tester.pumpAndSettle();
      await tester.longPress(cell('n0', 3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Değiştir'));
      await tester.pumpAndSettle();
      expect(inSheet('Yerine atanabilecekler'), findsOneWidget);
      expect(saved().assignments[3]!.nurseIds, ['n6', 'n0']);
      await tester.tap(inSheet('Hale'));
      await tester.pumpAndSettle();
      expect(saved().assignments[3]!.nurseIds, ['n6', 'n7']);
    },
  );

  testWidgets('kural bozan ekleme: uyarı verir, istenirse yine de yapar', (
    tester,
  ) async {
    await pumpRoster(
      tester,
      unavailable: {
        'n7': [3],
      },
    );
    await tester.tap(find.text('Serbest düzenleme'));
    await tester.pumpAndSettle();

    await tester.tap(cell('n7', 3));
    await tester.pumpAndSettle();
    expect(find.text('Kural ihlali'), findsOneWidget);
    expect(
      find.text(
        '• Hale istemediği güne (3 Ekim) atandı.\n\nYine de yapılsın mı?',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n0']);

    await tester.tap(cell('n7', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yine de yap'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, ['n6', 'n0', 'n7']);
    expect(find.text('Hale 3 Ekim nöbetine yazıldı.'), findsOneWidget);
  });

  testWidgets('kural bozan takas: uyarı verir, istenirse yine de yapar', (
    tester,
  ) async {
    await pumpRoster(tester);
    // Ayşe 3 ↔ Fatma 6: Ayşe 6–7, Fatma 2–3 art arda olur.
    await tester.longPress(cell('n0', 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Başka bir nöbetle takas et'));
    await tester.pumpAndSettle();
    await tester.tap(cell('n5', 6));
    await tester.pumpAndSettle();
    expect(find.text('Kural ihlali'), findsOneWidget);
    expect(find.textContaining('art arda nöbette'), findsOneWidget);
    await tester.tap(find.text('Yine de yap'));
    await tester.pumpAndSettle();
    expect(saved().assignments[3]!.nurseIds, contains('n5'));
    expect(saved().assignments[6]!.nurseIds, contains('n0'));
  });

  testWidgets('kurala uyan değişiklikte uyarı penceresi çıkmaz', (
    tester,
  ) async {
    await pumpRoster(tester);
    await tester.tap(find.text('Serbest düzenleme'));
    await tester.pumpAndSettle();
    await tester.tap(cell('n0', 3));
    await tester.pumpAndSettle();
    expect(find.text('Kural ihlali'), findsNothing);
    expect(saved().assignments[3]!.nurseIds, ['n6']);
  });

  group('basılı tut → 7A / 16B', () {
    // Sorumlu hemşire: mesai günlerinde 7A var (Ekim 2026: 7 Çarşamba,
    // 8 Perşembe).
    Future<void> addCharge() => boxes.people.put(
      'c',
      const Person(
        id: 'c',
        name: 'Sorumlu',
        role: Role.nurse,
        isChargeNurse: true,
      ),
    );

    testWidgets("24 nöbeti 7A'ya çevrilir (tek değişiklik)", (tester) async {
      await addCharge();
      await pumpRoster(tester);
      // Ayşe 7 Ekim Çarşamba 24 nöbette.
      await tester.longPress(cell('n0', 7));
      await tester.pumpAndSettle();
      await tester.tap(find.text("7A'ya çevir"));
      await tester.pumpAndSettle();
      expect(find.text('Kural ihlali'), findsNothing);
      expect(saved().assignments[7]!.nurseIds, isNot(contains('n0')));
      expect(saved().dayShiftOverrides, {7: 'n0'});
      expect(find.text("Ayşe 7 Ekim 24 yerine 7A'ya yazıldı."), findsOneWidget);
      expect(
        find.descendant(of: cell('n0', 7), matching: find.text('7A')),
        findsOneWidget,
      );
      // Geri al ikisini birden geri alır.
      await tester.tap(find.text('Geri al'));
      await tester.pumpAndSettle();
      expect(saved().assignments[7]!.nurseIds, contains('n0'));
      expect(saved().dayShiftOverrides, isEmpty);
    });

    testWidgets('boş hücreye 7A yazılır; nöbet ertesiyse uyarır', (
      tester,
    ) async {
      await addCharge();
      await pumpRoster(tester);
      // Banu 7 Ekim nöbette → 8 Ekim nöbet ertesi.
      await tester.longPress(cell('n1', 8));
      await tester.pumpAndSettle();
      expect(find.text('24 nöbet yaz'), findsOneWidget);
      await tester.tap(find.text('7A yaz'));
      await tester.pumpAndSettle();
      expect(find.text('Kural ihlali'), findsOneWidget);
      expect(find.textContaining('Banu 8 Ekim nöbet ertesi.'), findsOneWidget);
      await tester.tap(find.text('Yine de yap'));
      await tester.pumpAndSettle();
      expect(saved().dayShiftOverrides, {8: 'n1'});
      expect(saved().assignments, _rotation());
    });

    testWidgets("tekniker 16B'ye ve geri 24'e çevrilir", (tester) async {
      await pumpRoster(tester);
      // Ali 4 Ekim 24 nöbette.
      await tester.longPress(cell('t0', 4));
      await tester.pumpAndSettle();
      // Pazar da olsa 7A'ya çevrilebilir.
      expect(find.text("7A'ya çevir"), findsOneWidget);
      await tester.tap(find.text("16B'ye çevir"));
      await tester.pumpAndSettle();
      expect(saved().assignments[4]!.techId, isNull);
      expect(saved().assignments[4]!.tech16bId, 't0');
      expect(find.text("Ali 4 Ekim 16B'ye yazıldı."), findsOneWidget);
      expect(
        find.descendant(of: cell('t0', 4), matching: find.text('16B')),
        findsOneWidget,
      );

      await tester.longPress(cell('t0', 4));
      await tester.pumpAndSettle();
      await tester.tap(find.text("24'e çevir"));
      await tester.pumpAndSettle();
      expect(saved().assignments[4]!.techId, 't0');
      expect(saved().assignments[4]!.tech16bId, isNull);
      expect(find.text("Ali 4 Ekim 24'e yazıldı."), findsOneWidget);
    });

    testWidgets('boş tekniker hücresine 16B yazılır', (tester) async {
      await pumpRoster(tester);
      // 4 Ekim: Ali 24'te; Burak'a 16B.
      await tester.longPress(cell('t1', 4));
      await tester.pumpAndSettle();
      await tester.tap(find.text('16B yaz'));
      await tester.pumpAndSettle();
      expect(saved().assignments[4]!.techId, 't0');
      expect(saved().assignments[4]!.tech16bId, 't1');
    });
  });

  group('basılı tut → teknikere 7A', () {
    // Ekim 2026: 5 Pzt, 6 Sal; 3–4 hafta sonu. Can (t2): 2, 6, 10…;
    // Burak (t1): 1, 5, 9…
    testWidgets('boş hücreye 7A yazılır ve kaldırılır', (tester) async {
      await pumpRoster(tester);
      await tester.longPress(cell('t2', 5));
      await tester.pumpAndSettle();
      expect(find.text('16B yaz'), findsOneWidget);
      await tester.tap(find.text('7A yaz'));
      await tester.pumpAndSettle();
      expect(find.text('Kural ihlali'), findsNothing);
      expect(saved().techDayShifts, {
        't2': [5],
      });
      expect(find.text("Can 5 Ekim 7A'ya yazıldı."), findsOneWidget);
      expect(
        find.descendant(of: cell('t2', 5), matching: find.text('7A')),
        findsOneWidget,
      );

      await tester.longPress(cell('t2', 5));
      await tester.pumpAndSettle();
      expect(find.text('7A yaz'), findsNothing);
      await tester.tap(find.text("7A'yı kaldır"));
      await tester.pumpAndSettle();
      expect(saved().techDayShifts, isEmpty);
      expect(find.text('Can 5 Ekim 7A kaldırıldı.'), findsOneWidget);
    });

    testWidgets("nöbet 7A'ya çevrilir; geri al ikisini geri alır", (
      tester,
    ) async {
      await pumpRoster(tester);
      await tester.longPress(cell('t2', 6));
      await tester.pumpAndSettle();
      await tester.tap(find.text("7A'ya çevir"));
      await tester.pumpAndSettle();
      expect(saved().assignments[6]!.techId, isNull);
      expect(saved().techDayShifts, {
        't2': [6],
      });
      expect(
        find.text("Can 6 Ekim nöbet yerine 7A'ya yazıldı."),
        findsOneWidget,
      );
      await tester.tap(find.text('Geri al'));
      await tester.pumpAndSettle();
      expect(saved().assignments[6]!.techId, 't2');
      expect(saved().techDayShifts, isEmpty);
    });

    testWidgets('24 nöbet ertesi 7A uyarır; hafta sonu seçenek yok', (
      tester,
    ) async {
      await pumpRoster(tester);
      // Burak 5 Ekim 24 nöbette → 6 Ekim nöbet ertesi.
      await tester.longPress(cell('t1', 6));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7A yaz'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Burak 6 Ekim nöbet ertesi.'), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(saved().techDayShifts, isEmpty);

      // 4 Ekim Pazar: 7A da yazılabilir.
      await tester.longPress(cell('t3', 4));
      await tester.pumpAndSettle();
      expect(find.text('16B yaz'), findsOneWidget);
      expect(find.text('7A yaz'), findsOneWidget);
    });

    testWidgets("7A'lı güne 24 yazılınca 7A düşer", (tester) async {
      // 5 Ekim'in tekniker koltuğu boş.
      final rotation = _rotation();
      await boxes.monthPlans.put(
        '2026-10',
        MonthPlan(
          year: 2026,
          month: 10,
          assignments: {
            ...rotation,
            5: DayAssignment(day: 5, nurseIds: rotation[5]!.nurseIds),
          },
          techDayShifts: const {
            't2': [5],
          },
        ),
      );
      tester.view.physicalSize = const Size(3400, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...boxOverrides(boxes),
            todayProvider.overrideWithValue(DateTime(2026, 10, 11)),
          ],
          child: const MaterialApp(home: RosterPage(freeEdit: true)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: cell('t2', 5), matching: find.text('7A')),
        findsOneWidget,
      );
      // Serbest düzenlemede 7A hücresine dokununca 7A kalkar, bir daha
      // dokununca 24 yazılır (Can 6'sında da nöbetçi: art arda uyarısı
      // onaylanır).
      await tester.tap(cell('t2', 5));
      await tester.pumpAndSettle();
      expect(saved().techDayShifts, isEmpty);
      await tester.tap(cell('t2', 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yine de yap'));
      await tester.pumpAndSettle();
      expect(saved().assignments[5]!.personIds, contains('t2'));
      expect(saved().techDayShifts, isEmpty);
    });
  });

  group('dokununca 7A seçeneği', () {
    testWidgets('tekniker: boş hücrede 7A yaz, 7A hücresinde kaldır', (
      tester,
    ) async {
      await pumpRoster(tester);
      await tester.tap(cell('t2', 5));
      await tester.pumpAndSettle();
      expect(inSheet('Bu güne ata'), findsOneWidget);
      await tester.tap(inSheet('7A yaz'));
      await tester.pumpAndSettle();
      expect(sheet(), findsNothing);
      expect(saved().techDayShifts, {
        't2': [5],
      });
      expect(saved().assignments, _rotation());

      await tester.tap(cell('t2', 5));
      await tester.pumpAndSettle();
      expect(inSheet('7A yaz'), findsNothing);
      await tester.tap(inSheet("7A'yı kaldır"));
      await tester.pumpAndSettle();
      expect(saved().techDayShifts, isEmpty);
    });

    testWidgets("tekniker: nöbetteki hücrede 7A'ya çevir; hafta sonu yok", (
      tester,
    ) async {
      await pumpRoster(tester);
      await tester.tap(cell('t2', 6));
      await tester.pumpAndSettle();
      expect(inSheet('Nöbeti kaldır'), findsOneWidget);
      await tester.tap(inSheet("7A'ya çevir"));
      await tester.pumpAndSettle();
      expect(saved().assignments[6]!.techId, isNull);
      expect(saved().techDayShifts, {
        't2': [6],
      });

      // 4 Ekim Pazar: 7A seçeneği de var.
      await tester.tap(cell('t3', 4));
      await tester.pumpAndSettle();
      expect(inSheet('Bu güne ata'), findsOneWidget);
      expect(inSheet('7A yaz'), findsOneWidget);
    });

    testWidgets('hemşire: sorumlu hemşire varken boş hücrede 7A yaz', (
      tester,
    ) async {
      await boxes.people.put(
        'c',
        const Person(
          id: 'c',
          name: 'Sorumlu',
          role: Role.nurse,
          isChargeNurse: true,
        ),
      );
      await pumpRoster(tester);
      // Ayşe 8 Ekim Perşembe boş (7'sinde nöbet → nöbet ertesi uyarısı).
      await tester.tap(cell('n0', 8));
      await tester.pumpAndSettle();
      await tester.tap(inSheet('7A yaz'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ayşe 8 Ekim nöbet ertesi.'), findsOneWidget);
      await tester.tap(find.text('Yine de yap'));
      await tester.pumpAndSettle();
      expect(saved().dayShiftOverrides, {8: 'n0'});
    });
  });

  testWidgets('hemşireye sorumlunun 7A\'sına ek 7A yazılır ve kaldırılır', (
    tester,
  ) async {
    await boxes.people.put(
      'c',
      const Person(
        id: 'c',
        name: 'Sorumlu',
        role: Role.nurse,
        isChargeNurse: true,
      ),
    );
    await pumpRoster(tester);
    Finder sevenA(String id, int d) =>
        find.descendant(of: cell(id, d), matching: find.text('7A'));
    // 16 Ekim Cuma: sorumlu 7A'da; Ayşe boş.
    expect(sevenA('c', 16), findsOneWidget);
    await tester.tap(cell('n0', 16));
    await tester.pumpAndSettle();
    await tester.tap(inSheet('Ek 7A yaz'));
    await tester.pumpAndSettle();
    expect(saved().techDayShifts, {
      'n0': [16],
    });
    expect(saved().dayShiftOverrides, isEmpty);
    // Aynı gün iki 7A.
    expect(sevenA('c', 16), findsOneWidget);
    expect(sevenA('n0', 16), findsOneWidget);

    // Ek 7A hücresinde kaldır.
    await tester.tap(cell('n0', 16));
    await tester.pumpAndSettle();
    await tester.tap(inSheet("7A'yı kaldır"));
    await tester.pumpAndSettle();
    expect(saved().techDayShifts, isEmpty);
    expect(sevenA('n0', 16), findsNothing);
    expect(sevenA('c', 16), findsOneWidget);
  });

  testWidgets('serbest düzenlemede otomatik 7A silinebilir', (tester) async {
    await boxes.people.put(
      'c',
      const Person(
        id: 'c',
        name: 'Sorumlu',
        role: Role.nurse,
        isChargeNurse: true,
      ),
    );
    await pumpRoster(tester);
    await tester.tap(find.text('Serbest düzenleme'));
    await tester.pumpAndSettle();
    // 7A hücresi nöbete çevrilmez; 7A seçenekleri açılır.
    await tester.tap(cell('c', 15));
    await tester.pumpAndSettle();
    await tester.tap(find.text("7A'yı sil"));
    await tester.pumpAndSettle();
    expect(saved().dayShiftOverrides, {15: ''});
    expect(saved().assignments[15]!.includes('c'), isFalse);
  });

  testWidgets("otomatik 7A silinir; geri alınabilir", (tester) async {
    await boxes.people.put(
      'c',
      const Person(
        id: 'c',
        name: 'Sorumlu',
        role: Role.nurse,
        isChargeNurse: true,
      ),
    );
    await pumpRoster(tester);
    Finder sevenA(String id, int d) =>
        find.descendant(of: cell(id, d), matching: find.text('7A'));
    // Sorumlu 15 Ekim Perşembe 7A'da (kendiliğinden).
    expect(sevenA('c', 15), findsOneWidget);
    await tester.tap(cell('c', 15));
    await tester.pumpAndSettle();
    await tester.tap(find.text("7A'yı sil"));
    await tester.pumpAndSettle();
    expect(saved().dayShiftOverrides, {15: ''});
    expect(sevenA('c', 15), findsNothing);
    expect(find.text('Sorumlu 15 Ekim 7A silindi.'), findsOneWidget);
    // Başka günler etkilenmez.
    expect(sevenA('c', 16), findsOneWidget);

    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(saved().dayShiftOverrides, isEmpty);
    expect(sevenA('c', 15), findsOneWidget);
  });

  testWidgets('kural ihlalleri düğmeyle açılır; kapalıyken uyarı ve sayı', (
    tester,
  ) async {
    await pumpRoster(
      tester,
      unavailable: {
        'n0': [3],
      },
    );
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('violations-toggle'));
    // Kapalı: yalnız uyarı işaretli düğme ve sayı.
    expect(
      find.descendant(of: toggle, matching: find.text('Kural ihlalleri (1)')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: toggle,
        matching: find.byIcon(Icons.warning_amber_rounded),
      ),
      findsOneWidget,
    );
    expect(find.text('• Ayşe istemediği güne (3 Ekim) atandı.'), findsNothing);

    await openViolations(tester);
    expect(
      find.text('• Ayşe istemediği güne (3 Ekim) atandı.'),
      findsOneWidget,
    );
    await openViolations(tester);
    expect(find.text('• Ayşe istemediği güne (3 Ekim) atandı.'), findsNothing);
  });

  group('yeniden oluşturmadan önce elle yapılanlar', () {
    testWidgets('elle değişiklik yoksa doğrudan mod sorulur', (tester) async {
      await pumpRoster(tester);
      await tester.tap(find.byTooltip('Yeniden oluştur'));
      await tester.pumpAndSettle();
      expect(find.text('Elle yapılanlar silinecek'), findsNothing);
      expect(find.text('Liste kimler için?'), findsOneWidget);
    });

    testWidgets('elle değişiklik varsa uyarır; düzelt ya da yine de oluştur', (
      tester,
    ) async {
      await pumpRoster(tester);
      // Elle değişiklik: Ayşe'nin 3 Ekim nöbeti silinir.
      await tester.longPress(cell('n0', 3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sil'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Yeniden oluştur'));
      await tester.pumpAndSettle();
      expect(find.text('Elle yapılanlar silinecek'), findsOneWidget);
      expect(
        find.textContaining(
          'elle yapılmış 1 değişiklik var:\n• 3 Ekim: Ayşe '
          'çıkarıldı',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(saved().assignments[3]!.nurseIds, ['n6']);

      // Kurallara göre düzelt: liste baştan kurulmaz, boş koltuk dolar.
      await tester.tap(find.byTooltip('Yeniden oluştur'));
      await tester.pumpAndSettle();
      // Sayfadaki aynı adlı düğme değil, penceredeki.
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Kurallara göre düzelt'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('elle yapılanlar korundu'), findsOneWidget);
      expect(find.text('Liste kimler için?'), findsNothing);
      expect(saved().assignments[3]!.nurseIds, hasLength(2));
      expect(saved().assignments[3]!.nurseIds, isNot(contains('n0')));

      // Yine de oluştur: her zamanki akış (mod sorusu).
      await tester.tap(find.byTooltip('Yeniden oluştur'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yine de oluştur'));
      await tester.pumpAndSettle();
      expect(find.text('Liste kimler için?'), findsOneWidget);
    });

    testWidgets("Excel'den alınan liste için daha güçlü uyarı", (tester) async {
      await pumpRoster(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(RosterPage)),
      );
      await container
          .read(monthPlanProvider.notifier)
          .startEmptyRoster(nurseOnly: false);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Yeniden oluştur'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining("elle girildi ya da Excel'den alındı"),
        findsOneWidget,
      );
    });
  });
}
