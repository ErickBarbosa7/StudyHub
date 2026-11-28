import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/links.dart';

/// Texto con los enlaces subrayados y clicables (spec 003, Fase A).
class LinkifiedText extends StatefulWidget {
  const LinkifiedText(this.text, {super.key, required this.style, this.linkColor});

  final String text;
  final TextStyle style;

  /// Color del enlace; por defecto el del texto.
  final Color? linkColor;

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    final chunks = splitLinks(widget.text);
    if (chunks.every((c) => !c.isLink)) return Text(widget.text, style: widget.style);

    _disposeRecognizers();
    final linkStyle = widget.style.copyWith(
      color: widget.linkColor ?? widget.style.color,
      decoration: TextDecoration.underline,
      decorationColor: widget.linkColor ?? widget.style.color,
    );

    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [
          for (final chunk in chunks)
            if (chunk.isLink)
              TextSpan(
                text: chunk.text,
                style: linkStyle,
                mouseCursor: SystemMouseCursors.click,
                recognizer: (TapGestureRecognizer()
                  ..onTap = () => launchUrl(chunk.url!, mode: LaunchMode.externalApplication))
                  .also(_recognizers.add),
              )
            else
              TextSpan(text: chunk.text),
        ],
      ),
    );
  }
}

extension<T> on T {
  T also(void Function(T) action) {
    action(this);
    return this;
  }
}
