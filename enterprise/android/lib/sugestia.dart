// RENGER RC 1.6: podpowiedź przy wyjeździe – czy przejrzeć pakę dokładniej i dlaczego.
// Czyste reguły (bez „zgadywania”, co jest na zdjęciu). Decyzję podejmuje pracownik.
class Sugestia {
  const Sugestia(this.poziom, this.powody);
  final int poziom; // 0 – nic szczególnego, 1 – rzuć okiem jeszcze raz, 2 – przejrzyj pakę dokładniej
  final List<String> powody;
  Map<String, dynamic> toJson() => {'poziom': poziom, 'powody': powody};
}

const kPusta = 'pusta';

Sugestia ocenPake({
  required List<String> naWjezdzie,
  List<String> brak = const [],
  List<String> doszlo = const [],
  int strefy = 0,
  bool zdjecieOk = true,
  bool? awizowany,
  int niezgodne = 0,
}) {
  final mocne = <String>[], slabe = <String>[];
  final pusta = naWjezdzie.length == 1 && naWjezdzie.first == kPusta;
  if (doszlo.isNotEmpty) mocne.add(pusta ? 'Auto wjechało puste, a teraz jest: ${doszlo.join(', ')}' : 'Doszło: ${doszlo.join(', ')}');
  if (niezgodne > 0) mocne.add('To auto miało już niezgodności: $niezgodne w ostatnich 90 dniach');
  if (pusta && strefy > 0 && doszlo.isEmpty) mocne.add('Auto wjechało puste, a zdjęcia się różnią');
  if (strefy >= 3 && !pusta) mocne.add('Dużo różnic na zdjęciu: $strefy');
  if (strefy > 0 && strefy < 3 && !pusta) slabe.add('Różnice na zdjęciu: $strefy');
  if (brak.isNotEmpty) slabe.add('Brakuje: ${brak.join(', ')}');
  if (!zdjecieOk) slabe.add('Zdjęć nie da się porównać');
  if (awizowany == false) slabe.add('Auto bez ważnej awizacji');
  if (naWjezdzie.isEmpty) slabe.add('Przy wjeździe nie zapisano, co jest na pace');
  final p = mocne.isNotEmpty || slabe.length >= 2 ? 2 : slabe.length;
  return Sugestia(p, [...mocne, ...slabe]);
}

/// „palety ×3” z nazwy i liczby
String opisRzeczy(String n, int ile) => ile > 1 ? '$n ×$ile' : n;
