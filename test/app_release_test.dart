import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/app_release.dart';

void main() {
  test('reads a release manifest and compares build numbers', () {
    final release = AppRelease.fromJson({
      'version': '1.2.9',
      'build_number': 13,
      'apk_paths': {'arm64-v8a': 'app-arm64-v8a-release.apk'},
      'release_notes': 'Melhorias e correções.',
    });

    expect(release.version, '1.2.9');
    expect(release.isNewerThan(12), isTrue);
    expect(release.isNewerThan(13), isFalse);
    expect(
      release.apkPathFor(['arm64-v8a', 'armeabi-v7a']),
      'app-arm64-v8a-release.apk',
    );
    expect(() => release.apkPathFor(['x86']), throwsUnsupportedError);
  });

  test('rejects manifest paths that can escape the update bucket', () {
    expect(
      () => AppRelease.fromJson({
        'version': '1.2.9',
        'build_number': 13,
        'apk_paths': {'arm64-v8a': '../app-release.apk'},
      }),
      throwsFormatException,
    );
  });
}
