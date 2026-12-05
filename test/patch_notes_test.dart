import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:producao_calcados/screens/patch_notes_screen.dart';

void main() {
  testWidgets('notas mostram um card para cada categoria', (tester) async {
    await tester.binding.setSurfaceSize(const Size(500, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(500, 2600),
            textScaler: TextScaler.linear(1.5),
          ),
          child: PatchNotesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Versão 1.9.2.5'), findsOneWidget);
    // As categorias são distribuídas entre as versões; a lista é preguiçosa,
    // então a conferência é feita nos dados e não só no que está na tela.
    for (final categoria in CategoriaNovidade.values) {
      expect(
        PatchNotesScreen.versoes.any(
          (versao) =>
              versao.secoes.any((secao) => secao.categoria == categoria),
        ),
        isTrue,
        reason: categoria.titulo,
      );
    }
    for (final secao in PatchNotesScreen.versoes.first.secoes) {
      expect(find.text(secao.categoria.titulo), findsWidgets);
    }
    expect(tester.takeException(), isNull);
  });

  test('a versão mais recente das notas é a atual do pubspec', () {
    final maisRecente = PatchNotesScreen.versoes.first;
    expect(maisRecente.versao, '1.9.2.5');
    expect(maisRecente.build, 32);
    expect(maisRecente.secoes, isNotEmpty);
  });

  test('cada versão tem seções com itens e nenhuma seção vazia', () {
    for (final versao in PatchNotesScreen.versoes) {
      expect(versao.secoes, isNotEmpty, reason: versao.versao);
      expect(versao.novidades, isNotEmpty, reason: versao.versao);
      for (final secao in versao.secoes) {
        expect(secao.itens, isNotEmpty, reason: versao.versao);
        for (final item in secao.itens) {
          expect(item.trim(), isNotEmpty, reason: versao.versao);
        }
      }
    }
  });

  test('as versões ficam em ordem decrescente de build', () {
    const versoes = PatchNotesScreen.versoes;
    for (var i = 1; i < versoes.length; i++) {
      expect(versoes[i].build, lessThan(versoes[i - 1].build));
    }
  });
}
