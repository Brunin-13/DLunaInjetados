import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/app_release.dart';

void main() {
  final sha = 'a' * 64;

  test('reads a release manifest and compares build numbers', () {
    final release = AppRelease.fromJson({
      'version': '1.2.9',
      'build_number': 13,
      'sha256': sha,
      'apk_paths': {'arm64-v8a': 'app-arm64-v8a-release.apk'},
      'release_notes': 'Melhorias e correções.',
    });

    expect(release.version, '1.2.9');
    expect(release.sha256, sha);
    expect(release.isNewerThan(12), isTrue);
    expect(release.isNewerThan(13), isFalse);
    expect(
      release.apkPathFor(['arm64-v8a', 'armeabi-v7a']),
      'app-arm64-v8a-release.apk',
    );
    expect(() => release.apkPathFor(['x86']), throwsUnsupportedError);
  });

  test('aceita versão de quatro partes e compara pelo build', () {
    final release = AppRelease.fromJson({
      'version': '1.9.2.1',
      'build_number': 28,
      'sha256': sha,
      'apk_paths': {'arm64-v8a': 'DLunaInjetados-arm64-v8a.apk'},
      'release_notes': 'Ajustes.',
    });

    expect(release.version, '1.9.2.1');
    expect(release.isNewerThan(27), isTrue);
    expect(release.isNewerThan(28), isFalse);
  });

  test('rejects manifest paths that can escape the update bucket', () {
    expect(
      () => AppRelease.fromJson({
        'version': '1.2.9',
        'build_number': 13,
        'sha256': sha,
        'apk_paths': {'arm64-v8a': '../app-release.apk'},
      }),
      throwsFormatException,
    );
  });

  test('exige o SHA-256 do APK publicado', () {
    expect(
      () => AppRelease.fromJson({
        'version': '1.2.9',
        'build_number': 13,
        'apk_paths': {'arm64-v8a': 'app-arm64-v8a-release.apk'},
        'release_notes': 'Notas.',
      }),
      throwsFormatException,
    );
  });

  test('rejeita SHA-256 que não tem 64 caracteres hexadecimais', () {
    for (final invalido in ['', 'abc', 'z' * 64, 'a' * 63, 'a' * 65]) {
      expect(
        () => AppRelease.fromJson({
          'version': '1.2.9',
          'build_number': 13,
          'sha256': invalido,
          'apk_paths': {'arm64-v8a': 'app-arm64-v8a-release.apk'},
        }),
        throwsFormatException,
        reason: 'aceitou "$invalido"',
      );
    }
  });

  test('normaliza o SHA-256 para minúsculas e confere o arquivo', () {
    final release = AppRelease.fromJson({
      'version': '1.2.9',
      'build_number': 13,
      'sha256': 'ABCDEF' * 10 + 'ABCD',
      'apk_paths': {'arm64-v8a': 'app-arm64-v8a-release.apk'},
    });

    expect(release.sha256, 'abcdef' * 10 + 'abcd');
    expect(release.confereSha256('ABCDEF' * 10 + 'ABCD'), isTrue);
    expect(release.confereSha256('0' * 64), isFalse);
  });
}
