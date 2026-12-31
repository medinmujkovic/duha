/// Opis zadatka kao niz redova; red koji počinje s "[ ]" ili "[x]" je
/// stavka koja se štiklira direktno u tekstu.
class DescriptionLine {
  const DescriptionLine({required this.text, this.checkbox = false, this.checked = false});

  final String text;
  final bool checkbox;
  final bool checked;
}

class DescriptionLogic {
  DescriptionLogic._();

  static final _box = RegExp(r'^\s*(?:[-*]\s*)?\[( |x|X)\]\s?(.*)$');

  static List<DescriptionLine> parse(String description) {
    if (description.isEmpty) return const [];
    return [
      for (final line in description.split('\n'))
        if (_box.firstMatch(line) case final m?)
          DescriptionLine(text: m.group(2) ?? '', checkbox: true, checked: m.group(1)!.toLowerCase() == 'x')
        else
          DescriptionLine(text: line),
    ];
  }

  static String _format(DescriptionLine l) => l.checkbox ? '${l.checked ? '[x]' : '[ ]'} ${l.text}' : l.text;

  /// Opis u kojem je stavka u redu [lineIndex] (ne)označena.
  static String toggle(String description, int lineIndex) {
    final lines = parse(description);
    if (lineIndex < 0 || lineIndex >= lines.length || !lines[lineIndex].checkbox) return description;
    final l = lines[lineIndex];
    final out = [...lines]..[lineIndex] = DescriptionLine(text: l.text, checkbox: true, checked: !l.checked);
    return out.map(_format).join('\n');
  }

  /// Opis bez reda [lineIndex] (npr. kad stavka postane podzadatak).
  static String removeLine(String description, int lineIndex) {
    final lines = description.split('\n');
    if (lineIndex < 0 || lineIndex >= lines.length) return description;
    lines.removeAt(lineIndex);
    return lines.join('\n').trim();
  }

  /// Sve stavke neoznačene (novi primjerak ponavljajućeg zadatka).
  static String uncheckAll(String description) =>
      parse(description).map((l) => _format(l.checkbox ? DescriptionLine(text: l.text, checkbox: true) : l)).join('\n');

  /// Broj stavki i označenih stavki.
  static (int done, int total) progress(String description) {
    final boxes = parse(description).where((l) => l.checkbox).toList();
    return (boxes.where((l) => l.checked).length, boxes.length);
  }
}
