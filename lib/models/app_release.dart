class AppRelease {
  static final RegExp _sha256Valido = RegExp(r'^[a-fA-F0-9]{64}$');

  final String version;
  final int buildNumber;
  final Map<String, String> apkPaths;
  final String releaseNotes;

  /// SHA-256 do APK publicado, sempre em minúsculas.
  ///
  /// É obrigatório: sem a impressão digital, o app não tem como provar que o
  /// arquivo baixado é o que o administrador publicou, e a atualização é
  /// recusada em vez de instalada às cegas.
  final String sha256;

  const AppRelease({
    required this.version,
    required this.buildNumber,
    required this.apkPaths,
    required this.releaseNotes,
    required this.sha256,
  });

  factory AppRelease.fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    final buildNumber = json['build_number'];
    final apkPaths = json['apk_paths'];
    final releaseNotes = json['release_notes'] ?? '';
    final sha256 = json['sha256'];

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
    if (sha256 is! String || !_sha256Valido.hasMatch(sha256.trim())) {
      throw const FormatException('SHA-256 do APK ausente ou inválido.');
    }

    return AppRelease(
      version: version.trim(),
      buildNumber: buildNumber,
      apkPaths: Map.unmodifiable(caminhosValidos),
      releaseNotes: releaseNotes.trim(),
      sha256: sha256.trim().toLowerCase(),
    );
  }

  /// Confere a impressão digital do arquivo baixado.
  bool confereSha256(String calculado) =>
      sha256 == calculado.trim().toLowerCase();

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
