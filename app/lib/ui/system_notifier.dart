import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core/engine.dart';
import '../core/i18n.dart';
import '../core/notifier.dart';
import '../core/source.dart';
import '../core/store.dart';

/// System notifications. Each kind can be turned off in the settings.
class SystemNotifier extends Notifier {
  SystemNotifier._(this._store, this._plugin);

  static Future<SystemNotifier> create(Store store) async {
    final plugin = FlutterLocalNotificationsPlugin();
    try {
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          linux: LinuxInitializationSettings(defaultActionName: 'Marawder'),
          windows: WindowsInitializationSettings(
            appName: 'Marawder',
            appUserModelId: 'app.marawder',
            guid: '6f0f2a52-6a53-4a0e-9c0d-0f4f3b7f9f11',
          ),
        ),
      );
      return SystemNotifier._(store, plugin);
    } catch (_) {
      // A desktop without a notification service: the app works without.
      return SystemNotifier._(store, null);
    }
  }

  final Store _store;
  final FlutterLocalNotificationsPlugin? _plugin;
  int _id = 100;

  Future<void> _show(String setting, String title, String body) async {
    if (_store.setting(setting) == '0') return;
    try {
      await _plugin?.show(
        id: _id++,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'events',
            tr('Events'),
            importance: Importance.high,
            priority: Priority.high,
          ),
          linux: const LinuxNotificationDetails(),
          windows: const WindowsNotificationDetails(),
        ),
      );
    } catch (_) {
      // Never let a notification stop an upload.
    }
  }

  @override
  void transferDone(String shoot, int safe, int onlyOnCard) => onlyOnCard == 0
      ? _show(
          'notify_safe',
          tr('Your card is safe to format'),
          tr('{name}: {n} photos are on the server, checked one by one.', {
            'name': shoot,
            'n': safe,
          }),
        )
      : _show(
          'notify_safe',
          tr('Kept photos are on the server'),
          tr('{name}: {n} photos are safe, {m} exist only on the card.', {
            'name': shoot,
            'n': safe,
            'm': onlyOnCard,
          }),
        );

  @override
  void cardCanBeUnplugged() => _show(
    'notify_safe',
    tr('You can unplug the card'),
    tr('Its photos are copied on this device. Do not format it yet.'),
  );

  @override
  void uploadStuck(Trouble reason) =>
      _show('notify_stuck', tr('Upload stuck'), troubleText(reason));

  @override
  void analysisDone() => _show(
    'notify_analysis',
    tr('Analysis finished'),
    tr('Suggestions are ready for the whole shoot.'),
  );

  @override
  void exportReady() => _show(
    'notify_export',
    tr('Export ready'),
    tr('Open the summary of the shoot to see the result.'),
  );

  @override
  Future<void> progress(int? left) async {
    if (!Platform.isAndroid) return;
    try {
      await platformChannel.invokeMethod<void>(
        'keepAlive',
        left == null
            ? null
            : {
                'title': tr('Marawder is working'),
                'text': left == 0
                    ? tr('Reading the photos')
                    : tr('{n} files left to send', {'n': left}),
                'channel': tr('Progress'),
              },
      );
    } catch (_) {
      // Refused in the background by recent Android versions: carry on.
    }
  }
}

String troubleText(Trouble trouble) => tr(switch (trouble) {
  Trouble.none => 'Everything is up to date',
  Trouble.offline => 'The server cannot be reached. Sorting goes on, sending resumes on its own.',
  Trouble.loggedOut => 'This device was disconnected from the server.',
  Trouble.cardMissing => 'Plug the card back in to go on.',
  Trouble.serverDiskFull => 'The disk of the server is full.',
  Trouble.serverError => 'The server answered with an error.',
});
