import 'engine.dart';

/// What the engine reports. The real one shows system notifications.
class Notifier {
  void transferDone(String shoot, int safe, int onlyOnCard) {}
  void cardCanBeUnplugged() {}
  void uploadStuck(Trouble reason) {}
  void analysisDone() {}
  void exportReady() {}

  /// Number of files left to send, or null when there is nothing to do.
  Future<void> progress(int? left) async {}
}
