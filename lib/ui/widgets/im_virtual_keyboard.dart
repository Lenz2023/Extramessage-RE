import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Built-in dark virtual keyboard for narrative IM replies.
/// Tapping any character key reveals the predetermined reply text in the input box;
/// backspacing to empty cycles to the next reply option automatically.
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
    return Container(
      width: double.infinity,
      color: const Color(0xFF101114),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
          // Top subtle IME candidate / hint strip (no spoilers!)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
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
                                ? AppTheme.accentBlue.withValues(alpha: 0.45)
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
                  onTap: onHide,
                  child: const Padding(
                    padding: EdgeInsets.only(left: 6),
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
          const SizedBox(height: 6),
          // Row 2
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: _buildKeyRow(_row2),
          ),
          const SizedBox(height: 6),
          // Row 3: [清空换句] + Z..M + [退格]
          Row(
            children: [
              _ActionKey(
                flex: 15,
                onTap: onClearAndSwitch,
                color: const Color(0xFF202127),
                child: const Icon(Icons.sync_rounded,
                    size: 17, color: AppTheme.textSecondary),
              ),
              const SizedBox(width: 4),
              ..._row3.map(
                (k) => Expanded(
                  flex: 10,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: _CharKey(label: k, onTap: onAnyCharKey),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _ActionKey(
                flex: 15,
                onTap: onBackspace,
                onLongPress: onClearAndSwitch,
                color: const Color(0xFF202127),
                child: const Icon(Icons.backspace_outlined,
                    size: 17, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Row 4: inset from large curved screen corners
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                _ActionKey(
                  flex: 20,
                  radius: 10,
                  onTap: onClearAndSwitch,
                  color: const Color(0xFF202127),
                  child: const Text(
                    '换句',
                    style:
                        TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                _ActionKey(
                  flex: 54,
                  radius: 10,
                  onTap: onAnyCharKey,
                  color: const Color(0xFF27282F),
                  child: const Text(
                    '空格 · 敲击输入',
                    style:
                        TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                _ActionKey(
                  flex: 24,
                  radius: 10,
                  onTap: hasText ? onSendOrComplete : onAnyCharKey,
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
                      color: hasText ? Colors.white : AppTheme.textSecondary,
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
    );
  }

  Widget _buildKeyRow(List<String> keys) {
    return Row(
      children: keys
          .map(
            (k) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _CharKey(label: k, onTap: onAnyCharKey),
              ),
            ),
          )
          .toList(growable: false),
    );
  }
}

class _CharKey extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _CharKey({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF2B2D34),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          height: 42,
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionKey extends StatelessWidget {
  final int flex;
  final double radius;
  final Color color;
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ActionKey({
    required this.flex,
    this.radius = 8,
    required this.color,
    required this.child,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          onLongPress: onLongPress,
          child: SizedBox(
            height: 42,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
