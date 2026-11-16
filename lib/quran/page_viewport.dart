import 'package:flutter/material.dart';
// Emitted by the locally patched QCF renderer during page layout.
// ignore: implementation_imports
import 'package:qcf_quran/src/qcf_page.dart' show QooutQuranPageMetrics;

/// QCF uses a portrait canvas sized from the available width. In landscape the
/// canvas scrolls vertically instead of shrinking the Quran to fit the height.
class QuranPageViewport extends StatefulWidget {
  const QuranPageViewport({super.key, required this.page, required this.child});
  final int page;
  final Widget child;
  @override
  State<QuranPageViewport> createState() => _QuranPageViewportState();
}

class _QuranPageViewportState extends State<QuranPageViewport> {
  final scroll = ScrollController();
  final _pageHeights = <int, ({double height, double line, double natural})>{};
  bool _onPageMetrics(QooutQuranPageMetrics metrics) {
    final next = (
      height: metrics.height,
      line: metrics.lineHeight,
      natural: metrics.layoutHeight,
    );
    if (_pageHeights[metrics.page] != next) {
      if (metrics.page == widget.page)
        setState(() => _pageHeights[metrics.page] = next);
      else
        _pageHeights[metrics.page] = next;
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant QuranPageViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) scroll.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final media = MediaQuery.of(context);
      final landscape = box.maxWidth > box.maxHeight;
      // Keep QCF in its phone typography tier. A wide virtual viewport selects
      // the package's tablet tier (15px), which defeats landscape enlargement.
      const referenceWidth = 400.0;
      final pageWidth = referenceWidth;
      // Reserve enough reference height for all 15 lines and surah headers.
      // Extending only scroll padding cannot recover text clipped by PageView.
      const landscapePageRatio = 2.8;
      final canvasHeight = landscape
          ? referenceWidth * landscapePageRatio
          : box.maxHeight * referenceWidth / box.maxWidth;
      final canvas = MediaQuery(
        data: media.copyWith(
          size: Size(pageWidth, canvasHeight),
          textScaler: TextScaler.noScaling,
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'KFGQPC Uthman Taha Naskh',
            fontSize: 14,
            fontWeight: FontWeight.normal,
            fontStyle: FontStyle.normal,
          ),
          child: SizedBox(
            width: pageWidth,
            height: canvasHeight,
            child: widget.child,
          ),
        ),
      );
      final metrics = _pageHeights[widget.page];
      final fit = metrics != null && metrics.natural > canvasHeight
          ? canvasHeight / metrics.natural
          : 1.0;
      final visibleHeight = metrics == null
          ? canvasHeight
          : (metrics.height + metrics.line) * fit;
      return NotificationListener<QooutQuranPageMetrics>(
        onNotification: _onPageMetrics,
        child: SingleChildScrollView(
          controller: scroll,
          primary: false,
          physics: landscape
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          child: SizedBox(
            width: box.maxWidth,
            height: landscape
                ? visibleHeight * box.maxWidth / referenceWidth
                : box.maxHeight,
            child: FittedBox(
              fit: BoxFit.fitWidth,
              clipBehavior: Clip.hardEdge,
              alignment: Alignment.topCenter,
              child: canvas,
            ),
          ),
        ),
      );
    },
  );
}
