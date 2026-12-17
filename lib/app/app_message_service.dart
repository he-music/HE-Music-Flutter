import 'package:material_ui/material_ui.dart';
import 'package:toastification/toastification.dart';

import '../shared/utils/platform_utils.dart';
import '../shared/widgets/app_button.dart';
import 'app_navigation_service.dart';

class AppMessageService {
  AppMessageService._();

  static String? _lastMessage;
  static DateTime? _lastAt;
  static OverlayState? _lastOverlay;
  static ToastificationItem? _currentToast;

  static void showError(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    message,
    ToastificationType.error,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static void showSuccess(String message) =>
      _show(message, ToastificationType.success);

  static void showInfo(String message) =>
      _show(message, ToastificationType.info);

  static void showWarning(String message) =>
      _show(message, ToastificationType.warning);

  static void _show(
    String message,
    ToastificationType type, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final normalized = message.trim();
    final overlay = rootNavigatorKey.currentState?.overlay;
    if (normalized.isEmpty || overlay == null) return;
    final now = DateTime.now();
    if (identical(_lastOverlay, overlay) &&
        _lastMessage == normalized &&
        _lastAt != null &&
        now.difference(_lastAt!) < const Duration(milliseconds: 1200)) {
      return;
    }
    _lastOverlay = overlay;
    _lastMessage = normalized;
    _lastAt = now;
    _present(
      _AppMessage(normalized, type, actionLabel?.trim(), onAction),
      overlay,
    );
  }

  static void _present(_AppMessage message, OverlayState overlay) {
    final previous = _currentToast;
    final presentation = _presentationOf(overlay.context, message);
    final colors = presentation.colors;
    final isDark = colors.brightness == Brightness.dark;
    final primaryColor = isDark
        ? Color.lerp(message.type.color, Colors.white, 0.2)!
        : message.type.color;
    late final ToastificationItem toast;
    toast = toastification.show(
      overlayState: overlay,
      type: message.type,
      style: ToastificationStyle.flat,
      alignment: presentation.alignment,
      title: Builder(
        builder: (context) {
          if (_presentationOf(context, message) != presentation) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (identical(_currentToast, toast) && overlay.mounted) {
                _present(message, overlay);
              }
            });
          }
          return Semantics(liveRegion: true, child: Text(message.text));
        },
      ),
      description: message.hasAction
          ? Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.text(
                onPressed: () {
                  if (!identical(_currentToast, toast)) return;
                  _clearCurrent(toast);
                  toastification.dismiss(toast, showRemoveAnimation: false);
                  message.onAction!();
                },
                child: Text(message.actionLabel!),
              ),
            )
          : null,
      autoCloseDuration: presentation.persist ? null : message.duration,
      primaryColor: primaryColor,
      backgroundColor: colors.surfaceContainerHigh,
      foregroundColor: colors.onSurface,
      borderSide: BorderSide(
        color: primaryColor.withValues(alpha: 0.5),
        width: 1.2,
      ),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: colors.shadow.withValues(alpha: isDark ? 0.4 : 0.16),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
      callbacks: ToastificationCallbacks(
        onAutoCompleteCompleted: _clearCurrent,
        onDismissed: _clearCurrent,
        onCloseButtonTap: (item) {
          _clearCurrent(item);
          toastification.dismiss(item);
        },
      ),
    );
    _currentToast = toast;
    // Wait for Toastification to insert the new item before removing the old
    // one; otherwise its manager can tear down the overlay between items.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (previous != null) {
        toastification.dismiss(previous, showRemoveAnimation: false);
      }
      if (!identical(_currentToast, toast)) {
        toastification.dismiss(toast, showRemoveAnimation: false);
      }
    });
  }

  static ({Alignment alignment, ColorScheme colors, bool persist})
  _presentationOf(BuildContext context, _AppMessage message) => (
    alignment: shouldUseDesktopMenu(context)
        ? Alignment.topRight
        : Alignment.topCenter,
    colors: Theme.of(context).colorScheme,
    persist: message.hasAction && MediaQuery.accessibleNavigationOf(context),
  );

  static void _clearCurrent(ToastificationItem toast) {
    if (identical(_currentToast, toast)) _currentToast = null;
  }
}

class _AppMessage {
  const _AppMessage(this.text, this.type, this.actionLabel, this.onAction);

  final String text;
  final ToastificationType type;
  final String? actionLabel;
  final VoidCallback? onAction;
  bool get hasAction => (actionLabel?.isNotEmpty ?? false) && onAction != null;
  Duration get duration => Duration(seconds: hasAction ? 5 : 3);
}
