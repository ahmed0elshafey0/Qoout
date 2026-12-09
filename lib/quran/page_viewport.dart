import 'package:flutter/material.dart';
// Emitted by the locally patched QCF renderer during page layout.
// ignore: implementation_imports
import 'package:qcf_quran/src/qcf_page.dart' show QooutQuranPageMetrics, QooutPageMeasurementScope;

/// QCF uses a portrait canvas sized from the available width. In landscape the
/// canvas scrolls vertically instead of shrinking the Quran to fit the height.
class QuranPageViewport extends StatefulWidget {
  const QuranPageViewport({
    super.key,
    required this.page,
    required this.child,
    this.header,
    this.footer,
  });

  final int page;
  final Widget child;
  final Widget? header;
  final Widget? footer;
  @override
  State<QuranPageViewport> createState() => _QuranPageViewportState();
}

class _QuranPageViewportState extends State<QuranPageViewport> {
  final scroll = ScrollController();
  final _pageHeights = <int, ({double height, double line, double natural})>{};
  (String, int) get _metricsKey => ('mushaf-page-metrics', widget.page);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.header == null) return;
    final stored = PageStorage.maybeOf(context)?.readState(
      context,
      identifier: _metricsKey,
    );
    if (stored is ({double height, double line, double natural})) {
      _pageHeights[widget.page] = stored;
    }
  }

  bool _onPageMetrics(QooutQuranPageMetrics metrics) {
    final next = (
      height: metrics.height,
      line: metrics.lineHeight,
      natural: metrics.layoutHeight,
    );
    if (_pageHeights[metrics.page] != next) {
      if (metrics.page == widget.page) {
        if (widget.header != null) {
          PageStorage.maybeOf(context)?.writeState(
            context,
            next,
            identifier: _metricsKey,
          );
        }
        setState(() => _pageHeights[metrics.page] = next);
      } else {
        _pageHeights[metrics.page] = next;
      }
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant QuranPageViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients && scroll.offset != 0) {
          scroll.jumpTo(0);
        }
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
      // Android may briefly report a zero-size box when moving to freeform.
      // Keep the reference canvas finite until real bounds are available.
      final width = box.maxWidth.isFinite
          ? box.maxWidth.clamp(1.0, double.infinity).toDouble()
          : 400.0;
      final height = box.maxHeight.isFinite
          ? box.maxHeight.clamp(1.0, double.infinity).toDouble()
          : 800.0;
      final scrollVertically =
          widget.header != null || widget.footer != null || height < width * 1.2;
      // Keep QCF in its phone typography tier. A wide virtual viewport selects
      // the package's tablet tier (15px), which defeats landscape enlargement.
      const referenceWidth = 400.0;
      const pageWidth = referenceWidth;
      // Reserve enough reference height for all 15 lines and surah headers.
      // Extending only scroll padding cannot recover text clipped by PageView.
      const landscapePageRatio = 2.8;
      final canvasHeight = scrollVertically
          ? referenceWidth * landscapePageRatio
          : (height * referenceWidth / width)
                .clamp(referenceWidth, referenceWidth * landscapePageRatio)
                .toDouble();
      final canvas = MediaQuery(
        data: media.copyWith(
          size: Size(pageWidth, canvasHeight),
          textScaler: TextScaler.noScaling,
          padding: EdgeInsets.zero,
          viewPadding: EdgeInsets.zero,
          viewInsets: EdgeInsets.zero,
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
            child: QooutPageMeasurementScope(
              enabled: scrollVertically,
              child: widget.child,
            ),
          ),
        ),
      );
      final metrics = _pageHeights[widget.page];
      final fit = metrics != null && metrics.natural > canvasHeight
          ? canvasHeight / metrics.natural
          : 1.0;
      final bottomClearanceScale = widget.footer == null ? 1.0 : 1.0 / 3.0;
      final visibleHeight = metrics == null
          ? canvasHeight
          : (metrics.height + metrics.line * bottomClearanceScale) * fit;
      return NotificationListener<QooutQuranPageMetrics>(
        onNotification: _onPageMetrics,
        child: SingleChildScrollView(
          controller: scroll,
          primary: false,
          physics: scrollVertically
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Preserve the pager's element when rotation adds or removes metadata.
              // Reattaching it would make PageController use its initial page again.
              widget.header ?? const SizedBox.shrink(),
              SizedBox(
                width: width,
                height: scrollVertically
                    ? visibleHeight * width / referenceWidth
                    : height,
                child: FittedBox(
                  fit: BoxFit.fitWidth,
                  clipBehavior: Clip.hardEdge,
                  alignment: Alignment.topCenter,
                  child: canvas,
                ),
              ),
              widget.footer ?? const SizedBox.shrink(),
            ],
          ),
        ),
      );
    },
  );
}
