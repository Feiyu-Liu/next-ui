// First-party code, licensed under MIT. See ../../../LICENSE.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:smooth_corner/smooth_corner.dart';

import 'neo_button.dart';
import 'neo_button_theme.dart';
import 'neo_switch_theme.dart';

/// An on/off switch drawn in the neo button family's material.
///
/// On, the track takes the [NeoButtonVariant.primary] surface: the gradient
/// fill, the highlight under the top edge, the gradient border, and the
/// ground shadow. Off, it is a muted track set slightly into the surface. The
/// thumb is a [NeoButtonVariant.secondary] card. Every corner follows the
/// theme's radius ratio and smoothing, so the switch reads as a sibling of
/// [NeoButton] rather than a platform control.
///
/// Motion:
///
/// * pressing scales the switch with the family's press spring and stretches
///   the thumb toward the side it is about to move to;
/// * the thumb travels on an under-damped spring, so it overshoots the far
///   end, squashes against it, and rebounds;
/// * the track color follows the thumb's position, so a tap that reverses a
///   switch mid-flight turns around smoothly from where it is;
/// * hover fades in a wash over [NeoButtonThemeData.hoverDuration];
/// * the thumb can be dragged, and a fling decides the side by its direction;
/// * under [MediaQueryData.disableAnimations] the thumb slides linearly with
///   no overshoot, squash, or stretch.
///
/// Like [CupertinoSwitch], the switch is controlled: it animates when [value]
/// changes, and [onChanged] only reports the request.
///
/// When the change takes time, keep the switch mounted and set [loading]
/// while it runs instead of swapping in a progress indicator. The thumb
/// travels to the requested side at once, a spinner fades into it, and input
/// is ignored. When [loading] clears, the thumb stays if [value] now matches
/// the request and springs back if it does not. A switch that is [loading]
/// without having asked for anything keeps its thumb where it is.
///
/// ```dart
/// NeoSwitch(
///   value: enabled,
///   semanticsLabel: 'Sync new Skills',
///   onChanged: (value) => setState(() => enabled = value),
/// )
/// ```
class NeoSwitch extends StatefulWidget {
  /// Creates a neo switch.
  const NeoSwitch({
    required this.value,
    required this.onChanged,
    this.semanticsLabel,
    this.brightness,
    this.enableHapticFeedback,
    this.focusNode,
    this.autofocus = false,
    this.loading = false,
    super.key,
  });

  /// Whether the switch is on.
  final bool value;

  /// Called with the requested value when the switch is tapped, dragged
  /// across, or activated from the keyboard. A null callback disables it.
  final ValueChanged<bool>? onChanged;

  /// Accessibility label.
  final String? semanticsLabel;

  /// Forces a brightness, overriding both the theme and the ambient one.
  final Brightness? brightness;

  /// Whether a change emits a light impact. Defaults to the theme value.
  final bool? enableHapticFeedback;

  /// Optional focus node for keyboard control.
  final FocusNode? focusNode;

  /// Whether the switch takes focus when first built.
  final bool autofocus;

  /// Whether a change is in progress. While true the thumb holds the value
  /// the switch last requested, shows a spinner, and ignores input, without
  /// dimming as a disabled switch does, even when [onChanged] is also null.
  final bool loading;

  @override
  State<NeoSwitch> createState() => _NeoSwitchState();
}

class _NeoSwitchState extends State<NeoSwitch> with TickerProviderStateMixin {
  /// Thumb position, 0 at off and 1 at on. Unbounded so the travel spring's
  /// overshoot survives into the squash.
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.value ? 1 : 0,
  );

  /// Press scale, 0 at rest and 1 fully pressed. Unbounded for the same
  /// reason as [_position].
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
  );

  /// Thumb stretch while pressed.
  late final AnimationController _stretch = AnimationController(vsync: this);

  late final AnimationController _hover = AnimationController(vsync: this);

  /// Spinner visibility, delayed so that a quick change never flashes it.
  late final AnimationController _spinnerFade = AnimationController(
    vsync: this,
    duration: NeoSwitchMetrics.spinnerDelay + NeoSwitchMetrics.spinnerFade,
  );

  /// Spinner rotation, one turn per [NeoSwitchMetrics.spinnerPeriod].
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: NeoSwitchMetrics.spinnerPeriod,
  );

  bool _focused = false;
  bool _pressed = false;
  bool _dragging = false;

  /// The value this switch asked its parent for and has not yet seen
  /// answered, or null.
  bool? _requested;

  bool get _enabled => widget.onChanged != null;

  /// Whether input is accepted right now.
  bool get _interactive => _enabled && !widget.loading;

  /// The side the thumb belongs on: the pending request while loading,
  /// otherwise [NeoSwitch.value].
  bool _shownFor(NeoSwitch switchWidget) => switchWidget.loading
      ? _requested ?? switchWidget.value
      : switchWidget.value;

  bool get _shown => _shownFor(widget);

  @override
  void initState() {
    super.initState();
    _spinnerFade.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) _spin.stop();
    });
    if (widget.loading) _showSpinner(spin: true);
  }

  @override
  void didUpdateWidget(covariant NeoSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool wasShown = _shownFor(oldWidget);
    // A request is answered when the value arrives or the wait ends.
    if (widget.value == _requested || (oldWidget.loading && !widget.loading)) {
      _requested = null;
    }
    if (_shown != wasShown) _travelTo(_shown);
    if (widget.loading != oldWidget.loading) {
      widget.loading ? _showSpinner(spin: !_reduceMotion) : _hideSpinner();
    }
    if (!_interactive) {
      _setPressed(false);
      _setHovered(false);
      if (_dragging) {
        _dragging = false;
        _travelTo(_shown);
      }
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _scale.dispose();
    _stretch.dispose();
    _hover.dispose();
    _spinnerFade.dispose();
    _spin.dispose();
    super.dispose();
  }

  void _showSpinner({required bool spin}) {
    final Duration total = _spinnerFade.duration!;
    final double delay =
        NeoSwitchMetrics.spinnerDelay.inMicroseconds / total.inMicroseconds;
    if (spin) _spin.repeat();
    _spinnerFade.animateTo(1, curve: Interval(delay, 1));
  }

  void _hideSpinner() {
    _spinnerFade.animateBack(
      0,
      duration: NeoSwitchMetrics.spinnerFade,
      curve: Curves.easeOut,
    );
  }

  NeoButtonThemeData get _theme => NeoButtonTheme.of(context);

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _travelTo(bool on) {
    final double target = on ? 1 : 0;
    if (_reduceMotion) {
      _position.animateTo(
        target,
        duration: _theme.switchSpec.reducedMotionDuration,
      );
      return;
    }
    // Seeding the spring with the live velocity keeps a reversal mid-flight
    // continuous, which a curve cannot do.
    _position
        .animateWith(
          SpringSimulation(
            _theme.switchSpec.travelSpring,
            _position.value,
            target,
            _position.velocity,
          ),
        )
        // A spring stops within its tolerance of the target; land exactly on
        // it so a resting switch is fully on or fully off. `then` only runs
        // when the spring finishes, never when a reversal cancels it.
        .then((_) {
          if (mounted) _position.value = target;
        });
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    if (value && !_interactive) return;
    _pressed = value;
    final theme = _theme;
    if (_reduceMotion) {
      _scale.value = 0;
      _stretch.value = 0;
      return;
    }
    _scale.animateWith(
      SpringSimulation(
        theme.pressSpring,
        _scale.value,
        value ? 1 : 0,
        _scale.velocity,
      ),
    );
    _stretch.animateTo(
      value ? 1 : 0,
      duration: NeoSwitchMetrics.pressStretchDuration,
      curve: Curves.easeOut,
    );
  }

  void _setHovered(bool value) {
    if (value && !_interactive) return;
    _hover.animateTo(
      value ? 1 : 0,
      duration: _theme.hoverDuration,
      curve: Curves.easeOut,
    );
  }

  void _request(bool value) {
    final ValueChanged<bool>? onChanged = widget.onChanged;
    if (onChanged == null || widget.loading) return;
    if (value == widget.value) {
      _travelTo(widget.value);
      return;
    }
    if (widget.enableHapticFeedback ?? _theme.enableHapticFeedback) {
      unawaited(HapticFeedback.lightImpact());
    }
    _requested = value;
    onChanged(value);
    // A parent that neither changes the value nor starts loading by the next
    // frame has turned the request down; forget it so that a later, unrelated
    // wait does not move the thumb.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.loading && _requested == value) {
        _requested = null;
        _travelTo(_shown);
      }
    });
  }

  void _handleTap() {
    if (_interactive) _request(!widget.value);
  }

  void _handleDragStart(DragStartDetails details) {
    if (!_interactive) return;
    _dragging = true;
    _position.stop();
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _travelTo(widget.value);
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final double travel = _theme.switchSpec.travel;
    _position.value = (_position.value + details.primaryDelta! / travel).clamp(
      0.0,
      1.0,
    );
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    final double velocity = details.primaryVelocity ?? 0;
    final bool on = velocity.abs() > NeoSwitchMetrics.flingVelocity
        ? velocity > 0
        : _position.value >= 0.5;
    _request(on);
    // A drag that ends on the current side sends the thumb home. A request
    // moves it through didUpdateWidget once the parent answers, or home again
    // if the parent turns it down.
    if (on == widget.value || !_enabled) _travelTo(widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = NeoButtonTheme.of(context);
    final spec = theme.switchSpec;
    final brightness =
        widget.brightness ??
        theme.brightness ??
        CupertinoTheme.brightnessOf(context);
    final palette = theme.palette;
    final radius = math.min(
      spec.trackHeight * theme.radiusRatio,
      spec.trackHeight / 2,
    );
    final onStyle = resolveNeoButtonStyle(
      variant: NeoButtonVariant.primary,
      brightness: brightness,
      palette: palette,
    );
    final offStyle = NeoButtonVisualStyle(
      foregroundColor: palette.foreground.resolve(brightness),
      fontWeight: FontWeight.w400,
      fillColor: spec.offTrack.resolve(brightness),
      innerHighlightColor: spec.offInnerShadow.resolve(brightness),
      borderColor: palette.border.resolve(brightness).withValues(alpha: 0.9),
      borderWidth: NeoButtonMetrics.hairlineBorderWidth,
      hoverOverlayColor: spec.offHoverOverlay.resolve(brightness),
    );
    final thumbStyle = NeoButtonVisualStyle(
      foregroundColor: palette.foreground.resolve(brightness),
      fontWeight: FontWeight.w400,
      fillColor: palette.card.resolve(brightness),
      borderColor: palette.border.resolve(brightness).withValues(alpha: 0.9),
      borderWidth: NeoButtonMetrics.hairlineBorderWidth,
      dropShadow: BoxShadow(
        color: palette.shadow.resolve(brightness).withValues(alpha: 0.22),
        blurRadius: 3,
        offset: const Offset(0, 1),
      ),
    );
    final focusColor = spec.focusColor.resolve(brightness);
    final spinnerColor = palette.mutedForeground.resolve(brightness);

    Widget surface = AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[
        _position,
        _stretch,
        _hover,
        _spinnerFade,
      ]),
      builder: (BuildContext context, _) {
        final double hover = _hover.value;
        final double onness = _position.value.clamp(0.0, 1.0);
        return SizedBox(
          key: const ValueKey<String>('neo-switch-track'),
          width: spec.trackWidth,
          height: spec.trackHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (_focused)
                Positioned(
                  left: -3,
                  top: -3,
                  right: -3,
                  bottom: -3,
                  child: DecoratedBox(
                    key: const ValueKey<String>('neo-switch-focus-ring'),
                    decoration: ShapeDecoration(
                      shape: SmoothRectangleBorder(
                        borderRadius: BorderRadius.circular(radius + 3),
                        smoothness: theme.smoothness,
                        side: BorderSide(color: focusColor, width: 2),
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: NeoSurface(
                  style: offStyle.withHover(hover),
                  borderRadius: radius,
                  child: const SizedBox.expand(),
                ),
              ),
              if (onness > 0)
                Positioned.fill(
                  child: Opacity(
                    key: const ValueKey<String>('neo-switch-on-track'),
                    opacity: onness,
                    child: NeoSurface(
                      style: onStyle.withHover(hover),
                      borderRadius: radius,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              _thumb(spec, theme, thumbStyle, spinnerColor),
            ],
          ),
        );
      },
    );

    surface = ScaleTransition(
      scale: _scale.drive(Tween<double>(begin: 1, end: theme.pressedScale)),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120),
        // A loading switch keeps full strength even when its host also
        // disables input for the duration, so loading never reads as off.
        opacity: _enabled || widget.loading ? 1 : theme.disabledOpacity,
        child: surface,
      ),
    );

    return Semantics(
      container: true,
      label: widget.semanticsLabel,
      toggled: widget.value,
      enabled: _enabled,
      onTap: _interactive ? _handleTap : null,
      child: ExcludeSemantics(
        child: FocusableActionDetector(
          enabled: _enabled,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          mouseCursor: _interactive
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          onShowHoverHighlight: _setHovered,
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => _handleTap(),
            ),
          },
          // The press cue follows the raw pointer, like NeoButton's, so it
          // shows at once instead of waiting for the tap and drag recognizers
          // to settle who owns the gesture.
          child: Listener(
            onPointerDown: (_) => _setPressed(true),
            onPointerUp: (_) => _setPressed(false),
            onPointerCancel: (_) => _setPressed(false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _interactive ? _handleTap : null,
              onHorizontalDragStart: _interactive ? _handleDragStart : null,
              onHorizontalDragUpdate: _interactive ? _handleDragUpdate : null,
              onHorizontalDragEnd: _interactive ? _handleDragEnd : null,
              onHorizontalDragCancel: _interactive ? _handleDragCancel : null,
              child: surface,
            ),
          ),
        ),
      ),
    );
  }

  /// Positions the thumb for the current position and press stretch.
  ///
  /// Inside the track the thumb keeps its size and only moves. Past either end
  /// the spring's overshoot is spent as a squash against that wall: the thumb
  /// narrows and bulges a little instead of leaving the track, then rebounds
  /// as the spring swings back.
  Widget _thumb(
    NeoSwitchSpec spec,
    NeoButtonThemeData theme,
    NeoButtonVisualStyle style,
    Color spinnerColor,
  ) {
    final double size = spec.thumbSize;
    final double inset = spec.thumbInset;
    final double travel = spec.travel;
    final double raw = _position.value;
    final double position = raw.clamp(0.0, 1.0);

    final double overshoot = raw > 1
        ? (raw - 1) * travel
        : raw < 0
        ? -raw * travel
        : 0;
    final double squash = math.min(overshoot, spec.maxSquash);
    final double stretch = spec.pressStretch * _stretch.value;

    final double width = size + stretch - squash;
    final double height = size + squash * 0.35;
    // A pressed thumb reaches toward where a tap would send it.
    double left = inset + position * travel - (_shown ? stretch : 0);
    if (raw > 1) left = spec.trackWidth - inset - width;
    if (raw < 0) left = inset;
    left = left.clamp(inset, spec.trackWidth - inset - width);

    return Positioned(
      left: left,
      top: (spec.trackHeight - height) / 2,
      width: width,
      height: height,
      child: NeoSurface(
        key: const ValueKey<String>('neo-switch-thumb'),
        style: style,
        borderRadius: size * theme.radiusRatio,
        child: _spinnerFade.value == 0
            ? const SizedBox.expand()
            : Center(
                child: Opacity(
                  key: const ValueKey<String>('neo-switch-spinner'),
                  opacity: _spinnerFade.value,
                  child: SizedBox.square(
                    dimension: size * NeoSwitchMetrics.spinnerSizeRatio,
                    child: CustomPaint(
                      painter: _reduceMotion
                          ? _StillSpinnerPainter(color: spinnerColor)
                          : _SpinnerPainter(turns: _spin, color: spinnerColor),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// A three-quarter ring turning once per [turns] cycle.
class _SpinnerPainter extends CustomPainter {
  _SpinnerPainter({required this.turns, required this.color})
    : super(repaint: turns);

  final Animation<double> turns;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double stroke = size.shortestSide * 0.16;
    final Rect rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
      rect,
      turns.value * 2 * math.pi - math.pi / 2,
      1.5 * math.pi,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SpinnerPainter oldDelegate) =>
      oldDelegate.turns != turns || oldDelegate.color != color;
}

/// Three still dots, the spinner under reduced motion.
class _StillSpinnerPainter extends CustomPainter {
  const _StillSpinnerPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double r = size.shortestSide * 0.1;
    final Paint paint = Paint()..color = color;
    final double y = size.height / 2;
    for (final double x in <double>[0.2, 0.5, 0.8]) {
      canvas.drawCircle(Offset(size.width * x, y), r, paint);
    }
  }

  @override
  bool shouldRepaint(_StillSpinnerPainter oldDelegate) =>
      oldDelegate.color != color;
}
