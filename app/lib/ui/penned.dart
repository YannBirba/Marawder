import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// A title written by hand: each letter stands a little higher or lower than
/// the last one, leans a little and is more or less inked. It is laid out, read
/// aloud and found as any other text.
class Penned extends Text {
  const Penned(
    super.data, {
    super.key,
    super.style,
    super.textAlign,
    super.maxLines,
    super.overflow,
  });

  @override
  Widget build(BuildContext context) {
    if (plain) return super.build(context);
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    final base = DefaultTextStyle.of(context);
    return _Letters(
      text: TextSpan(
        text: data,
        style: style.copyWith(
          // Two letters in one could not move apart.
          fontFeatures: const [
            FontFeature.disable('liga'),
            FontFeature.disable('dlig'),
          ],
        ),
      ),
      textAlign: textAlign ?? base.textAlign ?? TextAlign.start,
      maxLines: maxLines ?? base.maxLines,
      overflow: overflow ?? base.overflow,
      textScaler: MediaQuery.textScalerOf(context),
    );
  }
}

class _Letters extends RichText {
  _Letters({
    required super.text,
    super.textAlign,
    super.maxLines,
    super.overflow,
    super.textScaler,
  });

  @override
  RenderParagraph createRenderObject(BuildContext context) => _RenderLetters(
    text,
    textAlign: textAlign,
    textDirection: textDirection ?? Directionality.of(context),
    softWrap: softWrap,
    overflow: overflow,
    textScaler: textScaler,
    maxLines: maxLines,
    locale: Localizations.maybeLocaleOf(context),
  );
}

class _RenderLetters extends RenderParagraph {
  _RenderLetters(
    super.text, {
    super.textAlign,
    required super.textDirection,
    super.softWrap,
    super.overflow,
    super.textScaler,
    super.maxLines,
    super.locale,
  });

  List<(TextPainter, Offset, double)>? _letters;

  void _forget() {
    for (final (painter, _, _) in _letters ?? const []) {
      (painter as TextPainter).dispose();
    }
    _letters = null;
  }

  @override
  void performLayout() {
    super.performLayout();
    _forget();
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  List<(TextPainter, Offset, double)> _write() {
    final span = text as TextSpan, words = span.text ?? '';
    final r = math.Random(words.hashCode);
    final tall = textScaler.scale(span.style?.fontSize ?? 14);
    var at = 0;
    final letters = <(TextPainter, Offset, double)>[];
    for (final letter in words.characters) {
      final from = at;
      at += letter.length;
      if (letter.trim().isEmpty) continue;
      final box = getBoxesForSelection(
        TextSelection(baseOffset: from, extentOffset: at),
      ).firstOrNull;
      if (box == null) continue;
      final ink = span.style?.color ?? Hue.ink;
      letters.add((
        TextPainter(
          text: TextSpan(
            text: letter,
            style: span.style?.copyWith(
              color: ink.withValues(
                alpha: ink.a * (0.86 + 0.14 * r.nextDouble()),
              ),
              fontSize:
                  span.style!.fontSize! * (0.985 + 0.035 * r.nextDouble()),
            ),
          ),
          textDirection: textDirection,
          textScaler: textScaler,
        )..layout(),
        Offset(box.left, box.top + (r.nextDouble() - 0.5) * tall * 0.055),
        (r.nextDouble() - 0.5) * 0.062,
      ));
    }
    return letters;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // Cut short, it ends with dots only the paragraph knows how to place.
    if (didExceedMaxLines) return super.paint(context, offset);
    final canvas = context.canvas;
    for (final (painter, at, lean) in _letters ??= _write()) {
      final middle = Offset(painter.width / 2, painter.height * 0.7);
      canvas
        ..save()
        ..translate(
          offset.dx + at.dx + middle.dx,
          offset.dy + at.dy + middle.dy,
        )
        ..rotate(lean);
      painter.paint(canvas, -middle);
      canvas.restore();
    }
  }
}
