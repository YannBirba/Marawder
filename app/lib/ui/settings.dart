import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'app.dart';
import 'home.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final library = app.library;
    Widget toggle(String key, String title, [String? text]) => SwitchListTile(
      value: app.flag(key),
      onChanged: (v) => app.setFlag(key, v),
      title: Text(title),
      subtitle: text == null ? null : Text(text),
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Settings'))),
      body: Column720(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            heading(tr('Sorting')),
            toggle(
              'suggestions',
              tr('Show suggestions'),
              tr(
                'Points out blurry or dark photos and closed eyes. You decide.',
              ),
            ),
            ListTile(
              title: Text(tr('Start a new shoot after a pause of')),
              trailing: DropdownButton<int>(
                value: app.pauseHours,
                items: [
                  for (final h in [1, 2, 3, 6, 12])
                    DropdownMenuItem(
                      value: h,
                      child: Text(tr('{n} h', {'n': h})),
                    ),
                ],
                onChanged: (v) => app.changeSetting('pause', '$v'),
              ),
            ),
            if (library != null && library.isOwner)
              ListTile(
                title: Text(tr('Trash')),
                subtitle: Text(
                  tr('{n} photos', {'n': app.store.trashed(library.id).length}),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => TrashScreen(library)),
                ),
              ),
            if (!app.isDemo) ...[
              heading(tr('Notifications')),
              toggle('notify_safe', tr('Card safe to format')),
              toggle('notify_stuck', tr('Upload stuck')),
              toggle('notify_analysis', tr('Analysis finished')),
              toggle('notify_export', tr('Export ready')),
            ],
            heading(tr('This device')),
            if (Platform.isAndroid)
              toggle(
                'vibrations',
                tr('Vibrations'),
                tr('Feel the wax give way and the photos resist.'),
              ),
            ListTile(
              title: Text(tr('Language')),
              trailing: DropdownButton<String>(
                value: app.store.setting('language') ?? '',
                items: [
                  DropdownMenuItem(value: '', child: Text(tr('Automatic'))),
                  const DropdownMenuItem(value: 'en', child: Text('English')),
                  const DropdownMenuItem(value: 'fr', child: Text('Français')),
                ],
                onChanged: (v) =>
                    app.changeSetting('language', v == '' ? null : v),
              ),
            ),
            FutureBuilder(
              future: app.previews.size(),
              builder: (context, size) => ListTile(
                title: Text(tr('Previews on this device')),
                subtitle: Text(size.hasData ? bytes(size.data!) : '…'),
                trailing: TextButton(
                  // Those not sent yet are still needed.
                  onPressed: app.engine.busy
                      ? null
                      : () async {
                          await app.previews.clear();
                          app.changeSetting('cleared', '1');
                        },
                  child: Text(tr('Empty')),
                ),
              ),
            ),
            if (app.isDemo)
              ListTile(
                title: Text(tr('Demo')),
                subtitle: Text(tr('Photos: NASA')),
                trailing: TextButton(
                  onPressed: () => leaveDemo(context),
                  child: Text(tr('Leave')),
                ),
              )
            else
              ListTile(
                title: Text(tr('Server')),
                subtitle: Text(app.store.setting('server') ?? ''),
                trailing: TextButton(
                  child: Text(tr('Disconnect')),
                  onPressed: () async {
                    final left = app.store.outstanding().files;
                    final navigator = Navigator.of(context);
                    if (!await confirm(
                      context,
                      tr('Disconnect this device?'),
                      left > 0
                          ? tr(
                              '{n} files are not on the server yet. You will have to import them again from the card.',
                              {'n': left},
                            )
                          : tr(
                              'Everything is on the server. Nothing will be lost.',
                            ),
                      tr('Disconnect'),
                    )) {
                      return;
                    }
                    await app.disconnect();
                    navigator.popUntil((r) => r.isFirst);
                  },
                ),
              ),
            ListTile(
              title: Text(tr('Licenses')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Marawder',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TrashScreen extends StatelessWidget {
  const TrashScreen(this.library, {super.key});

  final Library library;

  Future<void> _restore(BuildContext context, List<Photo> photos) async {
    final app = App.read(context);
    try {
      final ids = [for (final p in photos) p.id];
      if (app.isDemo) {
        app.store.setState(ids, 'announced');
      } else {
        await app.api.post('libraries/${library.id}/restore', {
          'photo_ids': ids,
        });
      }
      app.refresh();
      if (context.mounted) {
        say(context, tr('{n} photos restored.', {'n': photos.length}));
      }
    } catch (e) {
      if (context.mounted) say(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = App.of(context).store.trashed(library.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Trash')),
        actions: [
          TextButton(
            onPressed: photos.isEmpty ? null : () => _restore(context, photos),
            child: Text(tr('Restore all')),
          ),
        ],
      ),
      body: photos.isEmpty
          ? Center(child: Text(tr('The trash is empty.')))
          : Column720(
              child: ListView.builder(
                itemCount: photos.length,
                itemBuilder: (context, i) => ListTile(
                  leading: SizedBox(
                    width: 72,
                    height: 48,
                    child: ColoredBox(
                      color: Hue.night,
                      child: PreviewImage(photos[i]),
                    ),
                  ),
                  title: Text(photos[i].name),
                  trailing: TextButton(
                    onPressed: () => _restore(context, [photos[i]]),
                    child: Text(tr('Restore')),
                  ),
                ),
              ),
            ),
    );
  }
}
