/// Formata bytes em uma unidade legível, no padrão brasileiro.
String formatarBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const unidades = ['B', 'KB', 'MB', 'GB'];
  var valor = bytes.toDouble();
  var unidade = 0;
  while (valor >= 1024 && unidade < unidades.length - 1) {
    valor /= 1024;
    unidade++;
  }
  if (unidade == 0) return '${valor.round()} ${unidades[unidade]}';
  final texto = valor.toStringAsFixed(valor >= 100 ? 0 : 1).replaceAll('.', ',');
  return '$texto ${unidades[unidade]}';
}
