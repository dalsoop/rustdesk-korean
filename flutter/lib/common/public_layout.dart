// Korean fork, RustDesk Public flavor: layout rules of the home window that
// do not need Flutter, so they are tested on their own.

const double kOnPremCardMinWidth = 240;
const double kOnPremCardSpacing = 12;

/// Width of each device card so that the cards of a row fill [available]:
/// as many columns as fit at [kOnPremCardMinWidth], then stretched. Rounded
/// down to whole pixels, because Wrap adds the widths one by one and a sum a
/// rounding error above [available] would push the last card to a new row.
double onPremCardWidth(double available) {
  if (available <= kOnPremCardMinWidth) return available < 0 ? 0 : available;
  final columns = ((available + kOnPremCardSpacing) /
          (kOnPremCardMinWidth + kOnPremCardSpacing))
      .floor();
  return ((available - kOnPremCardSpacing * (columns - 1)) / columns)
      .floorToDouble();
}

final RegExp _hangulWordInside = RegExp(
    r'(?<=[\uAC00-\uD7A3])(?=\S)|(?<=\S)(?=[\uAC00-\uD7A3])',
    unicode: true);

/// Korean text that breaks lines only at spaces, as Korean is set (CSS
/// `word-break: keep-all`). Flutter otherwise breaks between any two Hangul
/// syllables, which splits words such as "허용하면" across lines. A word
/// joiner (U+2060, invisible) goes next to every Hangul syllable that touches
/// another character.
String keepKoreanWords(String text) =>
    text.replaceAll(_hangulWordInside, '\u2060');

final RegExp _gujoProductIdPattern = RegExp(
    r'<key>\s*GujoProductID\s*</key>\s*<integer>\s*\d+\s*</integer>');

/// Whether a macOS XML Info.plist carries the Cloud Apps product identifier.
bool infoPlistHasGujoProductId(String plist) =>
    _gujoProductIdPattern.hasMatch(plist);
