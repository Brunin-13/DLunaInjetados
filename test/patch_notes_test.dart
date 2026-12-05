import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/screens/patch_notes_screen.dart';

void main() {
  test('a versão mais recente das notas é a atual do pubspec', () {
    final maisRecente = PatchNotesScreen.versoes.first;
    expect(maisRecente.versao, '1.9.0');
    expect(maisRecente.build, 25);
    expect(maisRecente.novidades, isNotEmpty);
  });

  test('as versões ficam em ordem decrescente de build', () {
    const versoes = PatchNotesScreen.versoes;
    for (var i = 1; i < versoes.length; i++) {
      expect(versoes[i].build, lessThan(versoes[i - 1].build));
    }
  });
}
