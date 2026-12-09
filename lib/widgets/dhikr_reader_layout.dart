import 'dart:math' as math;
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';

/// Shared guided-dhikr geometry. Header and controls are the only variable slots.
class DhikrReaderLayout extends StatelessWidget {
  const DhikrReaderLayout({super.key, required this.header, required this.text,
    required this.counterBuilder, required this.note, required this.controls});
  final Widget header;
  final String text;
  final Widget Function(BuildContext, double) counterBuilder;
  final Widget note;
  final Widget controls;
  @override
  Widget build(BuildContext context) => SafeArea(top: false,
    child: LayoutBuilder(builder: (context, viewport) {
      final height = math.max(560.0, viewport.maxHeight);
      final ring = math.min(viewport.maxWidth * .62, height * .32).clamp(100.0, 230.0).toDouble();
      final body = SizedBox(height: height, child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          header,
          const SizedBox(height: 8),
          Expanded(child: SizedBox(width: double.infinity, child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: LayoutBuilder(builder: (context, area) => Scrollbar(child: SingleChildScrollView(
              key: ValueKey(text),
              primary: false,
              physics: const BouncingScrollPhysics(),
              child: ConstrainedBox(constraints: BoxConstraints(minHeight: area.maxHeight),
                child: Center(child: Text(text, key: const ValueKey('dhikr_reader_text'),
                  textDirection: TextDirection.rtl, textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 20, height: 1.9, fontWeight: FontWeight.w600))),
              ),
            ))),
          ))),
          const SizedBox(height: 10),
          counterBuilder(context, ring),
          const SizedBox(height: 22),
          SizedBox(height: 20, child: note),
          const SizedBox(height: 2),
          SizedBox(height: 48, child: controls),
        ]),
      ));
      return height > viewport.maxHeight ? SingleChildScrollView(primary: false, child: body) : body;
    }),
  );
}
