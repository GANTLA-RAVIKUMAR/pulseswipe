#!/usr/bin/env python3
"""Restyle rail/dock actions: count UNDER the icon (TikTok style),
raw numbers instead of badges, and remove the Dislike action.

- Replaces _railAction with a circle + under-label version.
- Removes both Dislike _railAction calls (rail + mini dock).
- badgeLabel:formatCount -> underLabel:'<raw count>' for Like/Comment.
- Adds underLabel to Save ('Save') and Share (raw share count).
- Retunes rail size thresholds for the taller labelled items.
"""
import re
import sys
from pathlib import Path

PATH = Path(__file__).resolve().parent.parent / "lib" / "feed_page.dart"
text = PATH.read_text(encoding="utf-8")

NEW_METHOD = '''  Widget _railAction({
    required IconData icon,
    required String semanticLabel,
    required Color backgroundColor,
    required Color iconColor,
    required VoidCallback onPressed,
    String? underLabel,
    bool active = false,
    double size = 44,
  }) {
    final iconWidget = Icon(icon, size: size * 0.52, color: iconColor);
    // Count/label under the icon: white over the cover, dark on the
    // light mini-dock surfaces.
    final effectiveLabelColor = backgroundColor == PulseColors.muted
        ? PulseColors.foreground
        : Colors.white;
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
          width: size + 16,
          height: size + 4 + (underLabel != null ? 20 : 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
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
              if (underLabel != null) ...[
                const SizedBox(height: 2),
                Text(
                  underLabel,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: effectiveLabelColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
'''

def main() -> int:
    global text
    pattern = re.compile(r"  Widget _railAction\(\{.*?\n  \}\n", re.DOTALL)
    text, n = pattern.subn(NEW_METHOD, text, count=1)
    if n != 1:
        print("ERROR: _railAction not replaced", file=sys.stderr)
        return 1

    # Remove Dislike actions (rail + mini dock), incl. the preceding gap in the rail.
    dislike = re.compile(
        r"[ \t]*SizedBox\(height: gap\),\n"
        r"|[ \t]*_railAction\(\n"
        r"\s*icon: state\.isDisliked\(current\.id\)[\s\S]*?"
        r"onPressed: \(\) => state\.toggleDislike\(current\),\n"
        r"\s*\),\n"
    )
    # The alternation above would also eat standalone gaps; instead do it in two steps.
    text = re.sub(
        r"([ \t]*)_railAction\(\n"
        r"\s*icon: state\.isDisliked\(current\.id\)[\s\S]*?"
        r"onPressed: \(\) => state\.toggleDislike\(current\),\n"
        r"\s*\),\n",
        "",
        text,
    )
    # Collapse the double gap left in the rail (gap before + gap after Dislike).
    text = text.replace(
        "SizedBox(height: gap),\n                            SizedBox(height: gap),",
        "SizedBox(height: gap),",
    )
    text = text.replace(
        "SizedBox(height: gap),\n                          SizedBox(height: gap),",
        "SizedBox(height: gap),",
    )
    if "toggleDislike" in text:
        print("ERROR: Dislike action still present", file=sys.stderr)
        return 1

    # Counts under icons (raw numbers, TikTok style from the user's screenshot).
    text = text.replace(
        "badgeLabel: formatCount(current.likeCount),",
        "underLabel: '${current.likeCount}',",
    )
    text = text.replace(
        "badgeLabel: formatCount(current.commentCount),",
        "underLabel: '${current.commentCount}',",
    )
    if "badgeLabel" in text:
        print("ERROR: badgeLabel still present", file=sys.stderr)
        return 1

    # Save gets a word label; Share gets its raw count.
    text, n_save = re.subn(
        r"^([ \t]*)semanticLabel: 'Save',$",
        r"\1semanticLabel: 'Save',\n\1underLabel: 'Save',",
        text,
        flags=re.MULTILINE,
    )
    text, n_share = re.subn(
        r"^([ \t]*)semanticLabel: 'Share news card',$",
        r"\1semanticLabel: 'Share news card',\n\1underLabel: '${current.shareCount}',",
        text,
        flags=re.MULTILINE,
    )
    print(f"save labels added: {n_save}, share labels added: {n_share}")
    if n_save != 2 or n_share != 2:
        print("ERROR: expected 2 Save and 2 Share call sites", file=sys.stderr)
        return 1

    # Rail size thresholds for labelled (taller) items.
    text = text.replace(
        "final size = h >= 320 ? 48.0 : (h >= 290 ? 44.0 : 40.0);",
        "final size = h >= 325 ? 48.0 : (h >= 295 ? 44.0 : 40.0);",
    )
    text = text.replace(
        "final gap = h >= 260 ? 10.0 : 6.0;",
        "final gap = h >= 295 ? 10.0 : 6.0;",
    )

    PATH.write_text(text, encoding="utf-8")
    print("patched: counts under icons, Dislike removed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
