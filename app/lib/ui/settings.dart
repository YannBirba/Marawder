import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'app.dart';
import 'home.dart';
import 'theme.dart';
import 'widgets.dart';
import 'paper.dart';
import 'penned.dart';
import 'sign.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final library = app.library;
    Widget toggle(String key, String title, [String? text]) => Toggle(
      value: app.flag(key, or: key != 'bold'),
      onChanged: (v) => app.setFlag(key, v),
      title: title,
      text: text,
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 26, 18, 4),
      child: Penned(text, style: Theme.of(context).textTheme.headlineSmall),
    );
    return Scaffold(
      appBar: AppBar(leading: const Leave(), title: Penned(tr('Settings'))),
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
            Entry(
              title: tr('Start a new shoot after a pause of'),
              end: Choice(
                label: tr('Start a new shoot after a pause of'),
                value: app.pauseHours,
                options: [
                  for (final h in [1, 2, 3, 6, 12]) (h, tr('{n} h', {'n': h})),
                ],
                onChanged: (v) => app.changeSetting('pause', '$v'),
              ),
            ),
            if (library != null && library.isOwner)
              Entry(
                title: tr('Trash'),
                text: tr('{n} photos', {
                  'n': app.store.trashed(library.id).length,
                }),
                end: const Sign(Signs.right, size: 20),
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
            toggle(
              'bold',
              tr('High contrast'),
              tr('Bigger, darker text and no ornaments.'),
            ),
            if (Platform.isAndroid) ...[
              toggle(
                'sounds',
                tr('Sounds'),
                tr('Paper, wax and pen. Silent when the phone is.'),
              ),
              toggle(
                'vibrations',
                tr('Vibrations'),
                tr('Feel the wax give way and the photos resist.'),
              ),
            ],
            Entry(
              title: tr('Language'),
              end: Choice(
                label: tr('Language'),
                value: app.store.setting('language') ?? '',
                options: [
                  ('', tr('Automatic')),
                  ('en', 'English'),
                  ('fr', 'Français'),
                ],
                onChanged: (v) =>
                    app.changeSetting('language', v == '' ? null : v),
              ),
            ),
            FutureBuilder(
              future: app.previews.size(),
              builder: (context, size) => Entry(
                title: tr('Previews on this device'),
                text: size.hasData ? bytes(size.data!) : '…',
                end: TextButton(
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
              Entry(
                title: tr('Demo'),
                text: tr('Photos: NASA'),
                end: TextButton(
                  onPressed: () => leaveDemo(context),
                  child: Text(tr('Leave')),
                ),
              )
            else
              Entry(
                title: tr('Server'),
                text: app.store.setting('server') ?? '',
                end: TextButton(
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
            Entry(
              title: tr('Licenses'),
              end: const Sign(Signs.right, size: 20),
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
        leading: const Leave(),
        title: Penned(tr('Trash')),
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
                itemBuilder: (context, i) => Entry(
                  start: SizedBox(
                    width: 72,
                    height: 48,
                    child: ColoredBox(
                      color: Hue.night,
                      child: PreviewImage(photos[i]),
                    ),
                  ),
                  title: photos[i].name,
                  end: TextButton(
                    onPressed: () => _restore(context, [photos[i]]),
                    child: Text(tr('Restore')),
                  ),
                ),
              ),
            ),
    );
  }
}
