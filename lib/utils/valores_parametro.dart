import '../config/unidades.dart';
import '../models/parametro.dart';

/// Valor de um campo do parâmetro, tratando zero e negativo como "vazio".
double? valorDoParametro(Parametro? parametro, String campo) {
  if (parametro == null) return null;
  final valor = switch (campo) {
    'dosagem' => parametro.dosagemGramas,
    'fluxo' => parametro.fluxo,
    'pressao' => parametro.pressao,
    'tempo' => parametro.tempoCicloSegundos?.toDouble(),
    _ => null,
  };
  if (valor == null || !valor.isFinite || valor <= 0) return null;
  return valor;
}

bool parametroTemValor(Parametro? parametro, Set<String> campos) =>
    campos.any((campo) => valorDoParametro(parametro, campo) != null);

/// Número curto no padrão do app: inteiro sem casas, senão duas com vírgula.
String formatarNumeroParametro(double? valor) {
  if (valor == null || valor <= 0) return '—';
  return valor == valor.roundToDouble()
      ? valor.toStringAsFixed(0)
      : valor.toStringAsFixed(2).replaceAll('.', ',');
}

/// Resumo curto para listas: "61,50 g · 45 L/min · 80 bar · 30 s".
///
/// Com `campos`, só entram os valores escolhidos; sem ele, mostra tudo o que
/// estiver preenchido.
String resumoDoParametro(Parametro? parametro, {Set<String>? campos}) {
  if (parametro == null) return 'Sem valores';

  bool incluir(String campo) => campos == null || campos.contains(campo);

  final partes = <String>[
    if (incluir('dosagem') && valorDoParametro(parametro, 'dosagem') != null)
      '${formatarNumeroParametro(parametro.dosagemGramas)} ${Unidades.dosagem}',
    if (incluir('fluxo') && valorDoParametro(parametro, 'fluxo') != null)
      '${formatarNumeroParametro(parametro.fluxo)} ${Unidades.fluxo}',
    if (incluir('pressao') && valorDoParametro(parametro, 'pressao') != null)
      '${formatarNumeroParametro(parametro.pressao)} ${Unidades.pressao}',
    if (incluir('tempo') && valorDoParametro(parametro, 'tempo') != null)
      '${parametro.tempoCicloSegundos} s',
  ];
  return partes.isEmpty ? 'Sem valores' : partes.join(' · ');
}
