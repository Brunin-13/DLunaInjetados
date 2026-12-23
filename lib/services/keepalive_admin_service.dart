import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Status do keepalive manual registrado pelo admin.
class KeepaliveStatus {
  const KeepaliveStatus({
    required this.agora,
    required this.ultimoPing,
    required this.total,
  });

  final DateTime agora;
  final DateTime? ultimoPing;
  final int total;

  /// O plano Free pausa por inatividade (~7 dias). Usamos 7 dias como janela.
  int get janelaDias => 7;

  int? get diasSemPing {
    final ultimo = ultimoPing;
    if (ultimo == null) return null;
    return agora.difference(ultimo).inDays;
  }

  int? get diasRestantes {
    final dias = diasSemPing;
    if (dias == null) return null;
    final restante = janelaDias - dias;
    return restante < 0 ? 0 : restante;
  }

  String get nivel {
    final restante = diasRestantes;
    if (restante == null) return 'sem_registro';
    if (restante <= 1) return 'critico';
    if (restante <= 3) return 'atencao';
    return 'ok';
  }

  String get rotulo {
    switch (nivel) {
      case 'critico':
        return 'Risco alto de pausa';
      case 'atencao':
        return 'Atenção';
      case 'ok':
        return 'Ativo';
      default:
        return 'Sem registro';
    }
  }

  factory KeepaliveStatus.fromMap(Map<String, dynamic> mapa) {
    DateTime? parseData(Object? valor) {
      final texto = valor?.toString() ?? '';
      if (texto.isEmpty) return null;
      return DateTime.tryParse(texto)?.toLocal();
    }

    return KeepaliveStatus(
      agora: parseData(mapa['agora']) ?? DateTime.now(),
      ultimoPing: parseData(mapa['ultimo_ping']),
      total: (mapa['total'] as num?)?.toInt() ?? 0,
    );
  }
}

class KeepaliveAdminService {
  KeepaliveAdminService._();
  static final KeepaliveAdminService instance = KeepaliveAdminService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<KeepaliveStatus> status() async {
    final resposta = await _client.rpc('status_keepalive_admin');
    final mapa = _comoMapa(resposta);
    return KeepaliveStatus.fromMap(mapa);
  }

  Future<KeepaliveStatus> registrarPing() async {
    final resposta = await _client.rpc(
      'registrar_keepalive_admin',
      params: {
        'p_nota':
            'ping manual admin ${DateFormat('dd/MM HH:mm').format(DateTime.now())}',
      },
    );
    final mapa = _comoMapa(resposta);
    // A RPC já retorna status; se faltar algo, busca status completo.
    if (mapa.containsKey('ultimo_ping') || mapa.containsKey('total')) {
      // normaliza campos
      if (!mapa.containsKey('agora')) {
        mapa['agora'] = DateTime.now().toIso8601String();
      }
      return KeepaliveStatus.fromMap(mapa);
    }
    return status();
  }

  Map<String, dynamic> _comoMapa(Object? resposta) {
    if (resposta is Map<String, dynamic>) return resposta;
    if (resposta is Map) {
      return resposta.map((k, v) => MapEntry('$k', v));
    }
    throw StateError('Resposta inesperada do keepalive: $resposta');
  }

  String formatarData(DateTime? data) {
    if (data == null) return 'Nunca';
    return DateFormat('dd/MM/yyyy HH:mm').format(data);
  }
}
