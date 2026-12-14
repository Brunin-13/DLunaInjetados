import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../utils/log_seguro.dart';
import 'db_service.dart';

/// Estado deste aparelho para a conta logada.
enum EstadoDispositivo { ativo, revogado, desconhecido }

/// Um aparelho que já entrou na fábrica.
class DispositivoFabrica {
  const DispositivoFabrica({
    required this.id,
    required this.userId,
    required this.nome,
    required this.plataforma,
    required this.modelo,
    this.vistoEm,
    this.revogadoEm,
  });

  final String id;
  final String userId;
  final String nome;
  final String plataforma;
  final String modelo;
  final DateTime? vistoEm;
  final DateTime? revogadoEm;

  bool get revogado => revogadoEm != null;
}

/// Registra o aparelho e confere se o administrador já o revogou.
///
/// A lista de aparelhos fica em `dispositivos` no Supabase. O id é gerado no
/// próprio celular e guardado no cofre do sistema; o servidor só aceita o
/// aparelho da conta autenticada e o administrador é o único que revoga.
/// Sem a migration (ou sem internet), o app não trava ninguém.
class DispositivoService {
  DispositivoService._();

  static final DispositivoService instance = DispositivoService._();

  static const String _chaveCofre = 'dluna_dispositivo_id';
  static const String _chaveLocal = 'dispositivo_id_local';
  static const String _chaveRevogado = 'dispositivo_revogado';

  final FlutterSecureStorage _cofre = const FlutterSecureStorage();
  static const Uuid _uuid = Uuid();

  /// Id estável deste aparelho (cofre com reserva no banco local).
  Future<String> id() async {
    String? salvo;
    try {
      salvo = await _cofre.read(key: _chaveCofre);
    } catch (_) {
      // Sem plugin do cofre (testes/desktop sem suporte): usa o banco local.
    }
    salvo ??= await DbService.instance.lerConfiguracao(_chaveLocal);
    if (salvo != null && salvo.trim().isNotEmpty) return salvo.trim();

    final novo = _uuid.v4();
    try {
      await _cofre.write(key: _chaveCofre, value: novo);
    } catch (_) {
      // A reserva abaixo já mantém o id entre aberturas neste aparelho.
    }
    await DbService.instance.salvarConfiguracao(_chaveLocal, novo);
    return novo;
  }

  /// Registra/atualiza este aparelho e devolve o estado dele.
  Future<EstadoDispositivo> verificar() async {
    final usuario = Supabase.instance.client.auth.currentUser;
    if (usuario == null) return EstadoDispositivo.ativo;

    final dispositivoId = await id();
    try {
      final resultado = await Supabase.instance.client.rpc(
        'registrar_dispositivo',
        params: {
          'p_id': dispositivoId,
          'p_nome': await _nomeAparelho(),
          'p_plataforma': Platform.operatingSystem,
          'p_modelo': await _modeloAparelho(),
        },
      );
      // A função devolve `false` quando a linha está revogada. Um retorno nulo
      // (versão antiga da função) é tratado como ativo.
      final ativo = resultado is bool ? resultado : true;
      await DbService.instance.salvarConfiguracao(
        _chaveRevogado,
        ativo ? '0' : '1',
      );
      return ativo ? EstadoDispositivo.ativo : EstadoDispositivo.revogado;
    } on PostgrestException catch (erro) {
      if (_recursoAusente(erro)) {
        // Migration ainda não executada: não bloqueia o aplicativo.
        return EstadoDispositivo.ativo;
      }
      // A migration nova nega a chamada quando a sessão pertence a um aparelho
      // revogado. É bloqueio, não falha de rede: não pode cair no cache antigo.
      if (_aparelhoBloqueado(erro)) {
        await DbService.instance.salvarConfiguracao(_chaveRevogado, '1');
        return EstadoDispositivo.revogado;
      }
      LogSeguro.erro('Verificação de aparelho pendente', erro);
      return _peloCache();
    } catch (erro) {
      LogSeguro.erro('Verificação de aparelho pendente', erro);
      return _peloCache();
    }
  }

  Future<EstadoDispositivo> _peloCache() async {
    final revogado = await DbService.instance.lerConfiguracao(_chaveRevogado);
    return revogado == '1'
        ? EstadoDispositivo.revogado
        : EstadoDispositivo.ativo;
  }

  Future<bool> estaRevogado() async =>
      (await verificar()) == EstadoDispositivo.revogado;

  /// Lista os aparelhos de todos os membros (só o administrador enxerga todos).
  Future<List<DispositivoFabrica>> listar() async {
    final resposta = await Supabase.instance.client
        .from('dispositivos')
        .select('id, user_id, nome, plataforma, modelo, visto_em, revogado_em')
        .order('visto_em', ascending: false);
    return [
      for (final linha in resposta)
        DispositivoFabrica(
          id: linha['id']?.toString() ?? '',
          userId: linha['user_id']?.toString() ?? '',
          nome: (linha['nome'] as String?)?.trim().isNotEmpty == true
              ? linha['nome'] as String
              : 'Aparelho sem nome',
          plataforma: (linha['plataforma'] as String?) ?? '',
          modelo: (linha['modelo'] as String?) ?? '',
          vistoEm: DateTime.tryParse('${linha['visto_em'] ?? ''}')?.toLocal(),
          revogadoEm: DateTime.tryParse(
            '${linha['revogado_em'] ?? ''}',
          )?.toLocal(),
        ),
    ];
  }

  /// Bloqueia o aparelho em todos os próximos acessos.
  Future<void> revogar(String dispositivoId) async {
    await Supabase.instance.client.rpc(
      'revogar_dispositivo',
      params: {'p_id': dispositivoId},
    );
  }

  /// Desfaz uma revogação feita por engano. A sessão antiga já foi encerrada;
  /// a pessoa precisa entrar de novo na conta.
  Future<void> autorizar(String dispositivoId) async {
    await Supabase.instance.client.rpc(
      'autorizar_dispositivo',
      params: {'p_id': dispositivoId},
    );
  }

  bool _recursoAusente(PostgrestException erro) {
    return erro.code == 'PGRST202' ||
        erro.code == 'PGRST205' ||
        erro.code == '42P01' ||
        erro.code == '42883' ||
        erro.message.toLowerCase().contains('could not find the function') ||
        erro.message.toLowerCase().contains('does not exist');
  }

  /// O servidor recusou porque a sessão pertence a um aparelho revogado.
  bool _aparelhoBloqueado(PostgrestException erro) {
    final texto = erro.message.toLowerCase();
    return erro.code == '28000' &&
        (texto.contains('bloqueado') ||
            texto.contains('revogad') ||
            texto.contains('aparelho'));
  }

  Future<String> _nomeAparelho() async {
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final android = await info.androidInfo;
        return '${android.manufacturer} ${android.model}'.trim();
      }
      if (Platform.isIOS) {
        final ios = await info.iosInfo;
        return ios.name.trim();
      }
      if (Platform.isWindows) {
        final windows = await info.windowsInfo;
        return windows.computerName.trim();
      }
      if (Platform.isMacOS) {
        final mac = await info.macOsInfo;
        return mac.computerName.trim();
      }
      if (Platform.isLinux) {
        final linux = await info.linuxInfo;
        return linux.prettyName.trim();
      }
    } catch (_) {
      // Sem informações do fabricante: cai no nome genérico abaixo.
    }
    return 'Aparelho ${Platform.operatingSystem}';
  }

  Future<String> _modeloAparelho() async {
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) return (await info.androidInfo).model;
      if (Platform.isIOS) return (await info.iosInfo).utsname.machine;
      if (Platform.isWindows) {
        final windows = await info.windowsInfo;
        return 'Windows ${windows.majorVersion}';
      }
      if (Platform.isMacOS) return (await info.macOsInfo).model;
      if (Platform.isLinux) return (await info.linuxInfo).id;
    } catch (_) {
      // Modelo desconhecido não impede o registro.
    }
    return Platform.operatingSystem;
  }
}
