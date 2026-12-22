import 'package:flutter_test/flutter_test.dart';
import 'package:renger_nfc_patrol/sugestia.dart';

void main() {
  test('zgodna paka, awizowane auto: bez podpowiedzi', () => expect(ocenPake(naWjezdzie: ['palety ×3'], awizowany: true).poziom, 0));
  test('auto wjechało puste, a coś wywozi: przejrzyj dokładniej', () {
    final s = ocenPake(naWjezdzie: [kPusta], doszlo: ['kable']);
    expect(s.poziom, 2);
    expect(s.powody.single, 'Auto wjechało puste, a teraz jest: kable');
  });
  test('sam brak towaru (rozładunek) to tylko drugie spojrzenie', () => expect(ocenPake(naWjezdzie: ['palety ×3'], brak: ['palety ×3'], awizowany: true).poziom, 1));
  test('dwa słabsze sygnały razem: przejrzyj dokładniej', () => expect(ocenPake(naWjezdzie: ['palety'], brak: ['palety'], awizowany: false).poziom, 2));
  test('wcześniejsze niezgodności wystarczą', () => expect(ocenPake(naWjezdzie: ['palety'], niezgodne: 2).poziom, 2));
  test('puste auto i inne zdjęcie', () => expect(ocenPake(naWjezdzie: [kPusta], strefy: 1).poziom, 2));
  test('nieporównywalne zdjęcie i brak listy z wjazdu', () => expect(ocenPake(naWjezdzie: const [], zdjecieOk: false).powody.length, 2));
  test('brak danych o awizacji nie jest zarzutem', () => expect(ocenPake(naWjezdzie: ['palety']).poziom, 0));
  test('opis z liczbą', () => expect([opisRzeczy('palety', 3), opisRzeczy('narzędzia', 1)], ['palety ×3', 'narzędzia']));
}
