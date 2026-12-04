import 'dart:async';
import 'package:flutter/material.dart';
import 'package:myreklam/services/api_client.dart';

class MentionPickerButton extends StatelessWidget {
  final TextEditingController controller;
  const MentionPickerButton({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Mentionner un membre',
    icon: const Icon(Icons.alternate_email, size: 20),
    onPressed: () async {
      final marker = await showModalBottomSheet<String>(context: context, isScrollControlled: true, builder: (_) => const _MentionSearch());
      if (marker == null) return;
      final selection = controller.selection;
      final start = selection.isValid ? selection.start : controller.text.length;
      final end = selection.isValid ? selection.end : start;
      controller.value = TextEditingValue(text: controller.text.replaceRange(start, end, marker), selection: TextSelection.collapsed(offset: start + marker.length));
    },
  );
}

class _MentionSearch extends StatefulWidget {
  const _MentionSearch();
  @override
  State<_MentionSearch> createState() => _MentionSearchState();
}

class _MentionSearchState extends State<_MentionSearch> {
  Timer? _timer;
  int _revision = 0;
  List<Map<String, dynamic>> _users = [];
  String? _error;
  void _search(String query) {
    _timer?.cancel();
    final revision = ++_revision;
    setState(() { _users = []; _error = null; });
    if (query.trim().length < 2) return;
    _timer = Timer(const Duration(milliseconds: 300), () async {
      try {
        final response = await ApiClient().authenticatedGet('/search?type=users&per_page=8&q=${Uri.encodeQueryComponent(query.trim())}');
        if (!mounted || revision != _revision) return;
        setState(() => _users = List<Map<String, dynamic>>.from(response['data']?['users'] ?? []));
      } catch (_) {
        if (mounted && revision == _revision) setState(() => _error = 'Recherche indisponible. Réessayez.');
      }
    });
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
    child: SizedBox(height: 350, child: Column(children: [
      TextField(autofocus: true, onChanged: _search, decoration: const InputDecoration(labelText: 'Mentionner un membre ou une entreprise', hintText: 'Au moins deux caractères')),
      if (_error != null) Text(_error!),
      Expanded(child: ListView(children: _users.map((user) => ListTile(title: Text(user['name']?.toString() ?? 'Membre'), onTap: () {
        final name = (user['name']?.toString() ?? 'Membre').replaceAll(RegExp(r'[\[\]\r\n]'), ' ');
        Navigator.pop(context, '@[$name](${user['id']}) ');
      })).toList())),
    ])),
  );
}

String readableMentions(String text) => text.replaceAllMapped(RegExp(r'@\[([^\]\r\n]+)\]\((\d+)\)'), (match) => '@${match[1]}');
