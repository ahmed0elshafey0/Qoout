/// Normalizes displayed numerals in the Home dashboard to western (0-9) digits.
/// Only changes the glyphs, not the underlying date, prayer time, or count.
String homeAsciiDigits(String text) => text.replaceAllMapped(
  RegExp(r'[\u0660-\u0669\u06F0-\u06F9]'),
  (match) {
    final unit = match.group(0)!.codeUnitAt(0);
    final digit = unit >= 0x06F0 ? unit - 0x06F0 : unit - 0x0660;
    return digit.toString();
  },
);
