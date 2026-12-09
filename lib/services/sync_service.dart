import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

enum SyncStatus { desconectado, ocioso, sincronizando, erro }

class SyncEstado {
  final SyncStatus status;
  final String? mensagem;
  final DateTime? ultimaSync;
  const SyncEstado(this.status, {this.mensagem, this.ultimaSync});
}

/// Sincronização por chave do SharedPreferences com o Supabase.
///
/// Regras por chave (comparando com o estado da última sincronização):
///  - só mudou aqui  -> envia
///  - só mudou na nuvem -> aplica localmente
///  - mudou nos dois -> se for lista de itens com "id", une as duas listas;
///    senão vence a alteração mais recente.
class SyncService {
  static const _kBase = '_sync_base';
  static const _kTs = '_sync_ts';
  static const _kLast = '_sync_last';
  static const _tabela = 'dados';

  static bool _inicializado = false;
  static bool _rodando = false;
  static Timer? _timer;

  static final ValueNotifier<SyncEstado> estado =
      ValueNotifier(const SyncEstado(SyncStatus.desconectado));

  /// Incrementa sempre que dados vindos da nuvem foram gravados localmente.
  static final ValueNotifier<int> versaoDados = ValueNotifier(0);

  static bool get disponivel => SupabaseConfig.configurado && _inicializado;
  static SupabaseClient? get _client =>
      disponivel ? Supabase.instance.client : null;
  static bool get logado => _client?.auth.currentSession != null;
  static String? get email => _client?.auth.currentUser?.email;

  static Future<void> iniciar() async {
    if (!SupabaseConfig.configurado) return;
    try {
      await Supabase.initialize(
          url: SupabaseConfig.url, anonKey: SupabaseConfig.anonKey);
      _inicializado = true;
      Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (data.session != null) {
          sincronizar();
        } else {
          estado.value = const SyncEstado(SyncStatus.desconectado);
        }
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 45), (_) => sincronizar());
      if (logado) sincronizar();
    } catch (e) {
      debugPrint('SyncService iniciar erro: $e');
      estado.value = SyncEstado(SyncStatus.erro, mensagem: e.toString());
    }
  }

  static Future<void> entrarComGoogle() async {
    final c = _client;
    if (c == null) return;
    await c.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? null : SupabaseConfig.redirectMobile,
    );
  }

  static Future<void> sair() async {
    await _client?.auth.signOut();
    final p = await SharedPreferences.getInstance();
    await p.remove(_kBase);
    await p.remove(_kTs);
    await p.remove(_kLast);
    estado.value = const SyncEstado(SyncStatus.desconectado);
  }

  // ─── utilidades ───────────────────────────────────────────────────────────

  static bool _ignorar(String k) =>
      k.startsWith('_sync_') || k == 'backup_last_sync';

  static String _hash(String s) {
    var h1 = 0x811c9dc5, h2 = 0x01000193;
    for (final u in s.codeUnits) {
      h1 = ((h1 ^ u) * 16777619) & 0xFFFFFFFF;
      h2 = ((h2 + u) * 31 + (h2 >> 7)) & 0xFFFFFFFF;
    }
    return '${h1.toRadixString(16)}-${h2.toRadixString(16)}-${s.length}';
  }

  /// (tipo, valor) de uma chave local, ou null se não existir.
  static (String, String)? _lerLocal(SharedPreferences p, String k) {
    final v = p.get(k);
    if (v == null) return null;
    if (v is String) return ('s', v);
    if (v is int) return ('i', v.toString());
    if (v is double) return ('d', v.toString());
    if (v is bool) return ('b', v.toString());
    if (v is List) return ('l', jsonEncode(v.map((e) => e.toString()).toList()));
    return null;
  }

  static Future<void> _gravarLocal(
      SharedPreferences p, String k, String tipo, String? valor) async {
    if (tipo == 'x' || valor == null) {
      await p.remove(k);
      return;
    }
    switch (tipo) {
      case 's':
        await p.setString(k, valor);
      case 'i':
        await p.setInt(k, int.parse(valor));
      case 'd':
        await p.setDouble(k, double.parse(valor));
      case 'b':
        await p.setBool(k, valor == 'true');
      case 'l':
        await p.setStringList(
            k, (jsonDecode(valor) as List).map((e) => e.toString()).toList());
    }
  }

  static String _h(String tipo, String? valor) =>
      (tipo == 'x' || valor == null) ? '' : _hash('$tipo|$valor');

  /// Une duas listas JSON de objetos com "id". Retorna null se não for possível.
  static String? _mesclarListas(String a, String b) {
    try {
      final la = jsonDecode(a), lb = jsonDecode(b);
      if (la is! List || lb is! List) return null;
      final mapa = <String, dynamic>{};
      for (final e in [...lb, ...la]) {
        if (e is! Map || e['id'] == null) return null;
        mapa[e['id'].toString()] = e; // local (la) sobrescreve a nuvem
      }
      return jsonEncode(mapa.values.toList());
    } catch (_) {
      return null;
    }
  }

  // ─── sincronização ───────────────────────────────────────────────────────

  static Future<void> sincronizar() async {
    final c = _client;
    if (c == null || !logado || _rodando) return;
    _rodando = true;
    estado.value = SyncEstado(SyncStatus.sincronizando,
        ultimaSync: estado.value.ultimaSync);
    try {
      final uid = c.auth.currentUser!.id;
      final p = await SharedPreferences.getInstance();
      final base = Map<String, String>.from(
          jsonDecode(p.getString(_kBase) ?? '{}') as Map);
      final ts = Map<String, String>.from(
          jsonDecode(p.getString(_kTs) ?? '{}') as Map);

      final linhas = await c.from(_tabela).select();
      final remoto = <String, Map<String, dynamic>>{
        for (final r in linhas) r['chave'] as String: Map<String, dynamic>.from(r)
      };

      final chaves = <String>{
        ...p.getKeys().where((k) => !_ignorar(k)),
        ...remoto.keys,
        ...base.keys,
      };

      final agora = DateTime.now().toUtc();
      final enviar = <Map<String, dynamic>>[];
      var aplicouRemoto = false;

      for (final k in chaves) {
        final loc = _lerLocal(p, k);
        final lTipo = loc?.$1 ?? 'x';
        final lValor = loc?.$2;
        final lHash = _h(lTipo, lValor);

        final r = remoto[k];
        final rTipo = (r?['tipo'] as String?) ?? 'x';
        final rValor = r?['valor'] as String?;
        final rHash = _h(rTipo, rValor);

        final bHash = base[k] ?? '';
        final lMudou = lHash != bHash;
        final rMudou = rHash != bHash;

        if (lHash == rHash) {
          base[k] = lHash;
          ts.remove(k);
          continue;
        }
        if (lMudou) ts.putIfAbsent(k, () => agora.toIso8601String());

        Future<void> aplicarRemoto() async {
          await _gravarLocal(p, k, rTipo, rValor);
          base[k] = rHash;
          ts.remove(k);
          aplicouRemoto = true;
        }

        void marcarEnvio(String tipo, String? valor) {
          enviar.add({
            'user_id': uid,
            'chave': k,
            'tipo': tipo,
            'valor': valor,
            'atualizado_em': agora.toIso8601String(),
          });
          base[k] = _h(tipo, valor);
          ts.remove(k);
        }

        if (lMudou && !rMudou) {
          marcarEnvio(lTipo, lValor);
        } else if (!lMudou && rMudou) {
          await aplicarRemoto();
        } else {
          // mudou nos dois lados
          if (lTipo == 's' && rTipo == 's' && lValor != null && rValor != null) {
            final mesclado = _mesclarListas(lValor, rValor);
            if (mesclado != null) {
              await _gravarLocal(p, k, 's', mesclado);
              marcarEnvio('s', mesclado);
              aplicouRemoto = true;
              continue;
            }
          }
          final tLocal = DateTime.tryParse(ts[k] ?? '') ?? agora;
          final tRemoto = DateTime.tryParse('${r?['atualizado_em']}') ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
          if (tRemoto.isAfter(tLocal)) {
            await aplicarRemoto();
          } else {
            marcarEnvio(lTipo, lValor);
          }
        }
      }

      if (enviar.isNotEmpty) {
        await c.from(_tabela).upsert(enviar, onConflict: 'user_id,chave');
      }

      await p.setString(_kBase, jsonEncode(base));
      await p.setString(_kTs, jsonEncode(ts));
      await p.setString(_kLast, agora.toIso8601String());
      if (aplicouRemoto) versaoDados.value++;
      estado.value =
          SyncEstado(SyncStatus.ocioso, ultimaSync: DateTime.now());
    } catch (e) {
      debugPrint('SyncService sincronizar erro: $e');
      estado.value = SyncEstado(SyncStatus.erro,
          mensagem: e.toString(), ultimaSync: estado.value.ultimaSync);
    } finally {
      _rodando = false;
    }
  }
}
