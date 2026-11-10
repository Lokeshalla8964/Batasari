import 'package:flutter/material.dart';

import '../theme/look.dart';

/// A paragraph cut to [lines] lines with "Read more" under it; a tap
/// opens the rest, "Read less" closes it. No link when it already fits.
/// Lokesh, 10 Nov 2026: a place's About in two lines, more on a tap.
class ReadMoreText extends StatefulWidget {
  const ReadMoreText(this.text, {super.key, this.lines = 2, this.style});

  final String text;
  final int lines;
  final TextStyle? style;

  @override
  State<ReadMoreText> createState() => _ReadMoreTextState();
}

class _ReadMoreTextState extends State<ReadMoreText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final style = DefaultTextStyle.of(context).style.merge(widget.style);

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: widget.lines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final longer = painter.didExceedMaxLines;
        painter.dispose();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: _open ? null : widget.lines,
              overflow: _open ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (longer)
              InkWell(
                onTap: () => setState(() => _open = !_open),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    _open ? "Read less" : "Read more",
                    style: TextStyle(
                      fontFamily: LookText.text,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: l.ink,
                      decoration: TextDecoration.underline,
                      decorationColor: l.ink,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
