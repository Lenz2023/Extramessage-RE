import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Compact 4-bar cross-dimensional signal indicator.
/// At 1 bar, subtly flickers in blood-crimson like a dying carrier pulse.
/// At 0 bars, renders a jagged crimson fracture slash across dead sockets.
class SignalBarsIcon extends StatefulWidget {
  final int bars;
  final int maxBars;
  final double height;
  final bool interference;

  const SignalBarsIcon({
    super.key,
    required this.bars,
    this.maxBars = 4,
    this.height = 12,
    this.interference = false,
  });

  static Color colorForBars(int bars) {
    if (bars >= 3) return const Color(0xFF34D399);
    if (bars == 2) return const Color(0xFFD97706);
    if (bars == 1) return const Color(0xFFDC2626);
    return const Color(0xFF3F434E);
  }

  @override
  State<SignalBarsIcon> createState() => _SignalBarsIconState();
}

class _SignalBarsIconState extends State<SignalBarsIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant SignalBarsIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bars != widget.bars ||
        oldWidget.interference != widget.interference) {
      _syncPulse();
    }
  }

  void _syncPulse() {
    if (widget.bars == 1 || widget.interference) {
      _pulseCtrl.repeat();
    } else {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0;
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.height * 1.42;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (context, _) {
        final v = _pulseCtrl.value;
        // Dying heartbeat flicker when down to the last bar
        final flickerAlpha = reduceMotion
            ? 1.0
            : widget.interference
            ? 0.65 + 0.35 * math.cos(v * math.pi * 4)
            : widget.bars == 1
            ? ((v > 0.72 && v < 0.80) || (v > 0.86 && v < 0.91) ? 0.28 : 1.0)
            : 1.0;

        return SizedBox(
          width: width,
          height: widget.height,
          child: CustomPaint(
            painter: _SignalBarsPainter(
              bars: widget.bars.clamp(0, widget.maxBars),
              maxBars: widget.maxBars,
              activeColor: (widget.interference
                      ? const Color(0xFFFBBF24)
                      : SignalBarsIcon.colorForBars(widget.bars))
                  .withValues(alpha: flickerAlpha),
              inactiveColor: Colors.white.withValues(alpha: 0.14),
              showZeroSlash: widget.bars <= 0,
            ),
          ),
        );
      },
    );
  }
}

class _SignalBarsPainter extends CustomPainter {
  final int bars;
  final int maxBars;
  final Color activeColor;
  final Color inactiveColor;
  final bool showZeroSlash;
  final int? droppingBarIndex;
  final double dropProgress;
  final double chromaticSplit; // horizontal RGB ghost offset in px

  const _SignalBarsPainter({
    required this.bars,
    required this.maxBars,
    required this.activeColor,
    required this.inactiveColor,
    required this.showZeroSlash,
    this.droppingBarIndex,
    this.dropProgress = 0,
    this.chromaticSplit = 0,
  });

  void _drawBarsPass(
    Canvas canvas,
    Size size, {
    required Color active,
    required Color inactive,
    required bool drawShards,
  }) {
    final gap = size.width * 0.10;
    final barW = (size.width - gap * (maxBars - 1)) / maxBars;

    for (int i = 0; i < maxBars; i++) {
      final frac = (i + 1) / maxBars;
      final barH = size.height * (0.26 + 0.74 * frac);
      final left = i * (barW + gap);
      final top = size.height - barH;

      if (droppingBarIndex == i) {
        // Dead empty socket behind the shattering bar
        canvas.drawRect(
          Rect.fromLTWH(left, top, barW, barH),
          Paint()..color = inactive,
        );
        if (drawShards) {
          // Shatter into 3 jagged falling crimson shards
          final segH = barH / 3.0;
          final alpha = (1.0 - dropProgress).clamp(0.0, 1.0);
          final shardPaint = Paint()
            ..color = const Color(0xFFEF4444).withValues(alpha: alpha);
          for (int s = 0; s < 3; s++) {
            final dir = (s == 1) ? -1.0 : 1.0;
            final spreadX = dir * dropProgress * (8.0 + s * 6.0);
            final fallY =
                dropProgress * dropProgress * size.height * (0.45 + s * 0.25);
            final rot = dir * dropProgress * (0.4 + s * 0.35);
            final segTop = top + s * segH;

            canvas.save();
            canvas.translate(
              left + barW / 2 + spreadX,
              segTop + segH / 2 + fallY,
            );
            canvas.rotate(rot);
            final path = Path()
              ..moveTo(-barW / 2, -segH / 2)
              ..lineTo(barW / 2, -segH / 2 + (s == 0 ? 0 : 2.5))
              ..lineTo(barW / 2, segH / 2)
              ..lineTo(-barW / 2, segH / 2 - (s == 2 ? 0 : 2.5))
              ..close();
            canvas.drawPath(path, shardPaint);
            canvas.restore();
          }
        }
        continue;
      }

      final isActive = i < bars;
      final paint = Paint()..color = isActive ? active : inactive;
      // Sharp-edged clinical hardware bars (slight top bevel feel)
      canvas.drawRect(Rect.fromLTWH(left, top, barW, barH), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    // RGB chromatic aberration ghost passes during violent glitches
    if (chromaticSplit > 0.3) {
      canvas.save();
      canvas.translate(-chromaticSplit, 0);
      _drawBarsPass(
        canvas,
        size,
        active: const Color(0xFFFF1E38).withValues(alpha: 0.45),
        inactive: Colors.transparent,
        drawShards: false,
      );
      canvas.restore();

      canvas.save();
      canvas.translate(chromaticSplit, 0);
      _drawBarsPass(
        canvas,
        size,
        active: const Color(0xFF00F0FF).withValues(alpha: 0.35),
        inactive: Colors.transparent,
        drawShards: false,
      );
      canvas.restore();
    }

    // Main pass
    _drawBarsPass(
      canvas,
      size,
      active: activeColor,
      inactive: inactiveColor,
      drawShards: true,
    );

    // Jagged crimson fracture slash when signal == 0
    if (showZeroSlash) {
      final strokeW = math.max(1.6, size.height * 0.095);
      final glowPaint = Paint()
        ..color = const Color(0xFFDC2626).withValues(alpha: 0.45)
        ..strokeWidth = strokeW * 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.square
        ..strokeJoin = StrokeJoin.miter;
      final crackPaint = Paint()
        ..color = const Color(0xFFFF2438)
        ..strokeWidth = strokeW
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.square
        ..strokeJoin = StrokeJoin.miter;

      final crack = Path()
        ..moveTo(size.width * 0.04, size.height * 0.94)
        ..lineTo(size.width * 0.38, size.height * 0.56)
        ..lineTo(size.width * 0.46, size.height * 0.64)
        ..lineTo(size.width * 0.96, size.height * 0.06);

      canvas.drawPath(crack, glowPaint);
      canvas.drawPath(crack, crackPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignalBarsPainter old) =>
      old.bars != bars ||
      old.activeColor != activeColor ||
      old.showZeroSlash != showZeroSlash ||
      old.droppingBarIndex != droppingBarIndex ||
      old.dropProgress != dropProgress ||
      old.chromaticSplit != chromaticSplit;
}

/// Shows the analog-horror full-screen close-up sequence when a BE occurs:
/// - [toBars] > 0: blackout jolt -> static snow + subliminal whisper -> bar shatters -> ERR 0x04
/// - [toBars] == 0: dying pulse -> subliminal horror flashes -> CRT implosion -> dead flatline lockdown
Future<void> showSignalDropOverlay(
  BuildContext context, {
  required void Function(bool heavy) onPulse,
  required int fromBars,
  required int toBars,
  int maxBars = 4,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.96),
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (ctx, _, _) => _SignalDropOverlayWidget(
      onPulse: onPulse,
      fromBars: fromBars,
      toBars: toBars,
      maxBars: maxBars,
    ),
  );
}

class _SignalDropOverlayWidget extends StatefulWidget {
  final void Function(bool heavy) onPulse;
  final int fromBars;
  final int toBars;
  final int maxBars;

  const _SignalDropOverlayWidget({
    required this.onPulse,
    required this.fromBars,
    required this.toBars,
    required this.maxBars,
  });

  @override
  State<_SignalDropOverlayWidget> createState() =>
      _SignalDropOverlayWidgetState();
}

class _SignalDropOverlayWidgetState extends State<_SignalDropOverlayWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool get _isFatalCollapse => widget.toBars <= 0;
  bool _dismissed = false;
  final List<Timer> _timers = [];

  static const _subliminalWhispers = [
    '...听得到吗...',
    '...别关掉...',
    '...你在吗...',
    '...不要走...',
  ];

  @override
  void initState() {
    super.initState();
    final totalMs = _isFatalCollapse ? 4600 : 3200;
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    )..forward();

    _scheduleHaptics();

    if (!_isFatalCollapse) {
      _ctrl.addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _close();
        }
      });
    }
  }

  void _scheduleHaptics() {
    void buzz(int delayMs, {bool heavy = true}) {
      _timers.add(Timer(Duration(milliseconds: delayMs), () {
        if (!mounted) return;
        widget.onPulse(heavy);
      }));
    }

    if (_isFatalCollapse) {
      // Dying heartbeat -> violent horror seizure -> dead flatline thud
      buzz(80, heavy: false);
      buzz(420, heavy: false);
      buzz(960, heavy: true);
      buzz(1120, heavy: true);
      buzz(1300, heavy: true);
      buzz(1480, heavy: true);
      buzz(1680, heavy: true);
      buzz(1980, heavy: true);
    } else {
      // Abrupt jolt -> fracture impact burst
      buzz(60, heavy: true);
      buzz(940, heavy: true);
      buzz(1080, heavy: true);
      buzz(1220, heavy: false);
    }
  }

  void _close() {
    if (_dismissed || !mounted) return;
    _dismissed = true;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Material(
        color: Colors.transparent,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final t = _ctrl.value;
            final impactStart = _isFatalCollapse ? 0.34 : 0.32;
            final impactEnd = _isFatalCollapse ? 0.56 : 0.58;

            // Erratic multi-frequency screen shake
            double shakeAmp = 0;
            if (_isFatalCollapse) {
              if (t >= 0.24 && t <= 0.62) {
                final local = (t - 0.24) / 0.38;
                shakeAmp = 26.0 * (1.0 - local * 0.55);
              } else if (t < 0.24) {
                shakeAmp = 5.0;
              } else {
                // Faint uneasy tremor even after collapse
                shakeAmp = 1.4;
              }
            } else {
              if (t < 0.09) {
                shakeAmp = 11.0;
              } else if (t >= 0.30 && t <= 0.62) {
                final local = (t - 0.30) / 0.32;
                shakeAmp = 20.0 * (1.0 - local);
              }
            }
            final dx = shakeAmp * math.sin(t * 230.0) +
                shakeAmp * 0.35 * math.cos(t * 97.0);
            final dy = shakeAmp * 0.72 * math.cos(t * 270.0);

            // Chromatic RGB split intensity
            double chromatic = 0;
            if (t >= impactStart - 0.08 && t <= impactEnd + 0.14) {
              chromatic = _isFatalCollapse ? 5.5 : 3.8;
            } else if (_isFatalCollapse && t > 0.65) {
              chromatic = ((t * 19).floor() % 7 == 0) ? 3.0 : 0.8;
            }

            // Subliminal high-contrast horror flash frames (brief, jarring)
            final isSubliminalFlash = _isFatalCollapse
                ? ((t >= 0.27 && t <= 0.305) || (t >= 0.45 && t <= 0.48))
                : (t >= 0.03 && t <= 0.065);

            // Blood-red impact flash
            double flashAlpha = 0;
            if (t >= impactStart && t <= impactStart + 0.18) {
              flashAlpha = (_isFatalCollapse ? 0.48 : 0.34) *
                  math.sin(((t - impactStart) / 0.18) * math.pi);
            }

            // Signal bars state
            int displayedBars;
            int? droppingIdx;
            double dropProg = 0;
            bool showSlash = false;

            if (t < impactStart) {
              if (_isFatalCollapse) {
                final pulseOn = ((t * 28).floor() % 3) != 0;
                displayedBars = pulseOn ? widget.fromBars : 0;
              } else {
                displayedBars = widget.fromBars;
              }
            } else if (t < impactEnd) {
              displayedBars = widget.toBars;
              droppingIdx = (widget.fromBars - 1).clamp(0, widget.maxBars - 1);
              dropProg = (t - impactStart) / (impactEnd - impactStart);
              showSlash = _isFatalCollapse && dropProg > 0.50;
            } else {
              displayedBars = widget.toBars;
              showSlash = _isFatalCollapse;
            }

            final barColor = t < impactStart
                ? const Color(0xFFFF1E38)
                : SignalBarsIcon.colorForBars(displayedBars);

            final canTapToClose = _isFatalCollapse ? t >= 0.76 : t >= 0.64;
            final whisperText =
                _subliminalWhispers[(widget.fromBars + (t * 9).floor()) % _subliminalWhispers.length];
            final showWhisper = t >= 0.14 && t <= 0.66;
            final blinkDot = ((t * 14).floor() % 2) == 0;

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: canTapToClose ? _close : null,
              child: Transform.translate(
                offset: Offset(dx, dy),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // 1. Heavy CRT static snow + glitch tear bands + blood vignette
                    CustomPaint(
                      painter: _HorrorBackdropPainter(
                        progress: t,
                        isFatal: _isFatalCollapse,
                      ),
                    ),

                    // 2. Eerie subliminal ghost whisper floating in the static
                    if (showWhisper)
                      Positioned(
                        top: MediaQuery.of(context).size.height *
                            (_isFatalCollapse ? 0.20 : 0.24),
                        left: 0,
                        right: 0,
                        child: Transform.translate(
                          offset: Offset(math.sin(t * 90) * 18, 0),
                          child: Text(
                            whisperText,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: _isFatalCollapse ? 30 : 22,
                              letterSpacing: 8,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFFF1E38).withValues(
                                alpha: _isFatalCollapse ? 0.16 : 0.11,
                              ),
                            ),
                          ),
                        ),
                      ),

                    // 3. Impact crimson flash
                    if (flashAlpha > 0)
                      Container(
                        color: const Color(0xFFCC0018)
                            .withValues(alpha: flashAlpha),
                      ),

                    // 4. Surveillance HUD corner metadata
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: blinkDot
                                        ? const Color(0xFFFF1E38)
                                        : Colors.transparent,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _isFatalCollapse
                                      ? 'CH-00 // DEAD CARRIER'
                                      : 'CH-SYNC // LOST',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    letterSpacing: 1.8,
                                    color: Colors.white.withValues(alpha: 0.45),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  'SIG:$displayedBars/${widget.maxBars}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    letterSpacing: 1.5,
                                    color: const Color(0xFFFF3344)
                                        .withValues(alpha: 0.72),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Text(
                                  _isFatalCollapse
                                      ? 'LOCKDOWN: 0x0000'
                                      : 'ERR_CODE: 0x04F2',
                                  style: TextStyle(
                                    fontSize: 10,
                                    letterSpacing: 1.6,
                                    color: Colors.white.withValues(alpha: 0.30),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  'FREQ: ${_isFatalCollapse ? "0.00" : (42.8 - t * 31.4).clamp(0.0, 99.9).toStringAsFixed(2)} Hz',
                                  style: TextStyle(
                                    fontSize: 10,
                                    letterSpacing: 1.4,
                                    color: Colors.white.withValues(alpha: 0.30),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 5. Center cracked HUD reticle + giant signal bars + ECG flatline
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Corner-bracketed clinical HUD frame
                            SizedBox(
                              width: 176,
                              height: 156,
                              child: CustomPaint(
                                painter: _HudReticlePainter(
                                  color: (_isFatalCollapse
                                          ? const Color(0xFFFF1E38)
                                          : barColor)
                                      .withValues(alpha: 0.75),
                                  glitchOffset: chromatic,
                                ),
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 88,
                                        height: 64,
                                        child: CustomPaint(
                                          painter: _SignalBarsPainter(
                                            bars: displayedBars,
                                            maxBars: widget.maxBars,
                                            activeColor: barColor,
                                            inactiveColor: Colors.white
                                                .withValues(alpha: 0.12),
                                            showZeroSlash: showSlash,
                                            droppingBarIndex: droppingIdx,
                                            dropProgress: dropProg,
                                            chromaticSplit: chromatic,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      // Live carrier / ECG flatline trace
                                      SizedBox(
                                        width: 126,
                                        height: 22,
                                        child: CustomPaint(
                                          painter: _CarrierWaveformPainter(
                                            progress: t,
                                            isFlatline: _isFatalCollapse &&
                                                t >= impactEnd - 0.06,
                                            isPanic: t < impactEnd,
                                            color: _isFatalCollapse
                                                ? const Color(0xFFFF1E38)
                                                : barColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 26),
                            // Chromatic glitch headline
                            _ChromaticText(
                              text: _isFatalCollapse
                                  ? 'FATAL // ERR 0x00'
                                  : 'LINK LOST // ERR 0x04',
                              split: chromatic * 0.5,
                              style: const TextStyle(
                                fontSize: 12,
                                letterSpacing: 3.0,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFFF2438),
                              ),
                            ),
                            const SizedBox(height: 10),
                            _ChromaticText(
                              text: _isFatalCollapse
                                  ? 'NO SIGNAL'
                                  : 'SIGNAL  ${widget.fromBars} → ${widget.toBars}',
                              split: chromatic * 0.7,
                              style: const TextStyle(
                                fontSize: 24,
                                letterSpacing: 3.2,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFF4F4F6),
                              ),
                            ),
                            const SizedBox(height: 10),
                            AnimatedOpacity(
                              opacity: t >= impactEnd ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 220),
                              child: Text(
                                _isFatalCollapse
                                    ? '信标丧失 · 全部信道锁定'
                                    : '链路中断 · 等待重连',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  letterSpacing: 2.0,
                                  color: _isFatalCollapse
                                      ? const Color(0xFFFF4D5A)
                                      : AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            if (_isFatalCollapse && canTapToClose)
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFFF2438),
                                  side: const BorderSide(
                                    color: Color(0x99FF2438),
                                    width: 1.2,
                                  ),
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.zero,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 30, vertical: 10),
                                ),
                                onPressed: _close,
                                child: const Text(
                                  '[ 断开终端 ]',
                                  style: TextStyle(letterSpacing: 2.0),
                                ),
                              )
                            else if (!_isFatalCollapse && canTapToClose)
                              Text(
                                'TAP TO CONTINUE',
                                style: TextStyle(
                                  fontSize: 10,
                                  letterSpacing: 2.2,
                                  color: Colors.white.withValues(alpha: 0.36),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),

                    // 6. Ultra-brief subliminal high-contrast horror flash frame
                    if (isSubliminalFlash)
                      Container(
                        color: _isFatalCollapse
                            ? const Color(0xFF1A0004).withValues(alpha: 0.92)
                            : Colors.black.withValues(alpha: 0.85),
                        alignment: Alignment.center,
                        child: Text(
                          _isFatalCollapse
                              ? (t < 0.35 ? 'NO RESPONSE' : 'SIGNAL 0')
                              : 'ERR 0x04',
                          style: TextStyle(
                            fontSize: _isFatalCollapse ? 38 : 30,
                            letterSpacing: 6,
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFFFF1E38),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ChromaticText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double split;

  const _ChromaticText({
    required this.text,
    required this.style,
    required this.split,
  });

  @override
  Widget build(BuildContext context) {
    if (split <= 0.3) {
      return Text(text, textAlign: TextAlign.center, style: style);
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        Transform.translate(
          offset: Offset(-split, 0),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: style.copyWith(
              color: const Color(0xFFFF1E38).withValues(alpha: 0.55),
            ),
          ),
        ),
        Transform.translate(
          offset: Offset(split, 0),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: style.copyWith(
              color: const Color(0xFF00F0FF).withValues(alpha: 0.42),
            ),
          ),
        ),
        Text(text, textAlign: TextAlign.center, style: style),
      ],
    );
  }
}

class _HudReticlePainter extends CustomPainter {
  final Color color;
  final double glitchOffset;

  const _HudReticlePainter({
    required this.color,
    required this.glitchOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = Colors.black.withValues(alpha: 0.74);
    canvas.drawRect(Offset.zero & size, bgPaint);

    // Subtle dark inner border
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = color.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Sharp corner brackets
    final p = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    const arm = 16.0;

    // Top-left
    canvas.drawLine(const Offset(0, 0), const Offset(arm, 0), p);
    canvas.drawLine(const Offset(0, 0), const Offset(0, arm), p);
    // Top-right
    canvas.drawLine(Offset(size.width, 0), Offset(size.width - arm, 0), p);
    canvas.drawLine(Offset(size.width, 0), Offset(size.width, arm), p);
    // Bottom-left
    canvas.drawLine(Offset(0, size.height), Offset(arm, size.height), p);
    canvas.drawLine(Offset(0, size.height), Offset(0, size.height - arm), p);
    // Bottom-right
    canvas.drawLine(
        Offset(size.width, size.height), Offset(size.width - arm, size.height), p);
    canvas.drawLine(
        Offset(size.width, size.height), Offset(size.width, size.height - arm), p);
  }

  @override
  bool shouldRepaint(covariant _HudReticlePainter old) =>
      old.color != color || old.glitchOffset != glitchOffset;
}

class _CarrierWaveformPainter extends CustomPainter {
  final double progress;
  final bool isFlatline;
  final bool isPanic;
  final Color color;

  const _CarrierWaveformPainter({
    required this.progress,
    required this.isFlatline,
    required this.isPanic,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final p = Paint()
      ..color = color.withValues(alpha: isFlatline ? 0.9 : 0.85)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    if (isFlatline) {
      canvas.drawLine(Offset(0, cy), Offset(size.width, cy), p);
      return;
    }

    final rng = math.Random((progress * 90).floor() * 31 + 7);
    final path = Path();
    const steps = 28;
    final amp = isPanic ? size.height * 0.46 : size.height * 0.16;

    for (int i = 0; i <= steps; i++) {
      final x = size.width * i / steps;
      final n = (rng.nextDouble() * 2 - 1) * amp;
      final y = cy + n;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _CarrierWaveformPainter old) =>
      old.progress != progress ||
      old.isFlatline != isFlatline ||
      old.isPanic != isPanic ||
      old.color != color;
}

class _HorrorBackdropPainter extends CustomPainter {
  final double progress;
  final bool isFatal;

  const _HorrorBackdropPainter({
    required this.progress,
    required this.isFatal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final frameSeed = (progress * (isFatal ? 140 : 95)).floor();
    final rng = math.Random(frameSeed * 7919 + 13);

    // 1. Dense TV static snow curve
    double snowStrength;
    if (isFatal) {
      if (progress < 0.10) {
        snowStrength = 0.35 + (progress / 0.10) * 0.35;
      } else if (progress < 0.64) {
        snowStrength = 1.0;
      } else {
        snowStrength =
            (1.0 - (progress - 0.64) / 0.36 * 0.55).clamp(0.42, 1.0);
      }
    } else {
      if (progress < 0.15) {
        snowStrength = 0.35;
      } else if (progress < 0.62) {
        snowStrength = 0.92;
      } else {
        snowStrength =
            (0.92 * (1.0 - (progress - 0.62) / 0.38)).clamp(0.18, 0.92);
      }
    }

    // Snow grains & jagged horizontal interference streaks
    final grainCount = ((isFatal ? 920 : 520) * snowStrength).round();
    final grainPaint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < grainCount; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final isDash = rng.nextInt(4) == 0;
      final w = isDash
          ? (8.0 + rng.nextDouble() * 34.0)
          : (1.8 + rng.nextDouble() * 3.5);
      final h = isDash
          ? (1.2 + rng.nextDouble() * 2.0)
          : (1.8 + rng.nextDouble() * 3.0);
      final isCrimsonSpeck = isFatal && rng.nextInt(14) == 0;
      final alpha =
          (0.06 + rng.nextDouble() * (isFatal ? 0.36 : 0.24)) * snowStrength;
      if (isCrimsonSpeck) {
        grainPaint.color = const Color(0xFFFF1E38).withValues(alpha: alpha);
      } else {
        final lum = 120 + rng.nextInt(136);
        grainPaint.color = Color.fromARGB(
          (alpha * 255).round().clamp(0, 255),
          lum,
          lum,
          lum,
        );
      }
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), grainPaint);
    }

    // 2. CRT scanlines
    final scanPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.42)
      ..strokeWidth = 1.6;
    for (double y = 0; y < size.height; y += 4.0) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scanPaint);
    }

    // 3. Oppressive blood-red / pitch-black tunnel-vision vignette
    final vignetteRect = Offset.zero & size;
    final vignette = RadialGradient(
      center: Alignment.center,
      radius: isFatal ? 0.78 : 0.88,
      colors: [
        Colors.transparent,
        const Color(0xFF1A0005).withValues(alpha: isFatal ? 0.62 : 0.38),
        const Color(0xFF280008).withValues(alpha: isFatal ? 0.88 : 0.62),
      ],
      stops: const [0.35, 0.78, 1.0],
    );
    canvas.drawRect(
      vignetteRect,
      Paint()..shader = vignette.createShader(vignetteRect),
    );

    // 4. Violent glitch tear bands
    final bandCount = isFatal ? 16 : 8;
    final glitchActive = isFatal
        ? (progress >= 0.12 && progress <= 0.78)
        : (progress >= 0.22 && progress <= 0.64);
    if (glitchActive) {
      for (int i = 0; i < bandCount; i++) {
        final y = rng.nextDouble() * size.height;
        final h = 1.5 + rng.nextDouble() * (isFatal ? 18.0 : 9.0);
        final pick = rng.nextInt(4);
        final c = pick == 0 || pick == 1
            ? const Color(0xFFFF1E38)
            : pick == 2
                ? const Color(0xFF00F0FF)
                : Colors.white;
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, h),
          Paint()..color = c.withValues(alpha: isFatal ? 0.18 : 0.11),
        );
      }
    }

    // 5. Fatal CRT implosion white-crimson horizontal slit
    if (isFatal && progress >= 0.48 && progress <= 0.58) {
      final cy = size.height * 0.5;
      canvas.drawLine(
        Offset(0, cy),
        Offset(size.width, cy),
        Paint()
          ..color = const Color(0xFFFF2438).withValues(alpha: 0.55)
          ..strokeWidth = 9.0,
      );
      canvas.drawLine(
        Offset(0, cy),
        Offset(size.width, cy),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.92)
          ..strokeWidth = 2.4,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HorrorBackdropPainter old) =>
      old.progress != progress || old.isFatal != isFatal;
}

/// Persistent full-screen dead-terminal static snow overlay.
/// Only active when signal reaches 0 (locked); 1..4 bars have zero screen cracks
/// or visual obstruction (text glitching handles 1..3 bar signal degradation).
class SignalScreenEffectOverlay extends StatefulWidget {
  final int signalBars;
  final Widget child;

  const SignalScreenEffectOverlay({
    super.key,
    required this.signalBars,
    required this.child,
  });

  @override
  State<SignalScreenEffectOverlay> createState() =>
      _SignalScreenEffectOverlayState();
}

class _SignalScreenEffectOverlayState extends State<SignalScreenEffectOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant SignalScreenEffectOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.signalBars != widget.signalBars) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (widget.signalBars <= 0) {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    } else {
      _ctrl.stop();
      _ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.signalBars > 0) {
      return widget.child;
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) => CustomPaint(
                  painter: _DeadTerminalStaticPainter(phase: _ctrl.value),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DeadTerminalStaticPainter extends CustomPainter {
  final double phase;

  const _DeadTerminalStaticPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final frameSeed = (phase * 72).floor();
    final rng = math.Random(frameSeed * 997 + 13);

    // Blood-dark vignette
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: 0.84,
          colors: [
            const Color(0xFF0A0002).withValues(alpha: 0.12),
            const Color(0xFF240008).withValues(alpha: 0.44),
            const Color(0xFF1A0004).withValues(alpha: 0.74),
          ],
          stops: const [0.28, 0.74, 1.0],
        ).createShader(rect),
    );

    // Subtle scanlines
    final scanPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.24)
      ..strokeWidth = 1.2;
    for (double y = 0; y < size.height; y += 5.0) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scanPaint);
    }

    // Restless dead-channel static snow
    final p = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 240; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final isDash = rng.nextInt(4) == 0;
      final w = isDash ? (8.0 + rng.nextDouble() * 26.0) : 2.2;
      final h = isDash ? 1.5 : 2.2;
      final isRed = rng.nextInt(14) == 0;
      p.color = (isRed ? const Color(0xFFFF1E38) : Colors.white)
          .withValues(alpha: 0.05 + rng.nextDouble() * 0.14);
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), p);
    }
    if (frameSeed % 9 == 0) {
      final y = rng.nextDouble() * size.height;
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, 3.0 + rng.nextDouble() * 9.0),
        Paint()..color = const Color(0xFFFF1E38).withValues(alpha: 0.13),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DeadTerminalStaticPainter old) =>
      old.phase != phase;
}

class GlitchLinkRange {
  final int start;
  final int end;
  final VoidCallback onTap;

  const GlitchLinkRange({
    required this.start,
    required this.end,
    required this.onTap,
  });
}

/// Renders text (with optional clickable dictionary ranges) that randomly
/// glitches 1–3 characters for ~110–165ms as [signalBars] decreases, then
/// immediately restores so readability and gameplay are never impaired.
class GlitchableText extends StatefulWidget {
  final String text;
  final int signalBars;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final List<GlitchLinkRange> links;

  const GlitchableText(
    this.text, {
    super.key,
    required this.signalBars,
    this.style,
    this.maxLines,
    this.overflow,
    this.links = const [],
  });

  @override
  State<GlitchableText> createState() => _GlitchableTextState();
}

class _GlitchableTextState extends State<GlitchableText> {
  static const _glyphs = [
    '▓',
    '▒',
    '░',
    '╳',
    '¤',
    '§',
    '≠',
    '≡',
    '┼',
    '¿',
    '¥',
    '0',
    '1',
    '█',
  ];

  final math.Random _rng = math.Random();
  Timer? _nextTimer;
  Timer? _restoreTimer;
  Map<int, ({String glyph, Color color})> _corrupted = const {};
  double _jitterX = 0;

  @override
  void initState() {
    super.initState();
    _scheduleNext();
  }

  @override
  void didUpdateWidget(covariant GlitchableText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.signalBars != widget.signalBars ||
        oldWidget.text != widget.text) {
      _cancelTimers();
      if (widget.signalBars >= 4 && _corrupted.isNotEmpty) {
        _corrupted = const {};
        _jitterX = 0;
      }
      _scheduleNext();
    }
  }

  void _cancelTimers() {
    _nextTimer?.cancel();
    _nextTimer = null;
    _restoreTimer?.cancel();
    _restoreTimer = null;
  }

  void _scheduleNext() {
    if (widget.signalBars >= 4 || widget.text.trim().isEmpty) return;

    // Lower signal -> higher glitch frequency, kept gentle so reading stays effortless
    int minWaitMs;
    int maxWaitMs;
    switch (widget.signalBars) {
      case 3:
        minWaitMs = 8500;
        maxWaitMs = 17000;
        break;
      case 2:
        minWaitMs = 4800;
        maxWaitMs = 10500;
        break;
      case 1:
        minWaitMs = 2400;
        maxWaitMs = 5600;
        break;
      default:
        minWaitMs = 1100;
        maxWaitMs = 2800;
        break;
    }

    final delayMs = minWaitMs + _rng.nextInt(maxWaitMs - minWaitMs);
    _nextTimer = Timer(Duration(milliseconds: delayMs), _triggerPulse);
  }

  void _triggerPulse() {
    if (!mounted || widget.signalBars >= 4) return;
    final chars = widget.text;
    if (chars.isEmpty) return;

    final maxGlitchChars = switch (widget.signalBars) {
      3 => 1,
      2 => 1,
      1 => math.min(2, chars.length),
      _ => math.min(3, chars.length),
    };
    final count = 1 + _rng.nextInt(math.max(1, maxGlitchChars));
    final map = <int, ({String glyph, Color color})>{};

    for (int i = 0; i < count; i++) {
      final idx = _rng.nextInt(chars.length);
      if (chars[idx].trim().isEmpty) continue;
      final glyph = _glyphs[_rng.nextInt(_glyphs.length)];
      final color = widget.signalBars <= 1
          ? (_rng.nextBool()
              ? const Color(0xFFFF3B52)
              : const Color(0xFF38BDF8))
          : (_rng.nextBool()
              ? const Color(0xFF7DD3FC)
              : AppTheme.textSecondary);
      map[idx] = (glyph: glyph, color: color);
    }

    if (map.isEmpty) {
      _scheduleNext();
      return;
    }

    final holdMs = switch (widget.signalBars) {
      3 => 85,
      2 => 100,
      1 => 120,
      _ => 145,
    };

    setState(() {
      _corrupted = map;
      _jitterX = widget.signalBars <= 1
          ? (_rng.nextDouble() * 1.6 - 0.8)
          : (_rng.nextDouble() * 0.8 - 0.4);
    });

    _restoreTimer = Timer(Duration(milliseconds: holdMs), () {
      if (!mounted) return;
      setState(() {
        _corrupted = const {};
        _jitterX = 0;
      });
      _scheduleNext();
    });
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  List<InlineSpan> _buildRangeSpans(
    int start,
    int end,
    TextStyle? segmentStyle,
    VoidCallback? onTap,
  ) {
    final text = widget.text;
    // Fast path: no corrupted chars inside [start, end)
    bool hasGlitchInRange = false;
    for (final k in _corrupted.keys) {
      if (k >= start && k < end) {
        hasGlitchInRange = true;
        break;
      }
    }
    if (!hasGlitchInRange) {
      return [
        TextSpan(
          text: text.substring(start, end),
          style: segmentStyle,
          recognizer: onTap == null
              ? null
              : (TapGestureRecognizer()..onTap = onTap),
        ),
      ];
    }

    final out = <InlineSpan>[];
    int bufStart = start;
    for (int i = start; i < end; i++) {
      final g = _corrupted[i];
      if (g != null) {
        if (i > bufStart) {
          out.add(TextSpan(
            text: text.substring(bufStart, i),
            style: segmentStyle,
            recognizer: onTap == null
                ? null
                : (TapGestureRecognizer()..onTap = onTap),
          ));
        }
        out.add(TextSpan(
          text: g.glyph,
          style: (segmentStyle ?? widget.style ?? const TextStyle())
              .copyWith(color: g.color, fontWeight: FontWeight.w600),
          recognizer: onTap == null
              ? null
              : (TapGestureRecognizer()..onTap = onTap),
        ));
        bufStart = i + 1;
      }
    }
    if (bufStart < end) {
      out.add(TextSpan(
        text: text.substring(bufStart, end),
        style: segmentStyle,
        recognizer: onTap == null
            ? null
            : (TapGestureRecognizer()..onTap = onTap),
      ));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = widget.style ??
        const TextStyle(
          fontSize: 15,
          height: 1.42,
          color: AppTheme.textPrimary,
        );

    Widget content;
    if (widget.links.isEmpty && _corrupted.isEmpty) {
      content = Text(
        widget.text,
        style: baseStyle,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      );
    } else {
      final spans = <InlineSpan>[];
      int cursor = 0;
      for (final link in widget.links) {
        if (link.start < cursor) continue;
        if (link.start > cursor) {
          spans.addAll(_buildRangeSpans(cursor, link.start, null, null));
        }
        spans.addAll(_buildRangeSpans(
          link.start,
          link.end,
          const TextStyle(
            color: AppTheme.accentBlue,
            decoration: TextDecoration.underline,
            decorationColor: AppTheme.accentBlue,
            fontWeight: FontWeight.w500,
          ),
          link.onTap,
        ));
        cursor = link.end;
      }
      if (cursor < widget.text.length) {
        spans.addAll(_buildRangeSpans(cursor, widget.text.length, null, null));
      }

      content = Text.rich(
        TextSpan(style: baseStyle, children: spans),
        maxLines: widget.maxLines,
        overflow: widget.overflow ?? TextOverflow.clip,
      );
    }

    if (_jitterX == 0) return content;
    return Transform.translate(offset: Offset(_jitterX, 0), child: content);
  }
}
