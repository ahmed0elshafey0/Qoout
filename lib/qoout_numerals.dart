import 'package:flutter/material.dart' as material;
import 'package:flutter/widgets.dart' hide Text;

const qooutIndicNumeralsKey = 'qoout_indic_numerals';
final qooutIndicNumerals = ValueNotifier<bool>(false);

final _anyDigits = RegExp(r'[0-9٠-٩۰-۹]');
final _westernDigits = RegExp(r'[٠-٩۰-۹]');
final _indicDigits = RegExp(r'[0-9۰-۹]');

String formatQooutNumerals(String text, {required bool indic}) {
  return text.replaceAllMapped(indic ? _indicDigits : _westernDigits, (match) {
    final code = match[0]!.codeUnitAt(0);
    final zero = code >= 0x06f0 ? 0x06f0 : (code >= 0x0660 ? 0x0660 : 0x30);
    return String.fromCharCode(code - zero + (indic ? 0x0660 : 0x30));
  });
}

class QooutNumeralScope extends InheritedWidget {
  const QooutNumeralScope({required this.indic, required super.child, super.key});

  final bool indic;

  static String of(BuildContext context, String value) {
    if (!_anyDigits.hasMatch(value)) {
      return value;
    }
    final scope = context.dependOnInheritedWidgetOfExactType<QooutNumeralScope>();
    return scope == null ? value : formatQooutNumerals(value, indic: scope.indic);
  }

  @override
  bool updateShouldNotify(QooutNumeralScope oldWidget) => indic != oldWidget.indic;
}

// Keep formatting at the display boundary. Values used by search, storage,
// native scheduling and text fields stay in their original representation.
class Text extends material.Text {
  const Text(
    super.data, {
    super.key,
    super.style,
    super.strutStyle,
    super.textAlign,
    super.textDirection,
    super.locale,
    super.softWrap,
    super.overflow,
    super.textScaleFactor,
    super.textScaler,
    super.maxLines,
    super.semanticsLabel,
    super.semanticsIdentifier,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.selectionColor,
    this.formatNumerals = true,
  });

  const Text.rich(
    super.textSpan, {
    super.key,
    super.style,
    super.strutStyle,
    super.textAlign,
    super.textDirection,
    super.locale,
    super.softWrap,
    super.overflow,
    super.textScaleFactor,
    super.textScaler,
    super.maxLines,
    super.semanticsLabel,
    super.semanticsIdentifier,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.selectionColor,
    this.formatNumerals = true,
  }) : super.rich();

  final bool formatNumerals;

  @override
  Widget build(BuildContext context) {
    if (!formatNumerals) return super.build(context);
    final original = textSpan;
    final formattedSpan = original == null ? null : _formatSpan(context, original);
    final value = data;
    final formattedText = value == null ? null : QooutNumeralScope.of(context, value);
    final label = semanticsLabel;
    final formattedLabel = label == null ? null : QooutNumeralScope.of(context, label);
    if (formattedText == value && identical(formattedSpan, original) && formattedLabel == label) {
      return super.build(context);
    }
    return material.Text.rich(
      formattedSpan ?? TextSpan(text: formattedText),
      style: style,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      // Flutter still supports this argument for existing callers.
      // ignore: deprecated_member_use
      textScaleFactor: textScaleFactor,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: formattedLabel,
      semanticsIdentifier: semanticsIdentifier,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      selectionColor: selectionColor,
    ).build(context);
  }

  static InlineSpan _formatSpan(BuildContext context, InlineSpan span) {
    if (span is! TextSpan) return span;
    final value = span.text;
    final formatted = value == null ? null : QooutNumeralScope.of(context, value);
    final label = span.semanticsLabel;
    final formattedLabel = label == null ? null : QooutNumeralScope.of(context, label);
    var childrenChanged = false;
    final children = span.children?.map((child) {
      final result = _formatSpan(context, child);
      childrenChanged = childrenChanged || !identical(result, child);
      return result;
    }).toList();
    if (formatted == value && formattedLabel == label && !childrenChanged) {
      return span;
    }
    return TextSpan(
      text: formatted,
      children: children,
      style: span.style,
      recognizer: span.recognizer,
      mouseCursor: span.mouseCursor,
      onEnter: span.onEnter,
      onExit: span.onExit,
      semanticsLabel: formattedLabel,
      semanticsIdentifier: span.semanticsIdentifier,
      locale: span.locale,
      spellOut: span.spellOut,
    );
  }
}

class QooutSelectableText extends StatelessWidget {
  const QooutSelectableText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.textDirection,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) => material.SelectableText(
        QooutNumeralScope.of(context, data),
        style: style,
        textAlign: textAlign,
        textDirection: textDirection,
      );
}
