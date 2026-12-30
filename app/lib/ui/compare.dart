import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'ink.dart';
import 'sort.dart';
import 'theme.dart';
import 'zoom.dart';
import 'wax.dart';
import 'paper.dart';
import 'penned.dart';
import 'sign.dart';

/// Two to four photos side by side, zoomed and moved together.
class CompareScreen extends StatefulWidget {
  const CompareScreen(this.photos, {super.key});

  final List<Photo> photos;

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  final _zoom = TransformationController();
  late final _decisions = {for (final p in widget.photos) p: p.decision};

  void _set(Photo p, Verdict v) => setState(() {
    final now = _decisions[p]!;
    _decisions[p] = now.withVerdict(now.verdict == v ? Verdict.undecided : v);
  });

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: nightTheme(),
    child: Builder(
      builder: (context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Navigator.pop(context, _decisions);
        },
        child: Scaffold(
          appBar: AppBar(leading: const Leave(), title: Penned(tr('Compare'))),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final n = widget.photos.length;
                final wide = box.maxWidth > box.maxHeight;
                final columns = n == 4 ? 2 : (wide ? n : 1);
                final rows = (n / columns).ceil();
                return Column(
                  children: [
                    for (var r = 0; r < rows; r++)
                      Expanded(
                        child: Row(
                          children: [
                            for (final p
                                in widget.photos
                                    .skip(r * columns)
                                    .take(columns))
                              Expanded(child: _pane(p)),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _pane(Photo p) {
    final verdict = _decisions[p]!.verdict;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        border: Border.all(
          width: 2,
          color: switch (verdict) {
            Verdict.keep => Hue.keep,
            Verdict.reject => Hue.reject,
            Verdict.undecided => Hue.nightRaised,
          },
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(child: ZoomView(p, controller: _zoom)),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  for (final (v, icon, color, label) in [
                    (
                      Verdict.reject,
                      Signs.close,
                      Hue.reject,
                      tr('Reject {name}', {'name': p.name}),
                    ),
                    (
                      Verdict.keep,
                      Signs.check,
                      Hue.keep,
                      tr('Keep {name}', {'name': p.name}),
                    ),
                  ])
                    Press(
                      depth: 0.2,
                      tooltip: label,
                      selected: verdict == v,
                      onTap: () => _set(p, v),
                      child: SizedBox.square(
                        dimension: 52,
                        child: verdict == v && v == Verdict.keep
                            ? const Seal(size: 52)
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: verdict == v
                                      ? Hue.oxblood
                                      : const Color(0xCC131313),
                                ),
                                child: Center(
                                  child: Sign(
                                    icon,
                                    color: verdict == v ? Hue.nightText : color,
                                  ),
                                ),
                              ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                verdict == Verdict.undecided ? '' : verdictName(verdict),
                style: const TextStyle(shadows: [Shadow(blurRadius: 4)]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
