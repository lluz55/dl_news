import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:sqlite_crdt/sqlite_crdt.dart';

import 'nostr/kinds.dart';
import 'proto/changeset.pb.dart' as proto;

/// Colunas de metadado que o CRDT (`sql_crdt`) injeta em toda tabela de
/// domínio (SPEC §6) — nunca são campos de domínio, então nunca viram um
/// [proto.FieldChange] próprio; entram no envelope (hlc/tombstone) de cada
/// FieldChange em vez disso. `node_id`/`modified` também são injetadas
/// (além de `hlc`/`is_deleted`) mas nunca precisam ser transmitidas: `merge`
/// (`sql_crdt`) as deriva de novo a partir do `hlc` no lado de quem recebe,
/// então mandá-las seria só ruído no payload.
const _crdtMetadataColumns = {'id', 'hlc', 'is_deleted', 'node_id', 'modified'};

/// Converte um [CrdtChangeset] (formato do `sql_crdt`: um registro por LINHA
/// completa) para o [proto.Changeset] do protocolo compartilhado (SPEC
/// §7.2, `shared/PROTOCOL.md`), que modela deltas por CAMPO.
///
/// `sql_crdt` não rastreia HLC por campo — todas as colunas de uma linha
/// mudam sob o mesmo HLC de linha (knowledge/concepts/sync.md). Por isso
/// cada linha não apagada vira uma [proto.FieldChange] por coluna de
/// domínio, todas compartilhando table/row_id/hlc; uma linha apagada vira
/// uma única FieldChange com `tombstone = true` e `fieldName`/`valueJson`
/// vazios, exatamente como o comentário do `.proto` já previa.
///
/// Assume chave primária de coluna única chamada `id` — verdade para todas
/// as tabelas de domínio hoje (SPEC §6). Tabelas com chave composta não são
/// suportadas por este formato de fio.
proto.Changeset changesetToProto(
  CrdtChangeset changeset, {
  required String deviceId,
  int schemaVersion = currentSchemaVersion,
}) {
  final fieldChanges = <proto.FieldChange>[];

  for (final tableEntry in changeset.entries) {
    final table = tableEntry.key;
    for (final row in tableEntry.value) {
      final rowId = row['id'] as String;
      // `sql_crdt` guarda/devolve `hlc` como o `TEXT` da coluna SQL (o
      // `Hlc.toString()` usado ao escrever, ver `crdt_executor.dart`), não
      // como uma instância viva de `Hlc` — precisa reconstruir via `parse`.
      final hlc = _hlcToProto(Hlc.parse(row['hlc'] as String));
      final isDeleted = row['is_deleted'] == 1 || row['is_deleted'] == true;

      if (isDeleted) {
        fieldChanges.add(
          proto.FieldChange(
            table: table,
            rowId: rowId,
            hlc: hlc,
            tombstone: true,
          ),
        );
        continue;
      }

      for (final column in row.keys) {
        if (_crdtMetadataColumns.contains(column)) continue;
        fieldChanges.add(
          proto.FieldChange(
            table: table,
            rowId: rowId,
            fieldName: column,
            valueJson: jsonEncode(row[column]),
            hlc: hlc,
            tombstone: false,
          ),
        );
      }
    }
  }

  return proto.Changeset(
    schemaVersion: schemaVersion,
    deviceId: deviceId,
    changes: fieldChanges,
    createdAt: Int64(DateTime.now().millisecondsSinceEpoch ~/ 1000),
  );
}

/// Direção inversa de [changesetToProto]: reagrupa [proto.FieldChange] por
/// `(table, row_id)` para reconstruir as linhas completas que
/// `AppDatabase.merge` espera.
CrdtChangeset changesetFromProto(proto.Changeset changeset) {
  final byTableAndRow = <String, Map<String, Map<String, Object?>>>{};

  for (final change in changeset.changes) {
    final rows = byTableAndRow.putIfAbsent(change.table, () => {});
    final row = rows.putIfAbsent(
      change.rowId,
      () => <String, Object?>{
        'id': change.rowId,
        'hlc': _hlcFromProto(change.hlc),
        'is_deleted': 0,
      },
    );

    if (change.tombstone) {
      row['is_deleted'] = 1;
    } else if (change.fieldName.isNotEmpty) {
      row[change.fieldName] = _decodeValue(change.valueJson);
    }
  }

  return byTableAndRow.map(
    (table, rows) => MapEntry(table, rows.values.toList()),
  );
}

/// Consome um [proto.Snapshot] (estado completo compactado, SPEC §7.2) como
/// um [CrdtChangeset] — `AppDatabase.merge` trata os dois formatos da mesma
/// forma (merge idempotente por linha via LWW), então um snapshot é só um
/// changeset "de uma vez só" do ponto de vista do merge.
CrdtChangeset snapshotToChangeset(proto.Snapshot snapshot) {
  final byTable = <String, List<Map<String, Object?>>>{};

  for (final row in snapshot.rows) {
    final fields = <String, Object?>{
      'id': row.rowId,
      'hlc': _hlcFromProto(row.updatedAt),
      'is_deleted': row.tombstone ? 1 : 0,
    };
    if (!row.tombstone) {
      for (final entry in row.fieldsJson.entries) {
        fields[entry.key] = _decodeValue(entry.value);
      }
    }
    byTable.putIfAbsent(row.table, () => []).add(fields);
  }

  return byTable;
}

proto.HybridLogicalClock _hlcToProto(Hlc hlc) => proto.HybridLogicalClock(
      physicalMs: Int64(hlc.dateTime.millisecondsSinceEpoch),
      logical: hlc.counter,
      nodeId: hlc.nodeId,
    );

/// Decodifica JSON garantindo tipos compatíveis com `sqflite_ffi`.
/// `jsonDecode` retorna `bool` para `true`/`false` JSON, mas `sqflite_ffi`
/// só aceita `null`, `num`, `String`, `Uint8List` e `BigInt`.
Object? _decodeValue(String json) {
  final v = jsonDecode(json);
  if (v is bool) return v ? 1 : 0;
  return v;
}

Hlc _hlcFromProto(proto.HybridLogicalClock hlc) => Hlc(
      DateTime.fromMillisecondsSinceEpoch(hlc.physicalMs.toInt(), isUtc: true),
      hlc.logical,
      hlc.nodeId,
    );
