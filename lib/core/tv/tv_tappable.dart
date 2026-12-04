import 'package:flutter/material.dart';

import '../device_profile.dart';

/// A drop-in for `GestureDetector(onTap: …)` that a TV remote or game controller can also use.
///
/// Touch works exactly as before. With a remote, keyboard or controller the widget can take focus
/// (arrow keys move between them), OK / Enter / A presses it, and a bright ring shows which one is
/// chosen. The ring only appears while keys are being used, so phones and tablets look unchanged.
class TvTappable extends StatefulWidget {
  const TvTappable({
    super.key,
    this.onTap,
    this.onTapDown,
    this.onTapUp,
    this.onTapCancel,
    this.onActivate,
    this.autofocus = false,
    this.takesFocus = false,
    this.focusNode,
    this.radius = 22,
    required this.child,
  });

  final GestureTapCallback? onTap;
  final GestureTapDownCallback? onTapDown;
  final GestureTapUpCallback? onTapUp;
  final GestureTapCancelCallback? onTapCancel;

  /// What OK does. Defaults to [onTap]; set it for press-and-hold buttons that have no tap.
  final VoidCallback? onActivate;

  /// Takes focus when it first appears (the natural starting point on a screen).
  final bool autofocus;

  /// On a TV, takes focus as soon as it appears even if something else had it — for the main
  /// button of a card that pops up over a game (Resume, Continue). Does nothing on phones.
  final bool takesFocus;
  final FocusNode? focusNode;

  /// Corner radius of the focus ring, to match the button's own shape.
  final double radius;
  final Widget child;

  @override
  State<TvTappable> createState() => _TvTappableState();
}

class _TvTappableState extends State<TvTappable> {
  bool _highlighted = false;
  FocusNode? _ownNode;

  FocusNode get _node => widget.focusNode ?? (_ownNode ??= FocusNode(debugLabel: 'TvTappable'));

  @override
  void initState() {
    super.initState();
    if (widget.takesFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && DeviceProfile.of(context).isTv) _node.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _ownNode?.dispose();
    super.dispose();
  }

  VoidCallback? get _activate => widget.onActivate ?? widget.onTap;

  @override
  Widget build(BuildContext context) {
    final activate = _activate;
    return FocusableActionDetector(
      enabled: activate != null,
      autofocus: widget.autofocus,
      focusNode: _node,
      onShowFocusHighlight: (value) {
        if (value != _highlighted) setState(() => _highlighted = value);
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          activate?.call();
          return null;
        }),
      },
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: widget.onTapDown,
        onTapUp: widget.onTapUp,
        onTapCancel: widget.onTapCancel,
        child: TvFocusRing(visible: _highlighted, radius: widget.radius, child: widget.child),
      ),
    );
  }
}

/// The glow and ring around whatever the remote has chosen. Takes no space of its own.
class TvFocusRing extends StatelessWidget {
  const TvFocusRing({super.key, required this.visible, this.radius = 22, this.grows = true, required this.child});

  final bool visible;
  final double radius;

  /// Grows a little while chosen. Off for full-width list rows, which would spill past their card.
  final bool grows;
  final Widget child;

  static const ringColor = Color(0xFFFFD54F);

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return AnimatedScale(
      scale: visible && grows ? 1.06 : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: DecoratedBox(
        position: DecorationPosition.background,
        decoration: BoxDecoration(
          borderRadius: shape,
          // The soft glow is a blur; a slow TV gets a solid outer ring instead.
          boxShadow: !visible
              ? null
              : DeviceProfile.of(context).isLowPower
                  ? [const BoxShadow(color: ringColor, spreadRadius: 5)]
                  : [BoxShadow(color: ringColor.withValues(alpha: 0.75), blurRadius: 22, spreadRadius: 3)],
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: shape,
            border: visible ? Border.all(color: Colors.white, width: 4) : null,
          ),
          child: child,
        ),
      ),
    );
  }
}
