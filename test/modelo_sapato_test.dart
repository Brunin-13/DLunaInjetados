import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/modelo_sapato.dart';

void main() {
  test('guarda pares por hora como texto livre', () {
    final modelo = ModeloSapato(nome: 'Tênis Runner', paresPorHora: '100-130');

    final mapa = modelo.toMap();
    expect(mapa['pares_por_hora'], '100-130');

    final copia = ModeloSapato.fromMap({
      ...mapa,
      'id': 'modelo-1',
      'criado_em': 1700000000000,
    });
    expect(copia.paresPorHora, '100-130');
  });

  test('aceita modelos antigos sem pares por hora', () {
    final modelo = ModeloSapato.fromMap({
      'nome': 'Modelo antigo',
      'criado_em': 1700000000000,
    });

    expect(modelo.paresPorHora, isNull);
  });
}
