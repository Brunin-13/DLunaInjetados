import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/calcado.dart';

void main() {
  test('preserves the shoe weight when converting to and from a map', () {
    final calcado = Calcado(
      modeloId: 'modelo-1',
      numeracao: '38',
      pesoGramas: 245.5,
    );

    final restored = Calcado.fromMap(calcado.toMap());

    expect(restored.pesoGramas, 245.5);
  });

  test('keeps the weight optional for existing shoes', () {
    final calcado = Calcado(
      modeloId: 'modelo-1',
      numeracao: '38',
    );

    expect(Calcado.fromMap(calcado.toMap()).pesoGramas, isNull);
  });
}
