import 'package:flutter/foundation.dart';

/// Mostra erros no console sem vazar dados pessoais.
///
/// O log do aparelho pode ser lido por ferramentas de suporte ou capturado em
/// um relatório de falha. E-mail, token, senha e conteúdo de registros nunca
/// devem aparecer nele. Use [erro] em vez de `debugPrint` direto em serviços
/// que lidam com a nuvem, login ou banco de dados.
class LogSeguro {
  LogSeguro._();

  static const int _tamanhoMaximo = 400;

  static final RegExp _email = RegExp(
    r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _jwt = RegExp(
    r'eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}',
  );
  static final RegExp _portador = RegExp(
    r'(bearer|authorization|apikey|api_key)\s*[:=]?\s*[A-Za-z0-9._~+/=-]{8,}',
    caseSensitive: false,
  );
  static final RegExp _segredo = RegExp(
    r'(password|senha|service_role|sb_secret_[A-Za-z0-9_-]+)'
    r'\s*[:=]?\s*[^\s,;]+',
    caseSensitive: false,
  );

  /// Devolve uma versão curta e sem dados sensíveis do texto/erro.
  static String limpar(Object? valor) {
    var texto = valor?.toString() ?? '';
    texto = texto
        .replaceAll(_jwt, '[token]')
        .replaceAll(_email, '[email]')
        .replaceAll(_portador, '[credencial]')
        .replaceAll(_segredo, '[segredo]')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (texto.length > _tamanhoMaximo) {
      texto = '${texto.substring(0, _tamanhoMaximo)}...';
    }
    return texto;
  }

  /// Registra um erro com contexto, sem os dados sensíveis.
  static void erro(String contexto, Object erro) {
    debugPrint('$contexto: ${limpar(erro)}');
  }

  /// Registra um aviso sem dados sensíveis.
  static void aviso(String mensagem) {
    debugPrint(limpar(mensagem));
  }
}
