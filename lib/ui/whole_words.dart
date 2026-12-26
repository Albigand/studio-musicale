import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Testo che va a capo solo fra le parole: se la più lunga non ci sta, si rimpicciolisce tutto quanto basta.
class WholeWords extends SingleChildRenderObjectWidget {
  const WholeWords({super.key, required Widget super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWholeWords();
}

class _RenderWholeWords extends RenderProxyBox {
  double _scale = 1;

  double _fit(double width) {
    final word = child!.getMinIntrinsicWidth(double.infinity);
    return word > width && word > 0 ? max(width / word, 0.4) : 1;
  }

  BoxConstraints _inner(BoxConstraints c, double k) => k == 1 ? c : BoxConstraints(minWidth: c.minWidth / k, maxWidth: c.maxWidth / k);

  @override
  double computeMinIntrinsicHeight(double width) => computeMaxIntrinsicHeight(width);
  @override
  double computeMaxIntrinsicHeight(double width) {
    final k = _fit(width);
    return child!.getMaxIntrinsicHeight(width / k) * k;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final k = _fit(constraints.maxWidth);
    return constraints.constrain(child!.getDryLayout(_inner(constraints, k)) * k);
  }

  @override
  void performLayout() {
    _scale = _fit(constraints.maxWidth);
    child!.layout(_inner(constraints, _scale), parentUsesSize: true);
    size = constraints.constrain(child!.size * _scale);
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) => transform.scaleByDouble(_scale, _scale, 1, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      return super.paint(context, offset);
    }
    layer = context.pushTransform(needsCompositing, offset, Matrix4.diagonal3Values(_scale, _scale, 1), super.paint, oldLayer: layer as TransformLayer?);
  }
}
