import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/connection_status.dart';
import '../connection_labels.dart';

Color statusColor(ConnectionStatus status) => switch (status) {
  ConnectionStatus.connected ||
  ConnectionStatus.disconnecting => const Color(0xff109478),
  ConnectionStatus.error => const Color(0xffda701d),
  _ => AppTheme.seed,
};

class AnimatedPowerButton extends StatefulWidget {
  const AnimatedPowerButton({
    super.key,
    required this.status,
    required this.onTap,
    this.size = 196,
  });
  final ConnectionStatus status;
  final VoidCallback onTap;
  final double size;

  @override
  State<AnimatedPowerButton> createState() => _AnimatedPowerButtonState();
}

class _AnimatedPowerButtonState extends State<AnimatedPowerButton>
    with TickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );
  bool _hover = false;
  bool _pressed = false;
  bool _quiet = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _quiet = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(AnimatedPowerButton old) {
    super.didUpdateWidget(old);
    if (old.status != widget.status) {
      _pressed = false;
      _sync();
      if (!_quiet && widget.status == ConnectionStatus.connected) {
        _wave.forward(from: 0);
      }
    }
  }

  void _sync() {
    if (!_quiet && widget.status.busy) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
    }
    if (_quiet || widget.status != ConnectionStatus.connected) {
      _wave.stop();
      _wave.value = 1;
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final status = widget.status;
    final on = status == ConnectionStatus.connected;
    final action = status.action(l);
    Duration ms(int n) => _quiet ? Duration.zero : Duration(milliseconds: n);
    final target = statusColor(status);
    return Semantics(
      button: true,
      enabled: !status.tapLocked,
      label: action,
      onTap: status.tapLocked ? null : widget.onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: action,
        child: RepaintBoundary(
          child: SizedBox.square(
            dimension: widget.size,
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: target),
              duration: ms(350),
              builder: (context, color, _) {
                final tone = color ?? target;
                return CustomPaint(
                  painter: _RingPainter(status, tone, _spin, _wave),
                  child: Center(
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _hover = true),
                      onExit: (_) => setState(() => _hover = false),
                      child: Listener(
                        onPointerDown: (_) {
                          if (!status.tapLocked) {
                            setState(() => _pressed = true);
                          }
                        },
                        onPointerUp: (_) => setState(() => _pressed = false),
                        onPointerCancel: (_) =>
                            setState(() => _pressed = false),
                        child: AnimatedScale(
                          scale: _pressed
                              ? 0.93
                              : status.busy
                              ? 0.96
                              : _hover
                              ? 1.04
                              : 1,
                          duration: ms(_pressed ? 100 : 150),
                          curve: Curves.easeOut,
                          child: Container(
                            width: widget.size * .605,
                            height: widget.size * .605,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color.lerp(tone, Colors.white, .21)!,
                                  Color.lerp(tone, Colors.black, .09)!,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: tone.withValues(alpha: .28),
                                  blurRadius: 20,
                                  offset: const Offset(0, 7),
                                ),
                                BoxShadow(
                                  color: tone.withValues(alpha: .09),
                                  spreadRadius: 7,
                                ),
                              ],
                            ),
                            child: TextButton(
                              style: TextButton.styleFrom(
                                shape: const CircleBorder(),
                                padding: EdgeInsets.zero,
                                foregroundColor: Colors.white,
                                disabledForegroundColor: Colors.white,
                              ),
                              onPressed: status.tapLocked ? null : widget.onTap,
                              child: AnimatedSwitcher(
                                duration: ms(180),
                                child: on
                                    ? TweenAnimationBuilder<double>(
                                        key: const ValueKey('check'),
                                        duration: ms(300),
                                        tween: Tween(
                                          begin: _quiet ? 1.0 : 0.0,
                                          end: 1.0,
                                        ),
                                        builder: (context, value, _) =>
                                            CustomPaint(
                                              size: Size.square(
                                                widget.size * .25,
                                              ),
                                              painter: _CheckPainter(value),
                                            ),
                                      )
                                    : Icon(
                                        status == ConnectionStatus.reconnecting
                                            ? Icons.close_rounded
                                            : status == ConnectionStatus.error
                                            ? Icons.refresh_rounded
                                            : Icons.power_settings_new_rounded,
                                        key: ValueKey(
                                          status == ConnectionStatus.error ||
                                                  status ==
                                                      ConnectionStatus
                                                          .reconnecting
                                              ? status
                                              : null,
                                        ),
                                        size: widget.size * .27,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.status, this.color, this.spin, this.wave)
    : super(repaint: Listenable.merge([spin, wave]));
  final ConnectionStatus status;
  final Color color;
  final Animation<double> spin, wave;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final paint = Paint()..color = color.withValues(alpha: .32);
    for (var i = 0; i < 80; i++) {
      canvas.drawCircle(
        center + Offset.fromDirection(math.pi * i / 40, r * .89),
        r * .012,
        paint,
      );
    }
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * .038
      ..color = color.withValues(alpha: .15);
    canvas.drawCircle(center, r * .76, paint);
    paint.color = color;
    if (status.busy) {
      final dir = status == ConnectionStatus.disconnecting ? -1 : 1;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r * .76),
        -math.pi / 2 + dir * spin.value * 2 * math.pi,
        dir * math.pi * .64,
        false,
        paint,
      );
    } else if (status == ConnectionStatus.connected) {
      canvas.drawCircle(center, r * .76, paint);
      if (wave.value < 1) {
        paint
          ..strokeWidth = 1.6
          ..color = color.withValues(alpha: .55 * (1 - wave.value));
        canvas.drawCircle(
          center,
          r * (.76 + .225 * Curves.easeOut.transform(wave.value)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.status != status || old.color != color;
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.fraction);
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final d = size.width;
    final path = Path()
      ..moveTo(.16 * d, .51 * d)
      ..lineTo(.4 * d, .74 * d)
      ..lineTo(.85 * d, .27 * d);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, fraction * metric.length),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = d * .085
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.fraction != fraction;
}
