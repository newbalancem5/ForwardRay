import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/traffic.dart';
import '../cubit/connection_cubit.dart';

class SessionTraffic extends StatefulWidget {
  const SessionTraffic({
    super.key,
    required this.started,
    required this.compact,
  });
  final DateTime? started;
  final bool compact;

  @override
  State<SessionTraffic> createState() => _SessionTrafficState();
}

class _SessionTrafficState extends State<SessionTraffic> {
  Timer? _timer;
  final _samples = <TrafficSample>[];

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(SessionTraffic old) {
    super.didUpdateWidget(old);
    if (old.started != widget.started) _reset();
  }

  void _reset() {
    _timer?.cancel();
    _samples.clear();
    if (widget.started == null) return;
    // Sample by wall-clock second even if consecutive speeds are equal and
    // the cubit deduplicates them. Gaps after sleep never replay old traffic.
    var last = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      final gap = now.difference(last).inSeconds;
      last = now;
      setState(() {
        if (gap > 2) _samples.clear();
        _samples.add(context.read<ConnectionCubit>().state.traffic);
        if (_samples.length > 60) _samples.removeAt(0);
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final up = scheme.primary;
    final down = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xff60dabb)
        : const Color(0xff078467);
    return BlocSelector<
      ConnectionCubit,
      ConnectionUiState,
      (TrafficSample, TrafficTotals)
    >(
      selector: (s) => (s.traffic, s.totals),
      builder: (context, data) {
        final (speed, total) = data;
        return SectionCard(
          padding: EdgeInsets.symmetric(
            vertical: widget.compact ? 10 : 15,
            horizontal: 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _Metric(
                    l.downloadSpeed,
                    speed.down,
                    icon: Icons.south_rounded,
                    color: down,
                  ),
                  _Metric(
                    l.uploadSpeed,
                    speed.up,
                    icon: Icons.north_rounded,
                    color: up,
                  ),
                  if (!widget.compact) ...[
                    _Metric(l.totalDown, total.down),
                    _Metric(l.totalUp, total.up),
                  ],
                ],
              ),
              if (!widget.compact && widget.started != null) ...[
                const SizedBox(height: 12),
                RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(double.infinity, 55),
                    painter: _SpeedPlot(
                      List.of(_samples),
                      down,
                      up,
                      scheme.outlineVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l.lastMinute,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
              if (!widget.compact &&
                  widget.started == null &&
                  total != TrafficTotals.zero)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l.previousTotals,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, {this.color, this.icon});
  final String label;
  final int value;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) Icon(icon, size: 15, color: color),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TweenAnimationBuilder<double>(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 260),
            curve: Curves.easeOut,
            tween: Tween<double>(end: value.toDouble()),
            builder: (context, n, _) => Text(
              icon == null ? formatBytes(n.round()) : formatSpeed(n.round()),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedPlot extends CustomPainter {
  const _SpeedPlot(this.samples, this.down, this.up, this.grid);
  final List<TrafficSample> samples;
  final Color down, up, grid;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = grid.withValues(alpha: .5)
      ..strokeWidth = 1;
    for (final y in [0.0, size.height * .5, size.height]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final peak = samples.fold(1, (v, s) => math.max(v, math.max(s.up, s.down)));
    for (final download in [true, false]) {
      final color = download ? down : up;
      final path = Path();
      final start = size.width * (60 - samples.length) / 59;
      for (var i = 0; i < samples.length; i++) {
        final sample = samples[i];
        final x = start + size.width * i / 59;
        final y =
            size.height -
            1 -
            (size.height - 3) * (download ? sample.down : sample.up) / peak;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      if (samples.length < 2) continue;
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2,
      );
      path
        ..lineTo(size.width, size.height)
        ..lineTo(start, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: .08));
    }
  }

  @override
  bool shouldRepaint(_SpeedPlot old) =>
      old.samples != samples ||
      old.up != up ||
      old.down != down ||
      old.grid != grid;
}
