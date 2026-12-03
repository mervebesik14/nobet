import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nobet_listesi/logic/day_shift_planner.dart';
import 'package:nobet_listesi/logic/home_widget_data.dart';
import 'package:nobet_listesi/models/models.dart';

void main() {
  const people = [
    Person(id: 'a', name: 'Ayşe Yılmaz', role: Role.nurse),
    Person(id: 'b', name: 'Banu Kaya', role: Role.nurse),
    Person(id: 'c', name: 'Ayşe Demir', role: Role.nurse),
    Person(id: 'n', name: 'Nur', role: Role.nurse),
    Person(id: 't', name: 'Ali Can', role: Role.radiologyTech),
    Person(id: 'u', name: 'Umut', role: Role.radiologyTech),
    Person(id: 'v', name: 'Veli', role: Role.radiologyTech),
    Person(id: 'w', name: 'Zeki', role: Role.radiologyTech),
  ];

  final plans = [
    const MonthPlan(
      year: 2026,
      month: 12,
      assignments: {
        31: DayAssignment(
          day: 31,
          nurseIds: ['a', 'b'],
          shift16aIds: ['b'],
          techId: 't',
          tech16bId: 'u',
          extraTechIds: ['v'],
          customShifts: {'v': '19A'},
          extraShifts: {'c': '4A'},
        ),
      },
    ),
  ];

  List<DayShift> sevens(MonthPlan plan) => const [
    DayShift(day: 31, personId: 'n', hours: 7, isSubstitute: false),
    // Nöbetteki kişinin 7A'sı yazılmaz.
    DayShift(day: 31, personId: 'a', hours: 7, isSubstitute: false),
    // Teknikerin 7A'sı tekniker grubunda.
    DayShift(day: 31, personId: 'w', hours: 7, isSubstitute: false),
  ];

  test('günler, kodlar, kısa adlar, benim vardiyam', () {
    final days = HomeWidgetData.build(
      from: DateTime(2026, 12, 31),
      plans: plans,
      people: people,
      dayShiftsOf: sevens,
      selfId: 'b',
      days: 2,
    );
    expect(days, hasLength(2));
    final d = days.first;
    expect(d.hasRoster, isTrue);
    // Banu (kendisi) listede yok: rozetle gösterilir.
    expect(d.nurses, const [
      WidgetPerson('Ayşe Y.'),
      WidgetPerson('Nur', '7A'),
      WidgetPerson('Ayşe D.', '4A'),
    ]);
    expect(d.techs, const [
      WidgetPerson('Ali'),
      WidgetPerson('Veli', '19A'),
      WidgetPerson('Umut', '16B'),
      WidgetPerson('Zeki', '7A'),
    ]);
    expect(d.myShift, '16A');
    // Ertesi ay listesi yok.
    expect(days.last.date, DateTime(2027, 1, 1));
    expect(days.last.hasRoster, isFalse);
  });

  test('7A ve ek mesai nöbet değil, gündüz vardiyası', () {
    List<WidgetDay> f(String id) => HomeWidgetData.build(
      from: DateTime(2026, 12, 31),
      plans: plans,
      people: people,
      dayShiftsOf: sevens,
      selfId: id,
      days: 1,
    );
    // 7A ve ek mesai nöbet sayılmaz: ayrı alanda.
    expect(f('n').single.myShift, isNull);
    expect(f('n').single.myDayShift, '7A');
    expect(f('c').single.myShift, isNull);
    expect(f('c').single.myDayShift, '4A');
    expect(f('u').single.myShift, '16B');
    expect(f('u').single.myDayShift, isNull);
    expect(f('n').single.toJson(), containsPair('g', '7A'));
    expect(f('n').single.toJson().containsKey('m'), isFalse);
  });

  test('kendisi 7A ise de listede yok', () {
    final d = HomeWidgetData.build(
      from: DateTime(2026, 12, 31),
      plans: plans,
      people: people,
      dayShiftsOf: sevens,
      selfId: 'w',
      days: 1,
    ).single;
    expect(d.myDayShift, '7A');
    expect(d.techs.map((p) => p.name), ['Ali', 'Veli', 'Umut']);
  });

  test('JSON', () {
    final days = HomeWidgetData.build(
      from: DateTime(2026, 12, 31),
      plans: plans,
      people: people,
      dayShiftsOf: sevens,
      days: 2,
    );
    final json =
        jsonDecode(HomeWidgetData.encode(days, selfName: 'Banu'))
            as Map<String, Object?>;
    expect(json['self'], 'Banu');
    final list = json['days']! as List;
    expect(list.first, {
      'd': '2026-12-31',
      'r': true,
      'n': [
        {'p': 'Ayşe Y.'},
        {'p': 'Banu', 'c': '16A'},
        {'p': 'Nur', 'c': '7A'},
        {'p': 'Ayşe D.', 'c': '4A'},
      ],
      't': [
        {'p': 'Ali'},
        {'p': 'Veli', 'c': '19A'},
        {'p': 'Umut', 'c': '16B'},
        {'p': 'Zeki', 'c': '7A'},
      ],
    });
    expect(list.last, {
      'd': '2027-01-01',
      'r': false,
      'n': <Object>[],
      't': <Object>[],
    });
  });

  test('kısa adlar: aynı ilk ad soyad harfiyle', () {
    final names = HomeWidgetData.shortNames(people);
    expect(names.values, containsAll(['Ayşe Y.', 'Ayşe D.', 'Banu']));
  });
}
