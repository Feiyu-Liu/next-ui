import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:progressive_blur/progressive_blur.dart';

/// Applies the shared soft progressive blur that fades away from the top edge.
///
/// [blurExtent] is the logical height over which the blur fades to zero. The
/// widget normalizes that extent against its rendered height, so it remains
/// visually consistent when used in pages with different dimensions.
class MyTopProgressiveBlur extends StatelessWidget {
  /// Creates a top-edge progressive blur around [child].
  const MyTopProgressiveBlur({
    required this.child,
    required this.blurExtent,
    this.sigma = _defaultSigma,
    this.blurTextureDimensions = _defaultBlurTextureDimensions,
    this.tintColor = _defaultTintColor,
    this.edgeGuardColor = _defaultEdgeGuardColor,
    super.key,
  }) : assert(blurExtent >= 0),
       assert(sigma >= 0),
       assert(blurTextureDimensions > 0);

  /// The child whose top edge receives the progressive blur.
  final Widget child;

  /// The logical height over which the blur fades from full strength to zero.
  final double blurExtent;

  /// The maximum Gaussian blur standard deviation.
  final double sigma;

  /// The dimensions of the generated blur texture.
  final int blurTextureDimensions;

  /// A subtle color tint composited into the blurred region.
  final Color tintColor;

  /// The page background color used by the fixed texture-edge guard.
  final Color edgeGuardColor;

  static const _defaultSigma = 36.0;
  static const _defaultBlurTextureDimensions = 384;
  static const _defaultTintColor = Color(0x08FFFFFF);
  static const _defaultEdgeGuardColor = Color(0xFFFFFFFF);
  static const _topEdgeGuardExtent = 1.0;

  /// The blur ramp, sampled from an eased `smoothstep(s) ^ 1.35` where `s` is
  /// the normalized distance up from the bottom of the blur region.
  ///
  /// The exponent biases the ramp into a long, shallow toe near the bottom
  /// edge, so content entering the blur softens gradually instead of snapping
  /// out of focus. The curve still saturates high enough near the top that a
  /// translucent header composited over this region stays legible.
  static const _blurValues = <double>[
    1,
    0.981,
    0.919,
    0.795,
    0.64,
    0.473,
    0.315,
    0.193,
    0.107,
    0.047,
    0.013,
    0.002,
    0,
  ];
  static const _blurStopFractions = <double>[
    0,
    0.07,
    0.15,
    0.25,
    0.35,
    0.45,
    0.55,
    0.64,
    0.72,
    0.8,
    0.88,
    0.94,
    1,
  ];

  static final Future<ui.FragmentProgram> _loading =
      ui.FragmentProgram.fromAsset(
        'packages/progressive_blur/lib/shaders/progressive_blur.frag',
      );
  static ui.FragmentProgram? _program;

  /// Loads the same two-pass shader used by progressive_blur.
  static Future<void> precache() async {
    _program = await _loading;
  }

  @override
  Widget build(BuildContext context) {
    final content = Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          key: const Key('my-ui-top-progressive-blur-edge-guard'),
          top: 0,
          left: 0,
          right: 0,
          height: _topEdgeGuardExtent,
          child: IgnorePointer(child: ColoredBox(color: edgeGuardColor)),
        ),
      ],
    );
    if (blurExtent == 0 || sigma == 0) return content;
    return FutureBuilder<ui.FragmentProgram>(
      future: _loading,
      initialData: _program,
      builder: (context, snapshot) {
        final program = snapshot.data;
        if (program == null) return content;
        return _Band(
          program: program,
          extent: blurExtent,
          sigma: sigma,
          tint: tintColor,
          resolution: blurTextureDimensions,
          ratio: MediaQuery.devicePixelRatioOf(context),
          child: content,
        );
      },
    );
  }
}

class _Band extends SingleChildRenderObjectWidget {
  const _Band({
    required this.program,
    required this.extent,
    required this.sigma,
    required this.tint,
    required this.resolution,
    required this.ratio,
    required super.child,
  });
  final ui.FragmentProgram program;
  final double extent, sigma, ratio;
  final int resolution;
  final Color tint;

  @override
  RenderObject createRenderObject(BuildContext context) => _BandBox(this);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant _BandBox renderObject,
  ) {
    renderObject.config = this;
    renderObject.markNeedsCompositedLayerUpdate();
  }
}

class _BandBox extends RenderProxyBox {
  _BandBox(this.config);
  _Band config;

  @override
  bool get isRepaintBoundary => true;

  @override
  OffsetLayer updateCompositedLayer({required covariant _BandLayer? oldLayer}) {
    return (oldLayer ?? _BandLayer())..configure(config, size);
  }
}

class _BandLayer extends OffsetLayer {
  late _Band config;
  late Size size;
  ui.Image? ramp;
  LinearGradientBlur? gradient;
  int? resolution;

  void configure(_Band value, Size newSize) {
    config = value;
    size = newSize;
    markNeedsAddToScene();
  }

  @override
  void addToScene(ui.SceneBuilder builder) {
    if (size.isEmpty) return;
    final ratio = config.ratio;
    final extent = math.min(size.height, config.extent);
    // The shader clamps its Gaussian kernel to a radius of 127 physical pixels.
    final bleed = math.min(127, (3 * config.sigma).ceil()) / ratio;
    final sampleHeight = math.min(size.height, extent + bleed);
    final width = (size.width * ratio).ceil();
    final height = (sampleHeight * ratio).ceil();
    final band = Rect.fromLTWH(0, 0, size.width, extent);
    final input = ui.SceneBuilder();
    input.pushTransform(Matrix4.diagonal3Values(ratio, ratio, 1).storage);
    input.pushClipRect(Rect.fromLTWH(0, 0, size.width, sampleHeight));
    addChildrenToScene(input);
    input.pop();
    input.pop();
    final scene = input.build();
    final source = scene.toImageSync(width, height);
    scene.dispose();

    final next = LinearGradientBlur(
      values: MyTopProgressiveBlur._blurValues,
      stops: [
        for (final f in MyTopProgressiveBlur._blurStopFractions)
          f * extent * ratio / height,
      ],
      start: Alignment.topCenter,
      end: Alignment.bottomCenter,
    );
    if (gradient != next || resolution != config.resolution) {
      gradient = next;
      resolution = config.resolution;
      ramp?.dispose();
      ramp = next.createTexture(
        width: config.resolution,
        height: config.resolution,
      );
    }
    final shader = config.program.fragmentShader()
      ..setImageSampler(0, source)
      ..setImageSampler(1, ramp!)
      ..setFloat(0, width.toDouble())
      ..setFloat(1, height.toDouble())
      ..setFloat(2, config.sigma)
      ..setFloat(3, 0)
      ..setFloat(4, config.tint.r)
      ..setFloat(5, config.tint.g)
      ..setFloat(6, config.tint.b)
      ..setFloat(7, config.tint.a);
    final horizontal = ui.PictureRecorder();
    Canvas(horizontal).drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..shader = shader,
    );
    final pass = horizontal.endRecording();
    final image = pass.toImageSync(width, height);
    pass.dispose();
    shader
      ..setImageSampler(0, image)
      ..setFloat(3, 1);
    final output = ui.PictureRecorder();
    Canvas(output)
      ..scale(1 / ratio)
      ..drawRect(
        Rect.fromLTWH(0, 0, size.width * ratio, extent * ratio),
        Paint()..shader = shader,
      );
    final picture = output.endRecording();
    builder.pushOffset(offset.dx, offset.dy);
    if (extent < size.height) {
      builder.pushClipRect(
        Rect.fromLTRB(0, band.bottom, size.width, size.height),
      );
      addChildrenToScene(builder);
      builder.pop();
    }
    builder.addPicture(Offset.zero, picture);
    builder.pop();
    picture.dispose();
    shader.dispose();
    source.dispose();
    image.dispose();
  }

  @override
  void dispose() {
    ramp?.dispose();
    super.dispose();
  }
}
