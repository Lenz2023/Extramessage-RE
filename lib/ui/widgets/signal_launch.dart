import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// The intro runs concurrently with game initialization. Never claim a link
/// until the chapter (including its own signal bars) has been restored.
class SignalLaunch extends StatefulWidget {
  const SignalLaunch({
    super.key,
    required this.ready,
    required this.returning,
    required this.locked,
    required this.onDone,
    this.onScan,
  });
  final bool ready, returning, locked;
  final VoidCallback onDone;
  final VoidCallback? onScan;

  @override
  State<SignalLaunch> createState() => _SignalLaunchState();
}

class _SignalLaunchState extends State<SignalLaunch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController.unbounded(
    vsync: this,
  );
  final _text = <(String, Color), TextPainter>{};
  bool _atPrompt = false, _started = false, _finished = false;

  @override
  void initState() {
    super.initState();
    _clock.animateTo(2.54, duration: const Duration(milliseconds: 2540)).then((
      _,
    ) {
      if (!mounted) return;
      _atPrompt = true;
      _continue();
    });
  }

  @override
  void didUpdateWidget(SignalLaunch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready && !oldWidget.ready) _continue();
  }

  void _continue() {
    if (!_atPrompt || !widget.ready || _started) return;
    _started = true;
    widget.onScan?.call();
    final ms = widget.returning ? 3760 : 10060;
    _clock.animateTo(12.6, duration: Duration(milliseconds: ms)).then((_) {
      if (mounted && !_finished) {
        _finished = true;
        widget.onDone();
      }
    });
  }

  @override
  void dispose() {
    _clock.dispose();
    for (final text in _text.values) {
      text.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: widget.ready && widget.locked ? '无信号，连接失败' : '正在初始化通讯',
      child: AbsorbPointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _LaunchPainter(
              _clock,
              _text,
              widget.ready && widget.locked,
              widget.returning,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

double _ease(double t, double a, double b) {
  final x = ((t - a) / (b - a)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

class _Row {
  const _Row(
    this.at,
    this.text, {
    this.duration = .03,
    this.channel = 0,
    this.status = '',
    this.miss = false,
  });
  final double at, duration;
  final String text, status;
  final int channel;
  final bool miss;
}

List<_Row> _timeline(bool locked, bool quick) {
  final lines = <_Row>[];
  // Keep both synchronizations intact. Short runs omit the first four bands.
  void add(
    double at,
    String text, {
    double duration = .03,
    int ch = 0,
    String status = '',
    bool miss = false,
  }) {
    lines.add(
      _Row(
        2.54 + (at - 2.08) * .9,
        text,
        duration: duration,
        channel: ch,
        status: status,
        miss: miss,
      ),
    );
  }

  void batch(double at, double step, List<String> items) {
    for (int i = 0; i < items.length; i++) {
      add(at + i * step, items[i]);
    }
  }

  add(2.08, '> init --local', duration: .38);
  batch(2.53, .047, const [
    'reading configuration ...',
    '  profile       default',
    '  mode          passive',
    'mounting message store',
    '  journal       clean',
    '  index         ready',
    'restoring local session ...',
    'no active stream',
    'opening receiver',
    '  input buffer      65536 bytes',
    '  output buffer     65536 bytes',
    '  sampling          44100 Hz',
    'loading filter bank ...',
    'checking reference clock',
    '  drift         +0.003 s',
    '  correction    applied',
    'receiver ready',
    '',
  ]);
  add(3.4, '> scan --continuous', duration: .33);
  const runs = [
    (
      '03',
      'opening window',
      'measuring noise floor',
      'gain adjusted',
      'no carrier',
      'resetting filter',
      'clearing input buffer',
    ),
    (
      '08',
      'retuning receiver',
      'sampling sideband',
      'phase unstable',
      'no lock',
      'discarding partial frame',
      'restoring reference',
    ),
    (
      '11',
      'checking alternate band',
      'sampling noise floor',
      'threshold adjusted',
      'timeout',
      'releasing buffer',
      'resuming sweep',
    ),
    (
      '17',
      'opening window',
      'sync pulse missing',
      'clock drift corrected',
      'no carrier',
      'closing window',
      'advancing scan',
    ),
    (
      '23',
      'retuning receiver',
      'sampling sideband',
      'weak transient',
      'timeout',
      'window closed',
      'resuming sweep',
    ),
  ];
  for (int i = quick ? 4 : 0; i < runs.length; i++) {
    final (id, a, b, d, fail, e, f) = runs[i];
    final at = 3.81 + i * .93;
    add(at, 'scan / $id');
    add(at + .05, '  $a');
    add(at + .11, 'RT  $id', duration: .14, ch: int.parse(id), status: 'probe');
    add(at + .28, '  $b');
    add(at + .34, '  $d');
    add(
      at + .41,
      'RX  $id',
      duration: .24,
      ch: int.parse(id),
      status: fail,
      miss: true,
    );
    add(at + .73, '  $e');
    add(at + .79, '  $f');
    add(at + .84, '');
  }
  add(8.46, 'scan / 29');
  add(8.52, '  tuning receiver');
  add(8.59, 'RT  29', duration: .16, ch: 29, status: 'probe');
  batch(8.8, .055, [
    '  waiting for sync',
    '  sampling ...',
    locked ? '  input queue empty' : '  input queue changed',
  ]);
  if (locked) {
    add(
      9.04,
      'RX  29',
      duration: .28,
      ch: 29,
      status: 'no carrier',
      miss: true,
    );
    add(9.42, '  all channels exhausted');
    add(9.88, '> retry', duration: .15);
    add(10.07, '  signal bars   0 / 4');
    add(10.39, 'RT  23', duration: .12, ch: 23, status: 'probe');
    add(10.59, 'RX  23', duration: .15, ch: 23, status: 'timeout', miss: true);
    add(10.89, 'ERR 0x00 // NO SIGNAL', duration: .24);
  } else {
    add(9.04, 'RX  23', duration: .28, ch: 23, status: 'late signal');
    add(9.42, '  late frame / window closed');
    add(9.88, '> hold scan', duration: .15);
    batch(10.07, .056, const [
      'reopening channel 23',
      '  buffering return signal',
      '  comparing pulse train ...',
      '  phase aligned',
      '  source        unknown',
    ]);
    add(10.39, 'RT  23', duration: .12, ch: 23, status: 'probe');
    add(10.59, 'RX  23', duration: .15, ch: 23, status: 'matched');
    add(10.89, 'connection established', duration: .24);
  }
  return lines;
}

class _LaunchPainter extends CustomPainter {
  _LaunchPainter(this.clock, this.cache, this.locked, this.quick)
    : super(repaint: clock);
  final AnimationController clock;
  final Map<(String, Color), TextPainter> cache;
  final bool locked, quick;
  late final _rows = _timeline(locked, quick);
  static const _chalk = Color(0xffd4d9d5),
      _bright = Color(0xffe6ebe6),
      _gray = Color(0xffa5afa9),
      _dim = Color(0xff858e88),
      _err = Color(0xffff686b);
  static const _tau = math.pi * 2;
  @override
  bool shouldRepaint(_LaunchPainter old) =>
      locked != old.locked || quick != old.quick || clock != old.clock;

  // Skip the middle search bands and accelerate the remaining log entries
  // on subsequent launches, preserving the complete opening trace.
  double _time(double v) {
    if (!quick || v <= 2.54) return v;
    final p = (v - 2.54) / 10.06;
    if (p < .22) return 2.54 + p / .22 * 1.54;
    if (p < .66) return 7.40 + (p - .22) / .44 * 3.05;
    return 10.45 + (p - .66) / .34 * 2.15;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = _time(clock.value);
    final fade = 1 - _ease(t, 11.72, 12.6);
    if (fade <= 0) return;
    canvas.drawColor(Colors.black.withValues(alpha: fade), BlendMode.srcOver);
    final scale = math.min(size.width / 360, size.height / 620);
    canvas.save();
    canvas.translate(
      (size.width - 360 * scale) / 2,
      (size.height - 620 * scale) / 2,
    );
    canvas.scale(scale);
    if (t < 2.54) {
      _intro(canvas, t);
    } else if (t < 11.88) {
      final alpha = 1 - _ease(t, 11.43, 11.88);
      if (alpha < 1) {
        canvas.saveLayer(
          const Rect.fromLTWH(0, 0, 360, 620),
          Paint()..color = Colors.white.withValues(alpha: alpha),
        );
      }
      _terminal(canvas, t);
      if (t >= 10.67) _lock(canvas, t);
      if (alpha < 1) canvas.restore();
    }
    canvas.restore();
  }

  void _trace(
    Canvas c,
    double w,
    double h,
    double phase,
    double bend,
    double head,
    double length,
    double alpha,
    bool strong,
    double trail,
  ) {
    if (alpha <= 0 || length <= 0) return;
    final color = strong ? const Color(0xffe3eae4) : const Color(0xff9ba8a3);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strong ? 1.14 : .91
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    Offset point(double u) => Offset(
      w * math.sin(u),
      h * math.sin(2 * u + phase + bend * math.sin(3 * u)),
    );
    for (int j = 0; j < 36; j++) {
      final age = (j + .5) / 36;
      pen.color = color.withValues(
        alpha: alpha * (1 - trail * (1 - (1 - age) * (1 - age))),
      );
      final path = Path();
      for (int k = 0; k <= 10; k++) {
        final p = point(head - _tau * length * (j + k / 10) / 36);
        if (k == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      c.drawPath(path, pen);
    }
    c.drawCircle(
      point(head),
      strong ? 1.45 : 1.13,
      Paint()..color = color.withValues(alpha: alpha),
    );
  }

  void _intro(Canvas c, double t) {
    final grow = _ease(t, 0, .38),
        flat = _ease(t, 1.98, 2.23),
        shrink = _ease(t, 2.19, 2.46);
    final w = 58 * grow * (1 - shrink) + 3 * shrink,
        h = 26.45 * _ease(t, .28, .92) * (1 - flat);
    final cursor = _ease(t, 2.33, 2.51);
    double delta(double a) => 1 - _ease(a, .94, 1.54) + _ease(a, 1.82, 2.11);
    c.save();
    c.translate(180 - 152 * shrink, 286);
    for (final sign in [-1, 1]) {
      final strong = sign == 1;
      final alpha = (strong ? grow : _ease(t, .38, .68)) * (1 - cursor);
      for (int j = 2; j >= 0; j--) {
        final a = t - j * .052, d = delta(a);
        _trace(
          c,
          w,
          h,
          sign * d * (.99 + .37 * math.sin(a * 5.45 + sign * .4)),
          d * .21 * sign,
          2.05 * _tau * t -
              j * .052 * _tau +
              (strong ? 0 : math.pi + delta(t) * math.sin(t * 4)),
          1,
          alpha * (j == 0 ? 1 : d * (j == 1 ? .18 : .075)),
          strong,
          .78 * delta(t) + .14,
        );
      }
    }
    c.drawRect(
      Rect.fromLTWH(-3, -5 * cursor, 6, 1 + 11 * cursor),
      Paint()..color = _chalk.withValues(alpha: cursor),
    );
    c.restore();
  }

  void _lock(Canvas c, double t) {
    final form = _ease(t, 10.67, 11.06), alpha = _ease(t, 10.67, 10.78);
    c.save();
    c.translate(180, 562);
    if (locked) {
      final pen = Paint()
        ..color = _err.withValues(alpha: alpha)
        ..strokeWidth = 1.4;
      final d = 8 * form;
      c.drawLine(Offset(-d, -d), Offset(d, d), pen);
      c.drawLine(Offset(-d, d), Offset(d, -d), pen);
    } else {
      for (final sign in [-1, 1]) {
        _trace(
          c,
          37.93,
          17.28,
          sign * (1 - form) * .64,
          0,
          (t - 10.67) * _tau * 1.28 + (sign == 1 ? 0 : math.pi),
          form,
          alpha,
          sign == 1,
          .28,
        );
      }
    }
    c.restore();
  }

  double _print(Canvas c, String s, double x, double y, Color color) {
    if (s.isEmpty) return x;
    final painter = cache.putIfAbsent(
      (s, color),
      () => TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: const ['Courier New', 'Consolas'],
            fontSize: 13,
            color: color,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
    painter.paint(c, Offset(x, y - 12));
    return x + painter.width + 2;
  }

  void _terminal(Canvas c, double t) {
    var last = -1;
    var scroll = 0.0;
    for (var i = 0; i < _rows.length && _rows[i].at <= t; i++) {
      last = i;
      if (i > 12) scroll += _ease(t, _rows[i].at, _rows[i].at + .105);
    }
    final pen = Paint();
    for (int i = math.max(0, last - 29); i <= last; i++) {
      final row = _rows[i];
      final y = 291 + 20 * (i - scroll) - 22 * _ease(t, 10.52, 10.94);
      if (y < 32) continue;
      final progress = ((t - row.at) / row.duration).clamp(0.0, 1.0);
      final signal = row.channel > 0;
      final ok = signal && !row.miss && row.status != 'probe';
      final command = !signal && row.duration > .03;
      final color = row.text.startsWith('ERR')
          ? _err
          : ok || command
          ? _bright
          : signal
          ? _chalk
          : row.text.startsWith('  ')
          ? _dim
          : _gray;
      final text = command
          ? row.text.substring(0, (row.text.length * progress).ceil())
          : row.text;
      var cursor = _print(c, text, 23, y, color);
      if (signal) {
        final count = (22 * progress).ceil();
        pen.color = ok
            ? _bright
            : row.miss
            ? _dim
            : _gray;
        for (int j = 0; j < count; j++) {
          final h = row.miss
              ? 1.1
              : 2.0 +
                    (row.channel * 7 +
                            j * j * 3 +
                            (j ~/ 3) * 7 +
                            j * row.channel) %
                        10;
          c.drawRect(Rect.fromLTWH(86 + 5.7 * j, y - 4 - h / 2, 1.65, h), pen);
        }
        cursor = 88 + 5.7 * count;
        if (progress == 1) cursor = _print(c, row.status, 233, y, pen.color);
      }
      if (i == last && t < 10.72 && (t - row.at < .22 || t % .7 < .38)) {
        c.drawRect(Rect.fromLTWH(cursor, y - 10, 6, 12), pen..color = _chalk);
      }
    }
    if (scroll > 0) {
      const region = Rect.fromLTWH(0, 26, 360, 72);
      c.drawRect(
        region,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black, Colors.transparent],
          ).createShader(region),
      );
    }
  }
}
