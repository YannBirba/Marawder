import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'app.dart';
import 'home.dart';
import 'sort.dart';
import 'summary.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Filter { all, undecided, kept, rejected, suggested }

class ShootScreen extends StatefulWidget {
  const ShootScreen(this.id, {super.key});

  final String id;

  @override
  State<ShootScreen> createState() => _ShootScreenState();
}

class _ShootScreenState extends State<ShootScreen> {
  _Filter _filter = _Filter.all;

  bool _shown(Photo p) => switch (_filter) {
    _Filter.all => true,
    _Filter.undecided => p.decision.verdict == Verdict.undecided,
    _Filter.kept => p.decision.verdict == Verdict.keep,
    _Filter.rejected => p.decision.verdict == Verdict.reject,
    _Filter.suggested => p.reasons.isNotEmpty,
  };

  void _open(List<Photo> photos, {Photo? at}) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SortScreen(
        shootId: widget.id,
        ids: [for (final p in photos) p.id],
        startId: at?.id,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    final library = app.library;
    final shoot = library == null
        ? null
        : app.store.shoots(library.id, only: widget.id).firstOrNull;
    if (shoot == null) return const Scaffold();
    final all = app.store.photos(widget.id);
    final photos = all.where(_shown).toList();
    final suggestions = app.flag('suggestions');
    return Scaffold(
      appBar: AppBar(
        title: Text(shoot.name),
        actions: [
          if (library!.canSort)
            IconButton(
              tooltip: tr('Rename'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final name = await askText(
                  context,
                  tr('Name of the shoot'),
                  shoot.name,
                  tr('Rename'),
                );
                if (name == null || name.isEmpty) return;
                try {
                  if (!app.isDemo) {
                    await app.api.patch(
                      'libraries/${library.id}/shoots/${shoot.id}',
                      {'name': name},
                    );
                  }
                  app.store.renameShoot(shoot.id, name);
                  app.refresh();
                } catch (e) {
                  if (context.mounted) say(context, errorText(e));
                }
              },
            ),
        ],
      ),
      body: Column720(
        width: 1200,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Text(
                      '${longDate(shoot.shotOn)} · '
                      '${tr('{k} kept, {r} rejected, {u} undecided', {'k': shoot.kept, 'r': shoot.rejected, 'u': shoot.undecided})}',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: Hue.soft),
                    ),
                    ProgressLine(shoot, height: 8),
                    const TransferStatus(),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final (f, label) in [
                          (_Filter.all, tr('All')),
                          (_Filter.undecided, tr('Undecided')),
                          (_Filter.kept, tr('Kept photos')),
                          (_Filter.rejected, tr('Rejected photos')),
                          if (suggestions)
                            (_Filter.suggested, tr('Worth a second look')),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _filter == f,
                            showCheckmark: false,
                            selectedColor: Hue.ink,
                            backgroundColor: Hue.paper,
                            labelStyle: TextStyle(
                              fontSize: 15,
                              color: _filter == f ? Hue.sheet : Hue.ink,
                            ),
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (photos.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text(tr('No photo here.'))),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 190,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1.25,
                ),
                itemCount: photos.length,
                itemBuilder: (_, i) => _Tile(
                  photos[i],
                  suggestions: suggestions,
                  onTap: () => _open(photos, at: photos[i]),
                ),
              ),
            ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column720(
            width: 560,
            asBar: true,
            child: SizedBox(
              height: 52,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => SummaryScreen(widget.id),
                        ),
                      ),
                      child: Text(tr('Summary')),
                    ),
                  ),
                  if (library.canSort)
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: all.isEmpty ? null : () => _open(all),
                        child: Text(
                          shoot.undecided == 0
                              ? tr('Review')
                              : tr('Sort {n} photos', {'n': shoot.undecided}),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.photo, {required this.suggestions, required this.onTap});

  final Photo photo;
  final bool suggestions;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = photo.decision;
    return Semantics(
      button: true,
      label: '${photo.name}, ${verdictName(d.verdict)}',
      child: Material(
        color: Hue.night,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: d.verdict == Verdict.reject ? 0.35 : 1,
                child: Padding(
                  padding: EdgeInsets.all(d.verdict == Verdict.keep ? 4 : 0),
                  child: PreviewImage(photo),
                ),
              ),
              if (d.verdict == Verdict.keep)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: Hue.keep, width: 4),
                  ),
                ),
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    spacing: 4,
                    children: [
                      if (d.verdict == Verdict.reject)
                        const _Badge(icon: Icons.close, color: Hue.reject),
                      if (d.stars > 0) _Badge(text: '${d.stars} ★'),
                      if (d.color != PhotoColor.none)
                        _Badge(icon: Icons.circle, color: starColors[d.color]!),
                      if (photo.stackId != null)
                        const _Badge(icon: Icons.burst_mode_outlined),
                      if (suggestions && photo.reasons.isNotEmpty)
                        const _Badge(icon: Icons.auto_fix_high),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({this.icon, this.text, this.color = Hue.nightText});

  final IconData? icon;
  final String? text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xCC151515),
      borderRadius: BorderRadius.circular(3),
    ),
    child: icon != null
        ? Icon(icon, size: 15, color: color)
        : Text(text!, style: TextStyle(color: color, fontSize: 13)),
  );
}
