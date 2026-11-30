import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'config.dart';
import 'models.dart';
import 'store.dart';

enum SyncState { off, idle, syncing, offline, error, moved }

/// Синхронизация с Firestore через REST: работает одинаково на Android и Windows.
class SyncService extends ChangeNotifier {
  SyncService(this.store, {http.Client? client}) : _http = client ?? http.Client();

  final Store store;
  final http.Client _http;

  SyncState state = SyncState.off;
  String? errorText;
  bool foreground = true;

  Timer? _timer;
  Timer? _pushDebounce;
  bool _busy = false;
  bool _again = false;
  int _tick = 0;

  static String get _base =>
      'https://firestore.googleapis.com/v1/projects/${Config.firebaseProjectId}/databases/(default)/documents';
  static String get _docRoot => 'projects/${Config.firebaseProjectId}/databases/(default)/documents';

  static String vaultOf(String code) => sha256.convert(utf8.encode(code)).toString();

  bool get enabled => Config.syncConfigured && store.code != null;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      _tick++;
      // В фоне (окно в трее) проверяем раз в минуту, на экране — каждые 5 секунд
      if (foreground || _tick % 12 == 0) syncNow();
    });
    syncNow();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Вызывается после правки: отправить через полсекунды.
  void poke() {
    _pushDebounce?.cancel();
    _pushDebounce = Timer(const Duration(milliseconds: 500), syncNow);
  }

  void _set(SyncState s, [String? err]) {
    if (state == s && errorText == err) return;
    state = s;
    errorText = err;
    notifyListeners();
  }

  Future<void> syncNow() async {
    if (!enabled) {
      _set(SyncState.off);
      return;
    }
    if (store.moved) {
      _set(SyncState.moved);
      return;
    }
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    if (state != SyncState.idle) _set(SyncState.syncing);
    try {
      final vault = vaultOf(store.code!);
      await _pull(vault);
      if (!store.moved) await _push(vault);
      _set(store.moved ? SyncState.moved : SyncState.idle);
    } on _HttpError catch (e) {
      _set(SyncState.error, e.message);
    } catch (_) {
      _set(SyncState.offline);
    } finally {
      _busy = false;
      if (_again) {
        _again = false;
        unawaited(syncNow());
      }
    }
  }

  Future<dynamic> _post(String url, Object body) async {
    final r = await _http
        .post(Uri.parse(url), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) return jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode == 403) throw _HttpError('Нет доступа к базе — проверь правила Firestore');
    if (r.statusCode == 404) throw _HttpError('База не найдена — проверь Project ID');
    if (r.statusCode == 429) throw _HttpError('Превышен дневной лимит базы');
    throw _HttpError('Ошибка сервера ${r.statusCode}');
  }

  Future<void> _pull(String vault) async {
    final query = <String, dynamic>{
      'from': [
        {'collectionId': 'items'}
      ],
      'orderBy': [
        {
          'field': {'fieldPath': 's'}
        }
      ],
    };
    final cursor = store.cursor;
    if (cursor != null) {
      query['where'] = {
        'fieldFilter': {
          'field': {'fieldPath': 's'},
          'op': 'GREATER_THAN',
          'value': {'timestampValue': cursor},
        }
      };
    }
    final res = await _post('$_base/merkbik/$vault:runQuery', {'structuredQuery': query}) as List;
    DateTime? maxS;
    var changed = false;
    for (final row in res) {
      final doc = (row as Map)['document'] as Map?;
      if (doc == null) continue;
      final name = doc['name'] as String;
      final fields = (doc['fields'] ?? const {}) as Map;
      final s = DateTime.tryParse(((fields['s'] as Map?)?['timestampValue'] ?? '') as String);
      if (s != null && (maxS == null || s.isAfter(maxS))) maxS = s;
      if (name.endsWith('/_moved')) {
        store.setMoved();
        continue;
      }
      final j = (fields['j'] as Map?)?['stringValue'] as String?;
      if (j == null) continue;
      try {
        if (store.applyRemote(Map<String, dynamic>.from(jsonDecode(j) as Map))) changed = true;
      } catch (_) {}
    }
    if (changed) store.remoteApplied();
    if (maxS != null) {
      // Небольшой запас назад: повторное применение правок безвредно
      store.setCursor(maxS.toUtc().subtract(const Duration(seconds: 10)).toIso8601String());
    }
  }

  Map<String, dynamic> _write(String vault, String id, Map<String, dynamic> fields) => {
        'update': {'name': '$_docRoot/merkbik/$vault/items/$id', 'fields': fields},
        'updateTransforms': [
          {'fieldPath': 's', 'setToServerValue': 'REQUEST_TIME'}
        ],
      };

  Future<void> _push(String vault) async {
    final dirty = store.dirtyItems;
    for (var i = 0; i < dirty.length; i += 200) {
      final batch = dirty.sublist(i, (i + 200).clamp(0, dirty.length));
      final sent = {for (final it in batch) it.id: it.u};
      await _post('$_base:commit', {
        'writes': [
          for (final it in batch)
            _write(vault, it.id, {
              'j': {'stringValue': jsonEncode(it.toJson())},
              'u': {'integerValue': '${it.u}'},
            }),
        ],
      });
      sent.forEach(store.markClean);
    }
  }

  /// Смена кода: данные переезжают в новое хранилище, старое очищается.
  /// Возвращает текст ошибки или null.
  Future<String?> changeCode() async {
    final old = store.code;
    if (old == null) return 'Код ещё не создан';
    final fresh = newSyncCode();
    if (!Config.syncConfigured) {
      store.setCode(fresh);
      return null;
    }
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    _busy = true;
    try {
      final oldVault = vaultOf(old);
      await _pull(oldVault); // забрать последнее с других устройств
      final ids = store.allIds;
      store.setCode(fresh);
      await _push(vaultOf(fresh));
      // Старое хранилище: стереть данные и оставить отметку «код сменён»
      for (var i = 0; i < ids.length; i += 200) {
        await _post('$_base:commit', {
          'writes': [
            for (final id in ids.sublist(i, (i + 200).clamp(0, ids.length)))
              {'delete': '$_docRoot/merkbik/$oldVault/items/$id'},
          ],
        });
      }
      await _post('$_base:commit', {
        'writes': [
          _write(oldVault, '_moved', {
            'moved': {'booleanValue': true}
          }),
        ],
      });
      _set(SyncState.idle);
      return null;
    } catch (e) {
      if (store.code != old && store.dirtyItems.isNotEmpty) {
        // Новый код уже действует, досинхронизируем позже
        return null;
      }
      return e is _HttpError ? e.message : 'Нет интернета — сменить код можно только онлайн';
    } finally {
      _busy = false;
    }
  }

  /// Подключиться к коду с другого устройства.
  void useCode(String code) {
    store.setCode(code);
    syncNow();
  }
}

class _HttpError implements Exception {
  _HttpError(this.message);
  final String message;
}
