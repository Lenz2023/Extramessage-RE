import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Built-in dark virtual keyboard for narrative IM replies.
/// Uses pointer-down multi-touch keys (`Listener`) instead of `InkWell` so
/// rapid two-thumb typing registers every tap at 0ms latency with zero drops.
class ImVirtualKeyboard extends StatelessWidget {
  final int currentOptionIndex;
  final int totalOptions;
  final Set<int> discoveredOptions;
  final bool allOptionsExplored;
  final bool canSend;
  final bool hasText;
  final VoidCallback onAnyCharKey;
  final VoidCallback onBackspace;
  final VoidCallback onClearAndSwitch;
  final VoidCallback onSendOrComplete;
  final VoidCallback onHide;

  const ImVirtualKeyboard({
    super.key,
    required this.currentOptionIndex,
    required this.totalOptions,
    required this.discoveredOptions,
    required this.allOptionsExplored,
    required this.canSend,
    required this.hasText,
    required this.onAnyCharKey,
    required this.onBackspace,
    required this.onClearAndSwitch,
    required this.onSendOrComplete,
    required this.onHide,
  });

  static const _row1 = ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'];
  static const _row2 = ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'];
  static const _row3 = ['Z', 'X', 'C', 'V', 'B', 'N', 'M'];

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        width: double.infinity,
        color: const Color(0xFF101114),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top subtle IME candidate / hint strip (no spoilers!)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  child: Row(
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(totalOptions, (i) {
                          final active = i == currentOptionIndex;
                          final seen = discoveredOptions.contains(i);
                          return Container(
                            width: active ? 16 : 6,
                            height: 6,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(3),
                              color: active
                                  ? AppTheme.bubbleRight
                                  : seen
                                      ? AppTheme.accentBlue.withValues(
                                          alpha: 0.45,
                                        )
                                      : Colors.white.withValues(alpha: 0.18),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          allOptionsExplored
                              ? (canSend
                                    ? '已解锁预览 · 按「发送」或 Enter 发出'
                                    : '已解锁预览 · 敲击输入或「换句」切换')
                              : hasText
                              ? (canSend
                                    ? '按「发送」或 Enter 发出 · 删空可换另一种说法'
                                    : '继续随意敲击输入 · 删空可换另一种说法')
                              : '随意敲击键盘输入回复（回复思路 ${currentOptionIndex + 1}/$totalOptions）',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onHide,
                        child: const Padding(
                          padding: EdgeInsets.only(left: 8, top: 2, bottom: 2),
                          child: Icon(
                            Icons.keyboard_hide_rounded,
                            size: 18,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Row 1
                _buildKeyRow(_row1),
                // Row 2
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: _buildKeyRow(_row2),
                ),
                // Row 3: [清空换句] + Z..M + [退格]
                Row(
                  children: [
                    _InstantKey(
                      flex: 15,
                      margin: const EdgeInsets.fromLTRB(2, 3, 4, 3),
                      onPress: onClearAndSwitch,
                      color: const Color(0xFF202127),
                      child: const Icon(
                        Icons.sync_rounded,
                        size: 17,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    for (final k in _row3)
                      _InstantKey(
                        flex: 10,
                        onPress: onAnyCharKey,
                        color: const Color(0xFF2B2D34),
                        child: Text(
                          k,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    _InstantKey(
                      flex: 15,
                      margin: const EdgeInsets.fromLTRB(4, 3, 2, 3),
                      onPress: onBackspace,
                      onHold: onClearAndSwitch,
                      color: const Color(0xFF202127),
                      child: const Icon(
                        Icons.backspace_outlined,
                        size: 17,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
                // Row 4: inset from large curved screen corners
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      _InstantKey(
                        flex: 20,
                        radius: 10,
                        margin: const EdgeInsets.fromLTRB(2, 3, 4, 3),
                        onPress: onClearAndSwitch,
                        color: const Color(0xFF202127),
                        child: const Text(
                          '换句',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      _InstantKey(
                        flex: 54,
                        radius: 10,
                        margin: const EdgeInsets.fromLTRB(4, 3, 4, 3),
                        onPress: onAnyCharKey,
                        color: const Color(0xFF27282F),
                        child: const Text(
                          '空格 · 敲击输入',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      _InstantKey(
                        flex: 24,
                        radius: 10,
                        margin: const EdgeInsets.fromLTRB(4, 3, 2, 3),
                        onPress: hasText ? onSendOrComplete : onAnyCharKey,
                        color: canSend
                            ? AppTheme.bubbleRight
                            : hasText
                                ? AppTheme.bubbleRight.withValues(alpha: 0.65)
                                : const Color(0xFF202127),
                        child: Text(
                          canSend ? '发送' : (hasText ? '补全' : '输入'),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: hasText
                                ? Colors.white
                                : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeyRow(List<String> keys) {
    return Row(
      children: [
        for (final k in keys)
          _InstantKey(
            flex: 1,
            onPress: onAnyCharKey,
            color: const Color(0xFF2B2D34),
            child: Text(
              k,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
      ],
    );
  }
}

/// Zero-latency pointer-down keycap with full multi-touch support, zero
/// GestureArena / touchSlop tap loss, zero dead-zone seams, and lightweight
/// local press highlighting (no Material InkRipple shaders).
class _InstantKey extends StatefulWidget {
  final int flex;
  final double radius;
  final EdgeInsets margin;
  final Color color;
  final Widget child;
  final VoidCallback onPress;
  final VoidCallback? onHold;

  const _InstantKey({
    required this.flex,
    this.radius = 8,
    this.margin = const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
    required this.color,
    required this.child,
    required this.onPress,
    this.onHold,
  });

  @override
  State<_InstantKey> createState() => _InstantKeyState();
}

class _InstantKeyState extends State<_InstantKey> {
  final Set<int> _activePointers = <int>{};
  Timer? _holdTimer;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  void _handlePointerDown(PointerDownEvent event) {
    final wasIdle = _activePointers.isEmpty;
    _activePointers.add(event.pointer);
    widget.onPress();
    if (wasIdle) {
      setState(() {});
      if (widget.onHold != null) {
        _holdTimer?.cancel();
        _holdTimer = Timer(const Duration(milliseconds: 450), () {
          if (mounted && _activePointers.isNotEmpty) {
            widget.onHold?.call();
          }
        });
      }
    }
  }

  void _handlePointerEnd(int pointer) {
    if (!_activePointers.remove(pointer)) return;
    if (_activePointers.isEmpty) {
      _holdTimer?.cancel();
      _holdTimer = null;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _activePointers.isNotEmpty;
    final bg = pressed
        ? (Color.lerp(widget.color, Colors.white, 0.18) ?? widget.color)
        : widget.color;
    return Expanded(
      flex: widget.flex,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _handlePointerDown,
        onPointerUp: (e) => _handlePointerEnd(e.pointer),
        onPointerCancel: (e) => _handlePointerEnd(e.pointer),
        child: Padding(
          padding: widget.margin,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(widget.radius),
            ),
            child: SizedBox(
              height: 42,
              child: Center(child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}
