import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite_crdt/sqlite_crdt.dart';
import 'package:dl_news/sync/changeset_codec.dart';
import 'package:dl_news/sync/proto/changeset.pb.dart' as proto;

void main() {
  final hlc = Hlc(DateTime.utc(2026, 1, 1), 3, 'device-a');

  group('changesetToProto / changesetFromProto', () {
    test('linha não apagada vira uma FieldChange por coluna de domínio', () {
      final changeset = {
        'items': [
          {
            'id': 'item-1',
            'title': 'Ler SPEC',
            'done': 0,
            'hlc': hlc.toString(),
            'is_deleted': 0,
          },
        ],
      };

      final proto_ = changesetToProto(changeset, deviceId: 'device-a');

      expect(proto_.deviceId, 'device-a');
      expect(proto_.changes, hasLength(2)); // title + done, sem metadados
      expect(proto_.changes.every((c) => c.table == 'items'), isTrue);
      expect(proto_.changes.every((c) => c.rowId == 'item-1'), isTrue);
      expect(proto_.changes.every((c) => !c.tombstone), isTrue);

      final byField = {
        for (final c in proto_.changes) c.fieldName: c.valueJson,
      };
      expect(byField['title'], '"Ler SPEC"');
      expect(byField['done'], '0');
    });

    test(
      'node_id e modified (injetadas pelo sql_crdt) nunca viram FieldChange',
      () {
        // Formato real de uma linha vinda de `AppDatabase.changeset()` — não
        // só `id`/`title`/`done`/`hlc`/`is_deleted` como nos outros testes
        // deste arquivo (que usam um shape simplificado à mão).
        final changeset = {
          'items': [
            {
              'id': 'item-1',
              'title': 'Ler SPEC',
              'done': 0,
              'hlc': hlc.toString(),
              'is_deleted': 0,
              'node_id': hlc.nodeId,
              'modified': hlc.toString(),
            },
          ],
        };

        final proto_ = changesetToProto(changeset, deviceId: 'device-a');

        final fieldNames = proto_.changes.map((c) => c.fieldName).toSet();
        expect(fieldNames, {'title', 'done'});
      },
    );

    test('linha apagada vira uma única FieldChange com tombstone=true', () {
      final changeset = {
        'items': [
          {'id': 'item-2', 'hlc': hlc.toString(), 'is_deleted': true},
        ],
      };

      final proto_ = changesetToProto(changeset, deviceId: 'device-a');

      expect(proto_.changes, hasLength(1));
      expect(proto_.changes.single.tombstone, isTrue);
      expect(proto_.changes.single.fieldName, isEmpty);
    });

    test('round-trip preserva linhas não apagadas', () {
      final original = {
        'items': [
          {
            'id': 'item-1',
            'title': 'Ler SPEC',
            'done': 1,
            'hlc': hlc.toString(),
            'is_deleted': false,
          },
        ],
      };

      final roundTripped = changesetFromProto(
        changesetToProto(original, deviceId: 'device-a'),
      );

      expect(roundTripped['items'], hasLength(1));
      final row = roundTripped['items']!.single;
      expect(row['id'], 'item-1');
      expect(row['title'], 'Ler SPEC');
      expect(row['done'], 1);
      expect(row['is_deleted'], 0);
      expect(row['hlc'], hlc);
    });

    test('round-trip preserva tombstone', () {
      final original = {
        'items': [
          {'id': 'item-2', 'hlc': hlc.toString(), 'is_deleted': true},
        ],
      };

      final roundTripped = changesetFromProto(
        changesetToProto(original, deviceId: 'device-a'),
      );

      final row = roundTripped['items']!.single;
      expect(row['id'], 'item-2');
      expect(row['is_deleted'], 1);
    });
  });

  group('snapshotToChangeset', () {
    test('linha completa (não tombstone) decodifica fields_json', () {
      final snapshot = proto.Snapshot(
        rows: [
          proto.SnapshotRow(
            table: 'items',
            rowId: 'item-1',
            fieldsJson: {'title': '"Ler SPEC"', 'done': '1'}.entries,
            updatedAt: proto.HybridLogicalClock(
              physicalMs: Int64(hlc.dateTime.millisecondsSinceEpoch),
              logical: hlc.counter,
              nodeId: hlc.nodeId,
            ),
            tombstone: false,
          ),
        ],
      );

      final changeset = snapshotToChangeset(snapshot);

      final row = changeset['items']!.single;
      expect(row['id'], 'item-1');
      expect(row['title'], 'Ler SPEC');
      expect(row['done'], 1);
      expect(row['is_deleted'], 0);
    });
  });
}
