import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/db/database_encryption.dart';
import 'package:offline_first_bi/data/db/database_key_store.dart';
import 'package:offline_first_bi/data/db/sensitive_data_guard.dart';
import 'package:offline_first_bi/data/repositories/auth_repository.dart';
import 'package:offline_first_bi/data/repositories/client_repository.dart';
import 'package:offline_first_bi/data/repositories/material_repository.dart';
import 'package:offline_first_bi/data/repositories/product_repository.dart';
import 'package:offline_first_bi/data/repositories/purchase_repository.dart';
import 'package:offline_first_bi/data/repositories/sale_repository.dart';
import 'package:offline_first_bi/data/repositories/supplier_repository.dart';
import 'helpers/user_management_helpers.dart';

class FakeKeyStore implements DatabaseKeyStore {
  String? value;
  int writes = 0;
  bool keepsWrites;

  FakeKeyStore({this.value, this.keepsWrites = true});

  @override
  Future<String?> readKey() async => value;

  @override
  Future<void> writeKey(String key) async {
    writes++;
    if (keepsWrites) value = key;
  }
}

class XorCipher implements DatabaseCipher {
  final bool available;
  final bool corruptExport;

  const XorCipher({this.available = true, this.corruptExport = false});

  static const _reader = SqlCipherDatabaseCipher();

  static List<int> _xor(List<int> bytes, String key) {
    final keyBytes = [
      for (var i = 0; i < key.length; i += 2)
        int.parse(key.substring(i, i + 2), radix: 16),
    ];
    return [
      for (var i = 0; i < bytes.length; i++)
        bytes[i] ^ keyBytes[i % keyBytes.length],
    ];
  }

  @override
  bool get isAvailable => available;

  @override
  void exportEncrypted(File plain, File target, String key) {
    final bytes = plain.readAsBytesSync();
    target.writeAsBytesSync(
      _xor(corruptExport ? bytes.sublist(0, bytes.length ~/ 2) : bytes, key),
    );
  }

  @override
  String fingerprint(File file, String? key) {
    if (key == null) return _reader.fingerprint(file, null);
    final copy = File('${file.path}.read');
    copy.writeAsBytesSync(_xor(file.readAsBytesSync(), key));
    try {
      return _reader.fingerprint(copy, null);
    } finally {
      copy.deleteSync();
    }
  }
}

bool _contains(List<int> haystack, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

List<int> _keyBytes(String key) => [
  for (var i = 0; i < key.length; i += 2)
    int.parse(key.substring(i, i + 2), radix: 16),
];

void main() {
  group('S2-HU17-01', () {
    late Directory dir;
    late File file;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('hu17_');
      file = File('${dir.path}${Platform.pathSeparator}offline_first_bi.db');
    });

    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    Future<void> writePlainDatabase() async {
      final db = AppDatabase.forTesting(NativeDatabase(file));
      await ClientRepository(
        db,
      ).save(name: 'Megan Foster', contactInfo: 'megan.foster@example.com');
      await SupplierRepository(db).save(name: 'Brookside Supply');
      await db.close();
    }

    group('key', () {
      test('the key is not written into the database file', () async {
        final store = FakeKeyStore();
        final key = await EncryptedDatabaseOpener(
          keyStore: store,
          cipher: const XorCipher(),
        ).prepare(file);
        final db = AppDatabase.forTesting(
          NativeDatabase(file, setup: (raw) => unlockDatabase(raw, key)),
        );
        await ClientRepository(db).save(name: 'Megan Foster');
        await db.close();
        final bytes = file.readAsBytesSync();
        expect(_contains(bytes, utf8.encode('Megan Foster')), isTrue);
        expect(_contains(bytes, utf8.encode(key)), isFalse);
        expect(_contains(bytes, _keyBytes(key)), isFalse);
      });
    });

    group('migration of an existing plain database', () {
      test('existing records end up encrypted and nothing is lost', () async {
        await writePlainDatabase();
        expect(databaseFileState(file), DatabaseFileState.plain);
        final expected = const SqlCipherDatabaseCipher().fingerprint(
          file,
          null,
        );
        final store = FakeKeyStore();
        final key = await EncryptedDatabaseOpener(
          keyStore: store,
          cipher: const XorCipher(),
        ).prepare(file);
        expect(databaseFileState(file), DatabaseFileState.encrypted);
        final bytes = file.readAsBytesSync();
        expect(_contains(bytes, utf8.encode('Megan Foster')), isFalse);
        expect(_contains(bytes, utf8.encode('Brookside Supply')), isFalse);
        expect(const XorCipher().fingerprint(file, key), expected);
        expect(EncryptedDatabaseOpener.backupFile(file).existsSync(), isFalse);
        expect(
          EncryptedDatabaseOpener.temporaryFile(file).existsSync(),
          isFalse,
        );
        expect(store.writes, 1);
      });

      test('a wrong key cannot read the migrated file', () async {
        await writePlainDatabase();
        await EncryptedDatabaseOpener(
          keyStore: FakeKeyStore(),
          cipher: const XorCipher(),
        ).prepare(file);
        expect(
          () => const XorCipher().fingerprint(file, generateDatabaseKey()),
          throwsA(anything),
        );
      });
    });
  });

  group('S2-HU17-02', () {
    late Directory dir;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('hu17_');
    });

    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    group('sensitive data needs a signed-in user', () {
      late AppDatabase db;
      late AuthRepository auth;

      setUp(() async {
        db = AppDatabase.guarded(NativeDatabase.memory());
        await addStandardUsers(db);
        auth = AuthRepository(db);
        await db.sensitiveData.runAsSystem(() async {
          await ClientRepository(db).save(name: 'Megan Foster');
          await SupplierRepository(db).save(name: 'Brookside Supply');
        });
      });

      tearDown(() => db.close());

      Map<String, Future<Object?> Function()> sensitiveReads() => {
        'clients': () => ClientRepository(db).getAllIncludingInactive(),
        'suppliers': () => SupplierRepository(db).getAllIncludingInactive(),
        'sales': () => SaleRepository(db).getAll(),
        'purchases': () => PurchaseRepository(db).getAll(),
        'products': () => ProductRepository(db).getAllIncludingInactive(),
        'materials': () => MaterialRepository(db).getAllIncludingInactive(),
        'raw sales query': () =>
            db.customSelect('SELECT sum(final_amount) FROM sales').get(),
      };

      test('no repository returns sensitive data without a session', () async {
        for (final entry in sensitiveReads().entries) {
          await expectLater(
            entry.value(),
            throwsA(isA<SensitiveDataLockedException>()),
            reason: entry.key,
          );
        }
      });

      test(
        'logging in opens the data and logging out closes it again',
        () async {
          await auth.login(adminName, adminPassword);
          final clients = await ClientRepository(db).getAllIncludingInactive();
          expect(clients.map((c) => c.name), contains('Megan Foster'));
          for (final read in sensitiveReads().values) {
            await read();
          }
          await auth.logout();
          await expectLater(
            ClientRepository(db).getAllIncludingInactive(),
            throwsA(isA<SensitiveDataLockedException>()),
          );
        },
      );
    });
  });
}
