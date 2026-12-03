import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';

/// Kişi başı bir ayda en fazla istenmeyen gün (0 = sınır yok);
/// `app_meta` unavailableLimit.
class UnavailableLimitNotifier extends Notifier<int> {
  static const _key = 'unavailableLimit';

  @override
  int build() => switch (ref.watch(hiveBoxesProvider).meta.get(_key)) {
    final int v => v,
    _ => 0,
  };

  Future<void> set(int value) async {
    state = value;
    await ref.read(hiveBoxesProvider).meta.put(_key, value);
  }
}

final unavailableLimitProvider =
    NotifierProvider<UnavailableLimitNotifier, int>(
      UnavailableLimitNotifier.new,
    );
