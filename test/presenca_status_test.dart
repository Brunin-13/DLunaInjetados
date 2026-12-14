import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/presenca.dart';
import 'package:producao_calcados/utils/status_presenca.dart';

void main() {
  final agora = DateTime(2026, 12, 14, 12);

  test('disponível quando há sinal e uso recentes', () {
    expect(
      StatusPresenca.efetivo(
        escolhido: StatusPresenca.disponivel,
        ultimoSinal: agora.subtract(const Duration(seconds: 30)),
        ultimoUso: agora.subtract(const Duration(minutes: 1)),
        souEu: false,
        agora: agora,
      ),
      StatusPresenca.disponivel,
    );
  });

  test('vira ausente após 10 minutos sem uso', () {
    expect(
      StatusPresenca.efetivo(
        escolhido: StatusPresenca.disponivel,
        ultimoSinal: agora.subtract(const Duration(seconds: 20)),
        ultimoUso: agora.subtract(
          const Duration(minutes: 10, seconds: 1),
        ),
        souEu: false,
        agora: agora,
      ),
      StatusPresenca.ausente,
    );
  });

  test('vira offline após 10 minutos sem sinal', () {
    expect(
      StatusPresenca.efetivo(
        escolhido: StatusPresenca.disponivel,
        ultimoSinal: agora.subtract(
          const Duration(minutes: 10, seconds: 1),
        ),
        ultimoUso: agora,
        souEu: false,
        agora: agora,
      ),
      StatusPresenca.offline,
    );
  });

  test('invisível aparece offline para os outros e invisível para si', () {
    final sinal = agora.subtract(const Duration(seconds: 10));
    expect(
      StatusPresenca.efetivo(
        escolhido: StatusPresenca.invisivel,
        ultimoSinal: sinal,
        ultimoUso: agora,
        souEu: false,
        agora: agora,
      ),
      StatusPresenca.offline,
    );
    expect(
      StatusPresenca.efetivo(
        escolhido: StatusPresenca.invisivel,
        ultimoSinal: sinal,
        ultimoUso: agora,
        souEu: true,
        agora: agora,
      ),
      StatusPresenca.invisivel,
    );
  });

  test('não perturbar e ausente escolhidos são mantidos', () {
    final sinal = agora.subtract(const Duration(seconds: 10));
    expect(
      StatusPresenca.efetivo(
        escolhido: StatusPresenca.naoPerturbar,
        ultimoSinal: sinal,
        ultimoUso: agora,
        souEu: false,
        agora: agora,
      ),
      StatusPresenca.naoPerturbar,
    );
    expect(
      StatusPresenca.efetivo(
        escolhido: StatusPresenca.ausente,
        ultimoSinal: sinal,
        ultimoUso: agora,
        souEu: false,
        agora: agora,
      ),
      StatusPresenca.ausente,
    );
  });

  test('lista offline mantém a data da última atualização', () {
    final atualizadoEm = DateTime(2026, 12, 14, 9, 35);
    final membro = MembroPresenca.fromMap({
      'user_id': 'u1',
      'nome': 'Bruno',
      'status': 'disponivel',
      'ultimo_sinal': '2026-12-14T12:00:00Z',
      'ultimo_sync': '2026-12-14T09:00:00Z',
      'alteracoes_hoje': 4,
    });
    final lista = ListaPresenca(
      membros: [membro],
      atualizadoEm: atualizadoEm,
      offline: true,
      mensagem: 'Sem conexão',
    );

    expect(lista.offline, isTrue);
    expect(lista.atualizadoEm, atualizadoEm);
    expect(lista.membros.single.nome, 'Bruno');
    expect(lista.membros.single.alteracoesHoje, 4);
    expect(lista.membros.single.status, StatusPresenca.disponivel);
    expect(lista.membros.single.ultimoSinal, isNotNull);
  });

  test('atividade entende data em milissegundos e não perde o contexto', () {
    final quando = DateTime.fromMillisecondsSinceEpoch(1765713600000);
    final item = AtividadePresenca.fromMap({
      'tipo': 'calcado',
      'tabela': 'calcados',
      'campo': 'criacao',
      'contexto': 'Modelo 4929 · Calçado 37',
      'data_hora': quando.millisecondsSinceEpoch,
    });

    expect(item.tipo, 'calcado');
    expect(item.contexto, 'Modelo 4929 · Calçado 37');
    expect(item.dataHora, quando);
  });
}
