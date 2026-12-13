import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../theme/app_theme.dart';

/// Liste des alertes de l'assuré (expiration du contrat, etc.).
/// Se ferme avec `true` si au moins une alerte a été lue,
/// pour que l'écran appelant rafraîchisse la pastille de la cloche.
class NotificationsScreen extends StatefulWidget {
  final String baseUrl;
  final String token;

  const NotificationsScreen({
    super.key,
    required this.baseUrl,
    required this.token,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _changed = false;
  String? _error;

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (widget.token.trim().isNotEmpty)
          'Authorization': 'Bearer ${widget.token.trim()}',
      };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final res = await http.get(
        Uri.parse('${widget.baseUrl}/api/assistant/notifications/'),
        headers: _headers,
      );
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        setState(() {
          _items = decoded is List
              ? decoded
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : [];
        });
      } else {
        setState(() => _error = 'Erreur du serveur (${res.statusCode}).');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Impossible de joindre le serveur.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markRead(Map<String, dynamic> n) async {
    if (n['read'] == true) return;
    setState(() {
      n['read'] = true;
      _changed = true;
    });
    try {
      await http.post(
        Uri.parse('${widget.baseUrl}/api/assistant/notifications/${n['id']}/read/'),
        headers: _headers,
      );
    } catch (_) {}
  }

  Future<void> _markAllRead() async {
    setState(() {
      for (final n in _items) {
        n['read'] = true;
      }
      _changed = true;
    });
    try {
      await http.post(
        Uri.parse('${widget.baseUrl}/api/assistant/notifications/read-all/'),
        headers: _headers,
      );
    } catch (_) {}
  }

  String _formatDate(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} à ${two(d.hour)}h${two(d.minute)}';
  }

  IconData _icon(String kind) {
    switch (kind) {
      case 'contract_expiry':
        return Icons.event_busy_outlined;
      case 'claim':
        return Icons.assignment_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _items.any((n) => n['read'] != true);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Notifications'),
          actions: [
            if (hasUnread)
              TextButton(
                onPressed: _markAllRead,
                child: const Text('Tout marquer comme lu'),
              ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(14),
                  children: [
                    if (_error != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(_error!),
                      ),
                    if (_items.isEmpty && _error == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 60),
                        child: Column(
                          children: [
                            Icon(Icons.notifications_none,
                                size: 56, color: AppColors.muted),
                            SizedBox(height: 12),
                            Text('Aucune notification pour le moment.',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                            SizedBox(height: 6),
                            Text(
                              'Vous serez prévenu avant l’expiration de votre contrat.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    for (final n in _items)
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        color: n['read'] == true
                            ? Colors.white
                            : const Color(0xFFEFF6FF),
                        child: ListTile(
                          onTap: () => _markRead(n),
                          leading: CircleAvatar(
                            backgroundColor: Colors.orange.shade50,
                            child: Icon(
                              _icon((n['kind'] ?? '').toString()),
                              color: Colors.orange.shade800,
                            ),
                          ),
                          title: Text(
                            (n['title'] ?? '').toString(),
                            style: TextStyle(
                              fontWeight: n['read'] == true
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text((n['message'] ?? '').toString()),
                                const SizedBox(height: 4),
                                Text(
                                  _formatDate((n['created_at'] ?? '').toString()),
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          trailing: n['read'] == true
                              ? null
                              : const Icon(Icons.circle,
                                  size: 10, color: Colors.blue),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}