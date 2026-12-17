import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Whether this is a computer with a mouse and keys, not a phone or tablet.
bool get onLaptop => switch (defaultTargetPlatform) {
  TargetPlatform.macOS ||
  TargetPlatform.windows ||
  TargetPlatform.linux => true,
  _ => false,
};

/// Roboto and DM Serif Display have no Bangla letters. A phone knows where to
/// find them; a browser gets them with the page.
const fallbackFonts = kIsWeb ? ['Noto Sans Bengali'] : null;

/// Lets a mouse pull pages sideways, as a finger does. It is not used for
/// things that scroll up and down, where a mouse selects text instead.
class MouseDrag extends StatelessWidget {
  const MouseDrag({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(
      context,
    ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
    child: child,
  );
}

/// Escape leaves a full page, like the arrow at its top.
class EscapeLeaves extends StatelessWidget {
  const EscapeLeaves({super.key, this.ownFocus = false, required this.child});

  /// The page already puts the focus somewhere inside itself.
  final bool ownFocus;
  final Widget child;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.maybePop(context),
    },
    child: ownFocus
        ? child
        : Focus(autofocus: true, skipTraversal: true, child: child),
  );
}
