// First-party code, licensed under MIT. See ../../../LICENSE.
import 'package:flutter/widgets.dart';

import 'neo_button_theme.dart';

/// Geometry, colors, and motion for [NeoSwitch].
///
/// Lives on [NeoButtonThemeData.switchSpec] so one theme styles the whole neo
/// family. The switch shares the family's palette, corner ratio, smoothing,
/// press scale, hover duration, and disabled opacity; this spec only holds
/// what a switch has and a button does not.
@immutable
class NeoSwitchSpec {
  /// Creates a switch specification, defaulting every value to the package
  /// tokens.
  const NeoSwitchSpec({
    this.trackWidth = 38,
    this.trackHeight = 22,
    this.thumbInset = 2,
    this.pressStretch = 5,
    this.maxSquash = 4,
    this.travelSpring = NeoSwitchMetrics.travelSpring,
    this.reducedMotionDuration = const Duration(milliseconds: 120),
    this.offTrack = const NeoColor(
      light: Color(0xFFE8E8ED),
      dark: Color(0xFF3F3F46),
    ),
    this.offHoverOverlay = const NeoColor(
      light: Color(0x0F000000),
      dark: Color(0x14FFFFFF),
    ),
    this.offInnerShadow = const NeoColor(
      light: Color(0x1F000000),
      dark: Color(0x40000000),
    ),
    this.focusColor = const NeoColor(
      light: Color(0xFF2F6FED),
      dark: Color(0xFF5B8DEF),
    ),
  }) : assert(trackHeight > thumbInset * 2),
       assert(trackWidth > trackHeight);

  /// The package default specification.
  static const fallback = NeoSwitchSpec();

  /// Width of the track.
  final double trackWidth;

  /// Height of the track.
  final double trackHeight;

  /// Gap between the track edge and the thumb.
  final double thumbInset;

  /// How far the thumb stretches toward its destination while pressed.
  final double pressStretch;

  /// The most the thumb squashes when the travel spring overshoots the track
  /// end. The overshoot is spent as a squash against the wall rather than
  /// letting the thumb leave the track, then rebounds.
  final double maxSquash;

  /// Spring that carries the thumb between the two ends. Under-damped on
  /// purpose: the overshoot is the bounce.
  final SpringDescription travelSpring;

  /// How long the thumb takes to switch sides when the platform asks for
  /// reduced motion. Linear, with no overshoot, squash, or stretch.
  final Duration reducedMotionDuration;

  /// Fill of the track while off. The dark default is a step lighter than
  /// [NeoButtonColors.card] so the thumb stays visible against it.
  final NeoColor offTrack;

  /// Wash composited over the off track while hovered. The on track takes the
  /// primary button's own hover lift.
  final NeoColor offHoverOverlay;

  /// Shadow drawn just inside the top edge of the off track, which reads as
  /// the track being set into the surface.
  final NeoColor offInnerShadow;

  /// Color of the keyboard focus ring.
  final NeoColor focusColor;

  /// Size of the square thumb.
  double get thumbSize => trackHeight - thumbInset * 2;

  /// Distance the thumb's leading edge travels between off and on.
  double get travel => trackWidth - thumbInset * 2 - thumbSize;

  /// Returns a copy with the given fields replaced.
  NeoSwitchSpec copyWith({
    double? trackWidth,
    double? trackHeight,
    double? thumbInset,
    double? pressStretch,
    double? maxSquash,
    SpringDescription? travelSpring,
    Duration? reducedMotionDuration,
    NeoColor? offTrack,
    NeoColor? offHoverOverlay,
    NeoColor? offInnerShadow,
    NeoColor? focusColor,
  }) => NeoSwitchSpec(
    trackWidth: trackWidth ?? this.trackWidth,
    trackHeight: trackHeight ?? this.trackHeight,
    thumbInset: thumbInset ?? this.thumbInset,
    pressStretch: pressStretch ?? this.pressStretch,
    maxSquash: maxSquash ?? this.maxSquash,
    travelSpring: travelSpring ?? this.travelSpring,
    reducedMotionDuration: reducedMotionDuration ?? this.reducedMotionDuration,
    offTrack: offTrack ?? this.offTrack,
    offHoverOverlay: offHoverOverlay ?? this.offHoverOverlay,
    offInnerShadow: offInnerShadow ?? this.offInnerShadow,
    focusColor: focusColor ?? this.focusColor,
  );

  @override
  bool operator ==(Object other) =>
      other is NeoSwitchSpec &&
      other.trackWidth == trackWidth &&
      other.trackHeight == trackHeight &&
      other.thumbInset == thumbInset &&
      other.pressStretch == pressStretch &&
      other.maxSquash == maxSquash &&
      other.travelSpring == travelSpring &&
      other.reducedMotionDuration == reducedMotionDuration &&
      other.offTrack == offTrack &&
      other.offHoverOverlay == offHoverOverlay &&
      other.offInnerShadow == offInnerShadow &&
      other.focusColor == focusColor;

  @override
  int get hashCode => Object.hash(
    trackWidth,
    trackHeight,
    thumbInset,
    pressStretch,
    maxSquash,
    travelSpring,
    reducedMotionDuration,
    offTrack,
    offHoverOverlay,
    offInnerShadow,
    focusColor,
  );
}

/// Package fallback motion for [NeoSwitch].
abstract final class NeoSwitchMetrics {
  /// Stiffness 500 with a damping ratio of 0.5: the thumb overshoots its end
  /// by about 16% of the travel, spends it as a squash, and settles in about
  /// a third of a second.
  static const travelSpring = SpringDescription(
    mass: 1,
    stiffness: 500,
    damping: 22.3607,
  );

  /// How long the press stretch takes to grow or relax.
  static const pressStretchDuration = Duration(milliseconds: 120);

  /// Fling speed, in logical pixels per second, past which a drag decides
  /// the side on its own regardless of where the thumb was let go.
  static const flingVelocity = 240.0;

  /// How long a [NeoSwitch.loading] switch waits before showing its spinner,
  /// so that a quick change never flashes one.
  static const spinnerDelay = Duration(milliseconds: 150);

  /// How long the spinner takes to fade in or out.
  static const spinnerFade = Duration(milliseconds: 120);

  /// One turn of the spinner.
  static const spinnerPeriod = Duration(milliseconds: 800);

  /// Spinner diameter as a fraction of the thumb.
  static const spinnerSizeRatio = 0.6;
}
