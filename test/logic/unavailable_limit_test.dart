import 'package:flutter_test/flutter_test.dart';
import 'package:nobet_listesi/logic/request_parser.dart';
import 'package:nobet_listesi/logic/unavailable_limit.dart';
import 'package:nobet_listesi/models/models.dart';

void main() {
  test('sınır 0 ise hiç aşılmaz', () {
    expect(UnavailableLimit.exceeds(30, 0), isFalse);
    expect(UnavailableLimit.wouldExceed(30, 0), isFalse);
    expect(UnavailableLimit.counter(4, 0), '4');
  });

  test('sınır ve bir gün daha', () {
    expect(UnavailableLimit.exceeds(5, 5), isFalse);
    expect(UnavailableLimit.exceeds(6, 5), isTrue);
    expect(UnavailableLimit.wouldExceed(4, 5), isFalse);
    expect(UnavailableLimit.wouldExceed(5, 5), isTrue);
    expect(UnavailableLimit.counter(6, 5), '6/5');
  });

  test('sınırı aşanlar; tekrar eden gün bir sayılır', () {
    expect(
      UnavailableLimit.overLimit({
        'a': [1, 2, 3],
        'b': [1, 2, 2],
        'c': [],
      }, 2),
      {'a': 3},
    );
  });

  test('istekler eklenince mevcutlarla birlikte sayılır', () {
    const plan = MonthPlan(
      year: 2027,
      month: 1,
      unavailableDays: {
        'a': [1, 2],
        'b': [1],
      },
    );
    final over = UnavailableLimit.afterRequests(plan, {
      'a': const PersonRequest(unavailable: {2, 3, 4}),
      'b': const PersonRequest(unavailable: {5}),
      'c': const PersonRequest(unavailable: {1, 2, 3, 4}),
    }, 3);
    expect(over, {'a': 4, 'c': 4});
  });
}
