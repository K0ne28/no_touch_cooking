/// Höchste Dauer eines eigenen Timers.
const maxTimerMinutes = 60;

const _ones = [
  '', 'eins', 'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', 'acht', 'neun', 'zehn', 'elf', 'zwölf', //
  'dreizehn', 'vierzehn', 'fünfzehn', 'sechzehn', 'siebzehn', 'achtzehn', 'neunzehn',
];
const _tens = {2: 'zwanzig', 3: 'dreißig', 4: 'vierzig', 5: 'fünfzig', 6: 'sechzig'};

/// Zahlwort für 1 bis [maxTimerMinutes].
String germanNumber(int n) {
  if (n < 20) return _ones[n];
  final ten = _tens[n ~/ 10]!;
  final one = n % 10;
  if (one == 0) return ten;
  return '${one == 1 ? 'ein' : _ones[one]}und$ten';
}

/// Gesprochene Dauer, z. B. "fünf minuten".
String minutesPhrase(int n) => n == 1 ? 'eine minute' : '${germanNumber(n)} minuten';

final Map<String, int> numberWords = {
  for (var n = 1; n <= maxTimerMinutes; n++) germanNumber(n): n,
  'eine': 1,
  'ein': 1,
};
