#!/usr/bin/env python3
"""One-off restructure: bottom action dock -> right-side vertical rail.

- Replaces the _action method with _railAction (circular buttons).
- Removes the bottom dock container from NewsCardView.
- Inserts the rail (+ first-card gesture hint) into the cover Stack.
- Rebalances cover/text flex from 8/11 to 10/9.
Run from project root: python tool/patch_rail.py
"""
import re
import sys
from pathlib import Path

PATH = Path(__file__).resolve().parent.parent / "lib" / "feed_page.dart"
text = PATH.read_text(encoding="utf-8")

RAIL_METHOD = '''  Widget _railAction({
    required IconData icon,
    required String semanticLabel,
    required Color backgroundColor,
    required Color iconColor,
    required VoidCallback onPressed,
    String? badgeLabel,
    bool active = false,
    double size = 44,
  }) {
    final iconWidget = Icon(icon, size: size * 0.52, color: iconColor);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onPressed();
        },
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size + 4,
          height: size + 4,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey('$semanticLabel-$active-${icon.codePoint}'),
                tween: Tween(begin: active ? 0.55 : 1.0, end: 1.0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: backgroundColor,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ExcludeSemantics(child: iconWidget),
                ),
              ),
              if (badgeLabel != null)
                Positioned(
                  right: -2,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: PulseColors.foreground,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
'''

RAIL_INSERT = '''                if (showHint)
                  Positioned(
                    left: 12,
                    bottom: 12,
                    child: Chip(
                      avatar: const Icon(
                        Icons.swipe_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                      label: const Text(
                        'Swipe up/down \\u2022 Left: source',
                        style: TextStyle(fontSize: 10.5, color: Colors.white),
                      ),
                      backgroundColor: Colors.black.withValues(alpha: 0.45),
                      side: BorderSide.none,
                    ),
                  ),
                if (showActions)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final h = constraints.maxHeight.isFinite
                            ? constraints.maxHeight
                            : 400.0;
                        final size = h >= 340
                            ? 48.0
                            : (h >= 270 ? 44.0 : 40.0);
                        final gap = h >= 270 ? 10.0 : 6.0;
                        final glass = Colors.black.withValues(alpha: 0.38);
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _railAction(
                              icon: state.isLiked(current.id)
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              semanticLabel:
                                  'Like, ${formatCount(current.likeCount)} likes',
                              badgeLabel: formatCount(current.likeCount),
                              backgroundColor: state.isLiked(current.id)
                                  ? PulseColors.primary
                                  : glass,
                              iconColor: Colors.white,
                              active: state.isLiked(current.id),
                              size: size,
                              onPressed: () => state.toggleLike(current),
                            ),
                            SizedBox(height: gap),
                            _railAction(
                              icon: state.isDisliked(current.id)
                                  ? Icons.thumb_down_rounded
                                  : Icons.thumb_down_outlined,
                              semanticLabel: 'Dislike',
                              backgroundColor: state.isDisliked(current.id)
                                  ? PulseColors.primary
                                  : glass,
                              iconColor: Colors.white,
                              active: state.isDisliked(current.id),
                              size: size,
                              onPressed: () => state.toggleDislike(current),
                            ),
                            SizedBox(height: gap),
                            _railAction(
                              icon: Icons.mode_comment_outlined,
                              semanticLabel:
                                  'Comment, ${formatCount(current.commentCount)} comments',
                              badgeLabel: formatCount(current.commentCount),
                              backgroundColor: glass,
                              iconColor: Colors.white,
                              size: size,
                              onPressed: () =>
                                  showCommentsSheet(context, state, current),
                            ),
                            SizedBox(height: gap),
                            _railAction(
                              icon: state.isSaved(current.id)
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              semanticLabel: 'Save',
                              backgroundColor: state.isSaved(current.id)
                                  ? PulseColors.accent
                                  : glass,
                              iconColor: Colors.white,
                              active: state.isSaved(current.id),
                              size: size,
                              onPressed: () => state.toggleSave(current),
                            ),
                            SizedBox(height: gap),
                            _railAction(
                              icon: Icons.send_rounded,
                              semanticLabel: 'Share news card',
                              backgroundColor: PulseColors.accent,
                              iconColor: Colors.white,
                              size: size + 4,
                              onPressed: () =>
                                  showShareSheet(context, state, current),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
'''

def main() -> int:
    global text
    # 1. Flex rebalance (first occurrence of each).
    text = text.replace("flex: 8,", "flex: 10,", 1)
    text = text.replace("flex: 11,", "flex: 9,", 1)

    # 2. Replace _action method with _railAction.
    pattern = re.compile(r"  Widget _action\(\{.*?\n  \}\n", re.DOTALL)
    text, n = pattern.subn(RAIL_METHOD, text, count=1)
    if n != 1:
        print("ERROR: _action method not replaced", file=sys.stderr)
        return 1

    # 3. Remove the bottom dock block.
    start_marker = "        // ---- Bottom: action dock"
    start = text.find(start_marker)
    if start < 0:
        print("ERROR: dock start not found", file=sys.stderr)
        return 1
    end_marker = "\n      ],\n    );\n  }\n}"
    end = text.find(end_marker, start)
    if end < 0:
        print("ERROR: dock end not found", file=sys.stderr)
        return 1
    text = text[:start] + text[end + 1:]

    # 4. Insert rail + hint into the cover Stack (just before its closing ]).
    headline_marker = "// ---- Headline + summary"
    hidx = text.find(headline_marker)
    if hidx < 0:
        print("ERROR: headline marker not found", file=sys.stderr)
        return 1
    close_idx = text.rfind("\n              ],", 0, hidx)
    if close_idx < 0:
        print("ERROR: cover stack close not found", file=sys.stderr)
        return 1
    text = text[:close_idx] + "\n" + RAIL_INSERT + text[close_idx:]

    PATH.write_text(text, encoding="utf-8")
    print("patched feed_page.dart: dock -> right rail")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
