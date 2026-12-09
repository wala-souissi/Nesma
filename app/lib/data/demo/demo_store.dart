import 'dart:async';

import '../../models/app_user.dart';
import '../../models/harvest_label.dart';
import '../../models/harvest_record.dart';
import 'demo_data.dart';

/// In-memory database used only in demo mode. It is never mixed with
/// Firebase data: the demo repositories are the only code that touches it.
class DemoStore {
  DemoStore() {
    final seed = DemoData.build(DateTime.now());
    users.addAll({for (final u in seed.users) u.uid: u});
    passwords.addAll(seed.passwords);
    harvests.addAll(seed.harvests);
    labels.addAll(seed.labels);
    carts.addAll(seed.carts);
  }

  final Map<String, AppUser> users = {};

  /// email -> password (demo only, never do this with real accounts).
  final Map<String, String> passwords = {};
  final List<HarvestRecord> harvests = [];
  final List<HarvestLabel> labels = [];

  /// cartId -> farmer uid (null = registered but not linked yet).
  final Map<String, String?> carts = {};

  final _changes = StreamController<void>.broadcast();

  void notifyChanged() => _changes.add(null);

  /// Emits [read] now and again after every change.
  Stream<T> watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }
}
