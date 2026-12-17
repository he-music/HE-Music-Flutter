import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Flutter 3.50's byTooltip only recognizes the SDK Tooltip when the tooltip
// is excluded from semantics.
Finder findMaterialTooltip(String message) => find.byWidgetPredicate(
  (widget) => widget is Tooltip && widget.message == message,
  description: 'Material Tooltip with message "$message"',
);
