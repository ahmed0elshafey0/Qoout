import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';
import '../app_localizations.dart';

Future<T?> showZakatChoice<T>(BuildContext context,
        {required String title,
        required List<T> values,
        required String Function(T) label,
        required String Function(T) detail,
        required bool Function(T, String) matches,
        required T selected}) =>
    showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _ZakatChoice<T>(
            title: title,
            values: values,
            label: label,
            detail: detail,
            matches: matches,
            selected: selected));

class _ZakatChoice<T> extends StatefulWidget {
  const _ZakatChoice(
      {required this.title,
      required this.values,
      required this.label,
      required this.detail,
      required this.matches,
      required this.selected});
  final String title;
  final List<T> values;
  final String Function(T) label, detail;
  final bool Function(T, String) matches;
  final T selected;
  @override
  State<_ZakatChoice<T>> createState() => _ZakatChoiceState<T>();
}

class _ZakatChoiceState<T> extends State<_ZakatChoice<T>> {
  final query = TextEditingController();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.values
        .where((v) => widget.matches(v, query.text))
        .toList()
      ..sort((a, b) => widget.label(a).compareTo(widget.label(b)));
    return Directionality(
        textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
        child: FractionallySizedBox(
            heightFactor: .85,
            child: Padding(
                padding: EdgeInsets.fromLTRB(
                    16, 12, 16, MediaQuery.viewInsetsOf(context).bottom),
                child: Column(children: [
                  Row(children: [
                    Expanded(
                        child: Text(widget.title,
                            style: const TextStyle(
                                fontSize: 19, fontWeight: FontWeight.bold))),
                    IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close))
                  ]),
                  TextField(
                      key: const ValueKey('zakat_choice_search'),
                      controller: query,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                          labelText: tr(
                              'بحث بالاسم أو الرمز', 'Search by name or code'),
                          prefixIcon: const Icon(Icons.search))),
                  const SizedBox(height: 8),
                  Expanded(
                      child: values.isEmpty
                          ? Center(
                              child: Text(tr('لا توجد نتائج', 'No results')))
                          : ListView.builder(
                              itemCount: values.length,
                              itemBuilder: (_, i) {
                                final value = values[i];
                                return ListTile(
                                    title: Text(widget.label(value)),
                                    subtitle: Text(widget.detail(value)),
                                    trailing: value == widget.selected
                                        ? const Icon(Icons.check)
                                        : null,
                                    onTap: () => Navigator.pop(context, value));
                              })),
                ]))));
  }
}
