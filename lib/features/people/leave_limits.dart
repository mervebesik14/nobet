import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../models/models.dart';

/// Rol → aynı gün en fazla izinli kişi sayısı (0 = sınır yok). İzin
/// eklerken aşılırsa uyarı çıkar; izin haritasında o günler kırmızıdır.
/// `app_meta` `leaveLimit.<rol>` altında saklanır.
class LeaveLimitsNotifier extends Notifier<Map<Role, int>> {
  static String _key(Role r) => 'leaveLimit.${r.name}';

  @override
  Map<Role, int> build() {
    final meta = ref.watch(hiveBoxesProvider).meta;
    return {
      for (final r in Role.values)
        r: switch (meta.get(_key(r))) {
          final int v => v,
          _ => 0,
        },
    };
  }

  Future<void> set(Role role, int value) async {
    state = {...state, role: value};
    await ref.read(hiveBoxesProvider).meta.put(_key(role), value);
  }
}

final leaveLimitsProvider =
    NotifierProvider<LeaveLimitsNotifier, Map<Role, int>>(
      LeaveLimitsNotifier.new,
    );
