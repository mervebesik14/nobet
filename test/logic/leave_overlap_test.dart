import 'package:flutter_test/flutter_test.dart';
import 'package:nobet_listesi/logic/leave_overlap.dart';
import 'package:nobet_listesi/models/models.dart';

void main() {
  const people = [
    Person(id: 'a', name: 'Ayşe', role: Role.nurse),
    Person(id: 'b', name: 'Banu', role: Role.nurse),
    Person(id: 'c', name: 'Cemile', role: Role.nurse),
    Person(id: 't', name: 'Ali', role: Role.radiologyTech),
  ];

  final plans = [
    const MonthPlan(
      year: 2027,
      month: 1,
      annualLeave: {
        'b': [29, 30, 31],
        't': [29, 30],
      },
      sickLeave: {
        'c': [30],
      },
    ),
    const MonthPlan(
      year: 2027,
      month: 2,
      annualLeave: {
        'b': [1, 2],
      },
      radiationLeave: {
        'c': [5],
      },
    ),
  ];

  group('byDay', () {
    test('ay sınırını aşan aralık, türler ve rol süzgeci', () {
      final map = LeaveOverlap.byDay(
        plans: plans,
        from: DateTime(2027, 1, 30),
        to: DateTime(2027, 2, 5),
        people: people.where((p) => p.role == Role.nurse),
      );
      expect(map[DateTime(2027, 1, 30)], [
        const LeaveEntry('b', LeaveType.annual),
        const LeaveEntry('c', LeaveType.sick),
      ]);
      expect(map[DateTime(2027, 2, 2)], [
        const LeaveEntry('b', LeaveType.annual),
      ]);
      expect(map.containsKey(DateTime(2027, 2, 3)), isFalse);
      expect(map[DateTime(2027, 2, 5)], [
        const LeaveEntry('c', LeaveType.radiation),
      ]);
      expect(map.containsKey(DateTime(2027, 1, 29)), isFalse);
    });

    test('aynı gün iki türde girilen kişi bir kez sayılır', () {
      final map = LeaveOverlap.forYear(
        year: 2027,
        plans: const [
          MonthPlan(
            year: 2027,
            month: 3,
            annualLeave: {
              'a': [4],
            },
            sickLeave: {
              'a': [4],
            },
          ),
        ],
      );
      expect(map[DateTime(2027, 3, 4)], hasLength(1));
    });

    test('en kalabalık günler', () {
      final map = LeaveOverlap.forYear(year: 2027, plans: plans);
      final top = LeaveOverlap.busiest(map);
      expect(top.first.key, DateTime(2027, 1, 30));
      expect(top.first.value, hasLength(3)); // Banu, Cemile, Ali
      expect(top.map((e) => e.key), [
        DateTime(2027, 1, 30),
        DateTime(2027, 1, 29),
      ]);
    });
  });

  group('clashes', () {
    test('aynı roldeki izinler çakışma olarak gruplanır', () {
      final r = LeaveOverlap.clashes(
        personId: 'a',
        start: DateTime(2027, 1, 28),
        end: DateTime(2027, 2, 6),
        plans: plans,
        people: people,
      );
      expect(r.clashes, hasLength(2));
      final first = r.clashes.first;
      expect(first.start, DateTime(2027, 1, 29));
      expect(first.end, DateTime(2027, 2, 2));
      expect(first.others.keys.toSet(), {'b', 'c'});
      expect(first.maxOnLeave, 3);
      expect(r.clashes.last.start, DateTime(2027, 2, 5));
      expect(r.overLimit, isFalse);
      expect(
        r.lines.first,
        startsWith('29 Ocak – 2 Şubat: Banu (Y.İ.), Cemile (R.) de izinde'),
      );
      expect(r.lines.first, contains('en kalabalık gün 3 hemşire izinli'));
      // Teknikerin izni hemşireyle çakışma sayılmaz.
      expect(r.lines.join(), isNot(contains('Ali')));
    });

    test('sınır aşılınca günler verilir', () {
      final r = LeaveOverlap.clashes(
        personId: 'a',
        start: DateTime(2027, 1, 29),
        end: DateTime(2027, 1, 31),
        plans: plans,
        people: people,
        limit: 2,
      );
      expect(r.overLimitDays, [DateTime(2027, 1, 30)]);
      expect(
        r.lines.last,
        'Sınır aşılıyor: 30 Ocak izinli hemşire sayısı en fazla 2 olmalı.',
      );
    });

    test('çakışma yoksa boş', () {
      final r = LeaveOverlap.clashes(
        personId: 't',
        start: DateTime(2027, 2, 1),
        end: DateTime(2027, 2, 10),
        plans: plans,
        people: people,
        limit: 1,
      );
      expect(r.isEmpty, isTrue);
      expect(r.lines, isEmpty);
    });

    test('metin biçimleri', () {
      expect(
        LeaveOverlap.rangeText(DateTime(2027, 1, 7), DateTime(2027, 1, 7)),
        '7 Ocak',
      );
      expect(
        LeaveOverlap.daysText([
          DateTime(2027, 1, 8),
          DateTime(2027, 1, 9),
          DateTime(2027, 2, 2),
        ]),
        '8, 9 Ocak ve 2 Şubat',
      );
    });
  });
}
