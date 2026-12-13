import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../theme/app_theme.dart';

/// Assistant de l'assuré : procédure de sinistre, état du dossier, prix estimé.
class AssistantScreen extends StatefulWidget {
  final String baseUrl;
  final String token;

  const AssistantScreen({
    super.key,
    required this.baseUrl,
    required this.token,
  });

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _ChatMessage {
  final String text;
  final bool fromUser;
  const _ChatMessage(this.text, {required this.fromUser});
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatMessage> _messages = [
    const _ChatMessage(
      'Bonjour ! Je suis l’assistant de votre assurance. Je peux vous expliquer la '
      'procédure de sinistre, vous donner l’état de votre dossier ou le prix estimé '
      'des réparations.',
      fromUser: false,
    ),
  ];
  List<String> _suggestions = const [
    'Comment déclarer un sinistre ?',
    'Où en est mon dossier ?',
    'Quel est le prix estimé ?',
    'Quand expire mon contrat ?',
  ];
  bool _sending = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _sending) return;

    setState(() {
      _messages.add(_ChatMessage(text, fromUser: true));
      _suggestions = const [];
      _sending = true;
      _input.clear();
    });
    _scrollToEnd();

    String reply;
    var suggestions = <String>[];
    try {
      final res = await http
          .post(
            Uri.parse('${widget.baseUrl}/api/assistant/chat/'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (widget.token.trim().isNotEmpty)
                'Authorization': 'Bearer ${widget.token.trim()}',
            },
            body: jsonEncode({'message': text}),
          )
          .timeout(const Duration(seconds: 20));
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (res.statusCode >= 200 && res.statusCode < 300 && body is Map) {
        reply = (body['reply'] ?? '').toString();
        final s = body['suggestions'];
        if (s is List) suggestions = s.map((e) => e.toString()).toList();
      } else if (res.statusCode == 401) {
        reply = 'Votre session a expiré. Reconnectez-vous puis réessayez.';
      } else {
        reply = (body is Map && body['detail'] != null)
            ? body['detail'].toString()
            : 'Désolé, une erreur est survenue (${res.statusCode}).';
      }
    } catch (_) {
      reply = 'Impossible de joindre le serveur. Vérifiez votre connexion.';
    }

    if (!mounted) return;
    setState(() {
      _messages.add(_ChatMessage(reply, fromUser: false));
      _suggestions = suggestions;
      _sending = false;
    });
    _scrollToEnd();
  }

  Widget _bubble(_ChatMessage m) {
    final user = m.fromUser;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: user ? AppColors.blue : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(user ? 16 : 4),
            bottomRight: Radius.circular(user ? 4 : 16),
          ),
          border: user ? null : Border.all(color: Colors.grey.shade200),
        ),
        child: SelectableText(
          m.text,
          style: TextStyle(
            color: user ? Colors.white : AppColors.text,
            height: 1.4,
            fontSize: 14.5,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Assistant')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                children: [
                  for (final m in _messages) _bubble(m),
                  if (_sending)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_suggestions.isNotEmpty)
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ActionChip(
                    label: Text(_suggestions[i]),
                    onPressed: () => _send(_suggestions[i]),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      enabled: !_sending,
                      maxLength: 500,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(
                        hintText: 'Posez votre question...',
                        counterText: '',
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : () => _send(_input.text),
                    icon: const Icon(Icons.send),
                    tooltip: 'Envoyer',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}