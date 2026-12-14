import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/presenca.dart';
import '../utils/log_seguro.dart';
import '../utils/status_presenca.dart';
import 'db_service.dart';

/// Presença da equipe e atividade por membro (aba Mais → Usuários).
///
/// O servidor é a fonte da verdade: calcula o status efetivo (offline após
/// 10 min sem sinal, ausente após 10 min sem uso, invisível para os outros).
/// O aparelho guarda a última lista e a última atividade para mostrar sem
/// internet, sempre com a data em que foram atualizadas.
///
/// Tudo o que é pessoal (status escolhido, status pendente e a lista em cache,
/// que mostra o próprio "Invisível") fica guardado por conta. Em um aparelho
/// usado por mais de uma pessoa, ninguém herda a escolha de quem saiu.
class PresencaService {
  PresencaService._();

  static final PresencaService instance = PresencaService._();

  // Chaves das versões antigas, que guardavam tudo em um só lugar. São
  // apagadas no início para a escolha de uma pessoa não valer para outra.
  static const String _chaveAntigaStatus = 'presenca_status_escolhido';
  static const String _chaveAntigaPendente = 'presenca_status_pendente';
  static const String _chaveAntigaLista = 'presenca_lista_cache';
  static const String _chaveAntigaListaEm = 'presenca_lista_em';

  static const String _prefixoAtividade = 'presenca_atividade_';

  static String _chaveStatus(String userId) =>
      'presenca_status_escolhido_$userId';
  static String _chavePendente(String userId) =>
      'presenca_status_pendente_$userId';
  static String _chaveLista(String userId) => 'presenca_lista_cache_$userId';
  static String _chaveListaEm(String userId) => 'presenca_lista_em_$userId';

  static const Duration _intervaloSinal = Duration(seconds: 60);

  /// Status escolhido por esta pessoa, para a folha de seleção.
  static final ValueNotifier<String> statusEscolhido = ValueNotifier(
    StatusPresenca.disponivel,
  );

  Timer? _timer;
  bool _iniciado = false;
  bool _enviando = false;
  bool _interagiu = false;
  bool _sincronizou = false;

  bool get iniciado => _iniciado;

  static User? _usuarioAtual() {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      // Supabase indisponível (testes/offline).
      return null;
    }
  }

  /// Começa a enviar o sinal a cada 60 segundos enquanto o app está aberto.
  Future<void> iniciar() async {
    if (_iniciado) return;
    _iniciado = true;

    final usuario = _usuarioAtual();
    if (usuario == null) {
      // Sem conta: nenhuma escolha anterior deve aparecer. Libera o início
      // para tentar de novo quando a sessão estiver pronta (ex.: app abriu
      // antes de restaurar o login).
      _iniciado = false;
      statusEscolhido.value = StatusPresenca.disponivel;
      return;
    }

    await _limparChavesAntigas();
    final salvo = await DbService.instance.lerConfiguracao(
      _chaveStatus(usuario.id),
    );
    if (!_iniciado) return;
    statusEscolhido.value =
        salvo != null && StatusPresenca.escolhas.contains(salvo)
        ? salvo
        : StatusPresenca.disponivel;

    _timer?.cancel();
    _timer = Timer.periodic(_intervaloSinal, (_) {
      unawaited(_enviarSinal());
    });
    unawaited(_enviarSinal(primeiro: true));
    unawaited(_sincronizarStatusDoServidor());
  }

  /// Para o sinal quando o app vai para segundo plano.
  void parar() {
    _iniciado = false;
    _timer?.cancel();
    _timer = null;
  }

  /// Chamado em qualquer toque na tela: conta como uso para o status automático.
  void registrarInteracao() {
    _interagiu = true;
  }

  /// Chamado quando uma sincronização termina, para atualizar o "último sincronismo".
  void marcarSincronizado() {
    _sincronizou = true;
  }

  Future<void> _limparChavesAntigas() async {
    for (final chave in [
      _chaveAntigaStatus,
      _chaveAntigaPendente,
      _chaveAntigaLista,
      _chaveAntigaListaEm,
    ]) {
      try {
        await DbService.instance.excluirConfiguracao(chave);
      } catch (_) {
        // Banco antigo ou já limpo: nada a fazer.
      }
    }
  }

  Future<void> _enviarSinal({bool primeiro = false}) async {
    final usuario = _usuarioAtual();
    if (usuario == null || _enviando) return;

    _enviando = true;
    try {
      await _enviarStatusPendente(usuario.id);
      await Supabase.instance.client.rpc(
        'registrar_presenca',
        params: {
          'p_interagiu': _interagiu || primeiro,
          'p_sincronizou': _sincronizou,
        },
      );
      _interagiu = false;
      _sincronizou = false;
    } on PostgrestException catch (erro) {
      if (!_recursoAusente(erro)) {
        LogSeguro.erro('Sinal de presença não enviado', erro);
      }
    } catch (erro) {
      LogSeguro.erro('Sinal de presença não enviado', erro);
    } finally {
      _enviando = false;
    }
  }

  Future<void> _enviarStatusPendente(String userId) async {
    final pendente = await DbService.instance.lerConfiguracao(
      _chavePendente(userId),
    );
    if (pendente == null || pendente.isEmpty) return;
    if (!StatusPresenca.escolhas.contains(pendente)) return;
    await Supabase.instance.client.rpc(
      'definir_meu_status',
      params: {'p_status': pendente},
    );
    await DbService.instance.excluirConfiguracao(_chavePendente(userId));
  }

  /// Salva a escolha e tenta enviar. Sem conexão, fica pendente para o próximo
  /// sinal, mas o aparelho já mostra a escolha.
  Future<bool> definirStatus(String status) async {
    if (!StatusPresenca.escolhas.contains(status)) return false;
    statusEscolhido.value = status;

    final usuario = _usuarioAtual();
    if (usuario == null) {
      // Sem conta não há o que enviar nem onde guardar por pessoa.
      return false;
    }

    await DbService.instance.salvarConfiguracao(
      _chaveStatus(usuario.id),
      status,
    );

    try {
      await Supabase.instance.client.rpc(
        'definir_meu_status',
        params: {'p_status': status},
      );
      await DbService.instance.excluirConfiguracao(_chavePendente(usuario.id));
      return true;
    } catch (erro) {
      await DbService.instance.salvarConfiguracao(
        _chavePendente(usuario.id),
        status,
      );
      LogSeguro.erro('Status salvo para enviar depois', erro);
      return false;
    }
  }

  Future<void> _sincronizarStatusDoServidor() async {
    final usuario = _usuarioAtual();
    if (usuario == null) return;
    try {
      // Uma escolha feita offline ainda não chegou ao servidor: não deixa o
      // valor antigo sobrescrever a escolha local antes do envio.
      final pendente = await DbService.instance.lerConfiguracao(
        _chavePendente(usuario.id),
      );
      if (pendente != null && pendente.isNotEmpty) return;

      final linha = await Supabase.instance.client
          .from('presenca')
          .select('status_escolhido')
          .eq('user_id', usuario.id)
          .maybeSingle();
      final status = linha?['status_escolhido']?.toString();
      if (status == null || !StatusPresenca.escolhas.contains(status)) return;
      statusEscolhido.value = status;
      await DbService.instance.salvarConfiguracao(
        _chaveStatus(usuario.id),
        status,
      );
    } catch (_) {
      // Sem a migration ou sem internet: mantém a escolha local.
    }
  }

  /// Lista os membros com o status efetivo e a contagem de alterações do dia.
  Future<ListaPresenca> listar() async {
    final usuario = _usuarioAtual();
    if (usuario == null) {
      return const ListaPresenca(
        membros: [],
        offline: true,
        mensagem: 'Entre na conta para ver a equipe.',
      );
    }

    try {
      final resposta = await Supabase.instance.client.rpc('listar_usuarios');
      final membros = [
        for (final linha in resposta)
          MembroPresenca.fromMap(Map<String, dynamic>.from(linha)),
      ];
      final agora = DateTime.now();
      await _guardarLista(usuario.id, membros, agora);
      return ListaPresenca(membros: membros, atualizadoEm: agora);
    } on PostgrestException catch (erro) {
      return _listaDoCache(
        usuario.id,
        _recursoAusente(erro)
            ? 'Execute a migration 20261215_presenca_usuarios.sql no Supabase.'
            : null,
      );
    } catch (_) {
      return _listaDoCache(usuario.id);
    }
  }

  Future<void> _guardarLista(
    String userId,
    List<MembroPresenca> membros,
    DateTime em,
  ) async {
    try {
      await DbService.instance.salvarConfiguracao(
        _chaveLista(userId),
        jsonEncode([for (final membro in membros) membro.toCache()]),
      );
      await DbService.instance.salvarConfiguracao(
        _chaveListaEm(userId),
        '${em.millisecondsSinceEpoch}',
      );
    } catch (erro) {
      LogSeguro.erro('Lista de usuários não guardada', erro);
    }
  }

  Future<ListaPresenca> _listaDoCache(String userId, [String? mensagem]) async {
    try {
      final bruto = await DbService.instance.lerConfiguracao(
        _chaveLista(userId),
      );
      final em = int.tryParse(
        await DbService.instance.lerConfiguracao(_chaveListaEm(userId)) ?? '',
      );
      final membros = <MembroPresenca>[];
      if (bruto != null && bruto.isNotEmpty) {
        for (final item in jsonDecode(bruto) as List<dynamic>) {
          membros.add(
            MembroPresenca.fromMap(Map<String, dynamic>.from(item as Map)),
          );
        }
      }
      return ListaPresenca(
        membros: membros,
        atualizadoEm: em == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(em),
        offline: true,
        mensagem: mensagem,
      );
    } catch (_) {
      return ListaPresenca(
        membros: const [],
        offline: true,
        mensagem: mensagem,
      );
    }
  }

  /// Atividade recente de um membro. Sem internet, devolve a última salva.
  Future<ListaAtividade> atividade(
    String userId, {
    int limite = 20,
    DateTime? antesDe,
  }) async {
    final usuario = _usuarioAtual();
    if (usuario == null) {
      return const ListaAtividade(itens: [], offline: true);
    }

    try {
      final resposta = await Supabase.instance.client.rpc(
        'atividade_usuario',
        params: {
          'p_user': userId,
          'p_limite': limite,
          if (antesDe != null)
            'p_antes_de': antesDe.millisecondsSinceEpoch,
        },
      );
      final itens = [
        for (final linha in resposta)
          AtividadePresenca.fromMap(Map<String, dynamic>.from(linha)),
      ];
      // Só a primeira página substitui o cache: guardar uma página antiga
      // apagaria as alterações mais recentes do modo offline.
      if (antesDe == null) await _guardarAtividade(userId, itens);
      return ListaAtividade(
        itens: itens,
        temMais: itens.length >= limite,
        atualizadoEm: DateTime.now(),
      );
    } catch (_) {
      return _atividadeDoCache(userId);
    }
  }

  Future<void> _guardarAtividade(
    String userId,
    List<AtividadePresenca> itens,
  ) async {
    try {
      await DbService.instance.salvarConfiguracao(
        '$_prefixoAtividade$userId',
        jsonEncode([for (final item in itens) item.toCache()]),
      );
      await DbService.instance.salvarConfiguracao(
        '${_prefixoAtividade}em_$userId',
        '${DateTime.now().millisecondsSinceEpoch}',
      );
    } catch (erro) {
      LogSeguro.erro('Atividade não guardada', erro);
    }
  }

  Future<ListaAtividade> _atividadeDoCache(String userId) async {
    try {
      final bruto = await DbService.instance.lerConfiguracao(
        '$_prefixoAtividade$userId',
      );
      final em = int.tryParse(
        await DbService.instance.lerConfiguracao(
              '${_prefixoAtividade}em_$userId',
            ) ??
            '',
      );
      final itens = <AtividadePresenca>[];
      if (bruto != null && bruto.isNotEmpty) {
        for (final item in jsonDecode(bruto) as List<dynamic>) {
          itens.add(
            AtividadePresenca.fromMap(
              Map<String, dynamic>.from(item as Map),
            ),
          );
        }
      }
      return ListaAtividade(
        itens: itens,
        offline: true,
        atualizadoEm: em == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(em),
        temMais: false,
      );
    } catch (_) {
      return const ListaAtividade(itens: [], offline: true);
    }
  }

  bool _recursoAusente(PostgrestException erro) {
    return erro.code == 'PGRST202' ||
        erro.code == 'PGRST205' ||
        erro.code == '42P01' ||
        erro.code == '42883' ||
        erro.code == '42703' ||
        erro.message.toLowerCase().contains('could not find the function') ||
        erro.message.toLowerCase().contains('does not exist');
  }
}
