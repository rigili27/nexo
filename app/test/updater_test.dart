import 'package:flutter_test/flutter_test.dart';
import 'package:nexo/core/updater.dart';

void main() {
  test('compara versiones semánticas', () {
    expect(Updater.compareVersions('v0.2.0', '0.1.9'), greaterThan(0));
    expect(Updater.compareVersions('v1.0.0', '1.0.0'), 0);
    expect(Updater.compareVersions('v1.0.0', '1.0.0+100'), 0);
    expect(Updater.compareVersions('0.10.0', '0.9.0'), greaterThan(0)); // no es orden alfabético
    expect(Updater.compareVersions('v0.1.0', '0.1.1'), lessThan(0));
  });
}
