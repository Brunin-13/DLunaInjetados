import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/material_modelo.dart';

void main() {
  test('material data survives serialization for local and cloud storage', () {
    final criadoEm = DateTime(2026, 12, 1);
    final material = MaterialModelo(
      id: 'material-1',
      modeloId: 'modelo-1',
      titulo: 'EVA',
      densidadeGcm3: 0.18,
      volumeCm3: 240,
      pesoGramas: 43.2,
      criadoEm: criadoEm,
    );

    final restaurado = MaterialModelo.fromMap(material.toMap());

    expect(restaurado.id, material.id);
    expect(restaurado.modeloId, material.modeloId);
    expect(restaurado.titulo, material.titulo);
    expect(restaurado.densidadeGcm3, material.densidadeGcm3);
    expect(restaurado.volumeCm3, material.volumeCm3);
    expect(restaurado.pesoGramas, material.pesoGramas);
    expect(restaurado.criadoEm, criadoEm);
  });
}
