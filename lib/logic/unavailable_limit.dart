import '../models/models.dart';
import 'request_parser.dart';

/// Kişi başı istenmeyen gün sınırı (saf Dart). Herkesin isteği eşit
/// ağırlıkta olsun diye bir ayda en fazla [limit] istenmeyen gün; 0 = sınır
/// yok. Yalnız istenmeyen günler sayılır (izin, tercih sayılmaz). Kesin
/// değil: aşılınca uyarı çıkar, kullanıcı yine de ekleyebilir.
class UnavailableLimit {
  const UnavailableLimit._();

  /// [count] gün sınırı aşıyor mu?
  static bool exceeds(int count, int limit) => limit > 0 && count > limit;

  /// Bir gün daha eklenirse sınır aşılır mı?
  static bool wouldExceed(int count, int limit) => exceeds(count + 1, limit);

  /// Sınırı aşanlar: kişi kimliği → istenmeyen gün sayısı.
  static Map<String, int> overLimit(
    Map<String, Iterable<int>> unavailable,
    int limit,
  ) => {
    for (final e in unavailable.entries)
      if (exceeds(e.value.toSet().length, limit)) e.key: e.value.toSet().length,
  };

  /// Okunan istekler eklenince sınırı aşacaklar: kişi kimliği → eklendikten
  /// sonraki istenmeyen gün sayısı (mevcutlar dahil).
  static Map<String, int> afterRequests(
    MonthPlan plan,
    Map<String, PersonRequest> requests,
    int limit,
  ) => overLimit({
    for (final e in requests.entries)
      e.key: {...plan.unavailableDaysOf(e.key), ...e.value.unavailable},
  }, limit);

  /// "6/5" gibi sayaç; sınır yoksa yalnız sayı.
  static String counter(int count, int limit) =>
      limit > 0 ? '$count/$limit' : '$count';
}
