import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// The app's notion of "now", used for every expiry calculation.
///
/// - In Stage 2 it will be corrected with the Firestore server time, so a
///   wrong phone clock cannot keep an expired label visible.
/// - In demo mode, [advanceOneDay] simulates the passing of time
///   (the "⏩ نهار زايد" button of the design reference).
///
/// It also ticks every minute so remaining-time badges stay up to date.
class AppClock extends ChangeNotifier {
  AppClock() {
    _ticker = Stream.periodic(const Duration(minutes: 1)).listen((_) {
      notifyListeners();
    });
  }

  late final StreamSubscription<void> _ticker;
  Duration _offset = Duration.zero;

  DateTime now() => DateTime.now().add(_offset);

  /// Server time minus device time (set from Firestore in Stage 2).
  void setServerOffset(Duration offset) {
    _offset = offset;
    notifyListeners();
  }

  void advanceOneDay() {
    _offset += const Duration(days: 1);
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }
}
