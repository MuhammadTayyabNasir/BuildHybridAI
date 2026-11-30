import 'package:flutter_test/flutter_test.dart';
import 'package:pma/services/offline_password_hash.dart';

void main() {
  test('stores a salted hash that verifies only the right password', () {
    final stored = OfflinePasswordHash.create('secret-123');
    expect(stored, isNot(contains('secret-123')));
    expect(stored, startsWith('pbkdf2\$${OfflinePasswordHash.iterations}\$'));
    expect(OfflinePasswordHash.verify('secret-123', stored), isTrue);
    expect(OfflinePasswordHash.verify('secret-124', stored), isFalse);
  });

  test('two hashes of the same password differ (random salt)', () {
    expect(
      OfflinePasswordHash.create('a'),
      isNot(OfflinePasswordHash.create('a')),
    );
  });

  test('malformed verifiers are rejected', () {
    expect(OfflinePasswordHash.verify('a', 'plain'), isFalse);
    expect(OfflinePasswordHash.verify('a', r'pbkdf2$x$y$z'), isFalse);
  });
}
