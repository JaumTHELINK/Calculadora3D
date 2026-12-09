import 'package:flutter/material.dart';
import '../config/supabase_config.dart';
import '../services/sync_service.dart';

class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  String _quando(DateTime? d) {
    if (d == null) return 'ainda não sincronizado';
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(d.day)}/${dois(d.month)} ${dois(d.hour)}:${dois(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sincronização na nuvem',
            style: TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: const Color(0xFF6C3CE1),
        foregroundColor: Colors.white,
      ),
      body: ValueListenableBuilder<SyncEstado>(
        valueListenable: SyncService.estado,
        builder: (context, e, _) {
          final logado = SyncService.logado;
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (!SupabaseConfig.configurado)
              const Card(
                  child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                          'Supabase ainda não configurado. Preencha a URL e a anon key em lib/config/supabase_config.dart e recompile.')))
            else ...[
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                logado
                                    ? 'Conectado: ${SyncService.email ?? ''}'
                                    : 'Não conectado',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15)),
                            const SizedBox(height: 6),
                            Text('Última sincronização: ${_quando(e.ultimaSync)}',
                                style: const TextStyle(color: Colors.grey)),
                            if (e.status == SyncStatus.erro)
                              Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text('Erro: ${e.mensagem}',
                                      style: const TextStyle(
                                          color: Colors.red, fontSize: 12))),
                          ]))),
              const SizedBox(height: 12),
              if (!logado)
                FilledButton.icon(
                    onPressed: SyncService.entrarComGoogle,
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Entrar com Google'))
              else ...[
                FilledButton.icon(
                    onPressed: e.status == SyncStatus.sincronizando
                        ? null
                        : SyncService.sincronizar,
                    icon: e.status == SyncStatus.sincronizando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync_rounded),
                    label: const Text('Sincronizar agora')),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                    onPressed: SyncService.sair,
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Sair (os dados locais ficam)')),
              ],
              const SizedBox(height: 16),
              const Text(
                  'Use a mesma conta Google no celular e no navegador. A sincronização roda ao abrir o app, ao sair dele e a cada ~45 segundos. Se o mesmo item for alterado nos dois lugares, vale a alteração mais recente; listas (histórico, pedidos, financeiro) são unidas.',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ]);
        },
      ),
    );
  }
}
