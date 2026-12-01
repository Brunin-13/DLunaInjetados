class AppRelease {
  final String version;
  final int buildNumber;
  final Map<String, String> apkPaths;
  final String releaseNotes;

  const AppRelease({
    required this.version,
    required this.buildNumber,
    required this.apkPaths,
    required this.releaseNotes,
  });

  factory AppRelease.fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    final buildNumber = json['build_number'];
    final apkPaths = json['apk_paths'];
    final releaseNotes = json['release_notes'] ?? '';

    if (version is! String || version.trim().isEmpty) {
      throw const FormatException('Versão de atualização inválida.');
    }
    if (buildNumber is! int || buildNumber < 1) {
      throw const FormatException('Número de compilação inválido.');
    }
    if (apkPaths is! Map<String, dynamic> || apkPaths.isEmpty) {
      throw const FormatException('Variantes de APK inválidas.');
    }
    final caminhosValidos = <String, String>{};
    for (final entry in apkPaths.entries) {
      final caminho = entry.value;
      if (entry.key.isEmpty ||
          caminho is! String ||
          !caminho.endsWith('.apk') ||
          caminho.startsWith('/') ||
          caminho.contains('\\') ||
          caminho
              .split('/')
              .any((parte) => parte.isEmpty || parte == '.' || parte == '..')) {
        throw const FormatException('Caminho do APK inválido.');
      }
      caminhosValidos[entry.key] = caminho;
    }
    if (releaseNotes is! String) {
      throw const FormatException('Notas da versão inválidas.');
    }

    return AppRelease(
      version: version.trim(),
      buildNumber: buildNumber,
      apkPaths: Map.unmodifiable(caminhosValidos),
      releaseNotes: releaseNotes.trim(),
    );
  }

  bool isNewerThan(int installedBuildNumber) =>
      buildNumber > installedBuildNumber;

  String apkPathFor(List<String> supportedAbis) {
    for (final abi in supportedAbis) {
      final apkPath = apkPaths[abi];
      if (apkPath != null) return apkPath;
    }
    throw UnsupportedError(
      'Não há um APK compatível com a arquitetura deste aparelho.',
    );
  }
}
