import 'dart:async';

import 'package:flutter/material.dart';
import 'package:myreklam/services/api_client.dart';

final _mentionAtCursor = RegExp(
  r'(?:^|[^\p{L}\p{N}_@])(@[\p{L}\p{N}_-]*)$',
  unicode: true,
);

class MentionPickerButton extends StatefulWidget {
  final TextEditingController controller;
  const MentionPickerButton({super.key, required this.controller});

  @override
  State<MentionPickerButton> createState() => _MentionPickerButtonState();
}

class _MentionPickerButtonState extends State<MentionPickerButton> {
  final MenuController _menu = MenuController();
  Timer? _timer;
  String? _query;
  String? _message;
  List<Map<String, dynamic>> _results = const [];
  int _revision = 0;

  TextRange? _currentMention() {
    final value = widget.controller.value;
    if (!value.selection.isValid || !value.selection.isCollapsed) return null;
    final end = value.selection.end;
    final match = _mentionAtCursor.firstMatch(value.text.substring(0, end));
    return match == null
        ? null
        : TextRange(start: end - match[1]!.length, end: end);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_updateSuggestions);
  }

  @override
  void didUpdateWidget(covariant MentionPickerButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_updateSuggestions);
    widget.controller.addListener(_updateSuggestions);
    _timer?.cancel();
    _revision++;
    _query = null;
    _results = const [];
  }

  @override
  void dispose() {
    widget.controller.removeListener(_updateSuggestions);
    _timer?.cancel();
    super.dispose();
  }

  void _updateSuggestions() {
    final range = _currentMention();
    final query = range?.textInside(widget.controller.text).substring(1);
    if (query == _query) return;
    final revision = ++_revision;
    _timer?.cancel();
    setState(() {
      _query = query;
      _results = const [];
      _message = query == null
          ? null
          : query.length < 2
          ? 'Saisissez au moins deux caractères'
          : 'Recherche en cours…';
    });
    if (query == null) {
      if (_menu.isOpen) _menu.close();
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && revision == _revision && !_menu.isOpen) _menu.open();
    });
    if (query.length < 2) return;
    _timer = Timer(
      const Duration(milliseconds: 300),
      () => _search(query, revision),
    );
  }

  Future<void> _search(String query, int revision) async {
    try {
      final encoded = Uri.encodeQueryComponent(query);
      final response = await ApiClient().authenticatedGet(
        '/search?type=users&per_page=8&q=$encoded',
      );
      if (!mounted || revision != _revision) return;
      final results = List<Map<String, dynamic>>.from(
        response['data']?['users'] ?? [],
      );
      setState(() {
        _results = results
            .where((member) => int.tryParse('${member['id']}') != null)
            .toList();
        _message = _results.isEmpty ? 'Aucun membre trouvé' : null;
      });
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() => _message = 'Recherche indisponible');
      }
    }
  }

  void _insert(TextRange range, String replacement) {
    final controller = widget.controller;
    controller.value = TextEditingValue(
      text: controller.text.replaceRange(range.start, range.end, replacement),
      selection: TextSelection.collapsed(
        offset: range.start + replacement.length,
      ),
    );
  }

  void _insertArrobase() {
    if (_currentMention() != null) {
      _menu.open();
      return;
    }
    final controller = widget.controller;
    final selection = controller.selection;
    final end = controller.text.length;
    final range = selection.isValid ? selection : TextRange.collapsed(end);
    final needsSpace =
        range.start > 0 &&
        RegExp(
          r'[\p{L}\p{N}_@]',
          unicode: true,
        ).hasMatch(controller.text[range.start - 1]);
    _insert(range, needsSpace ? ' @' : '@');
  }

  void _select(Map<String, dynamic> member) {
    final range = _currentMention();
    if (range == null) return;
    final name = (member['name']?.toString() ?? 'Membre').replaceAll(
      RegExp(r'[\[\]\r\n]'),
      ' ',
    );
    _insert(range, '@[$name](${member['id']}) ');
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
    controller: _menu,
    menuChildren: [
      if (_message case final message?)
        Padding(padding: const EdgeInsets.all(12), child: Text(message)),
      for (final member in _results)
        MenuItemButton(
          onPressed: () => _select(member),
          child: Text(member['name']?.toString() ?? 'Membre'),
        ),
    ],
    builder: (context, menu, child) => IconButton(
      tooltip: 'Mentionner un membre',
      icon: const Icon(Icons.alternate_email, size: 20),
      onPressed: _insertArrobase,
    ),
  );
}

String readableMentions(String text) => text.replaceAllMapped(
  RegExp(r'@\[([^\]\r\n]+)\]\((\d+)\)'),
  (match) => '@${match[1]}',
);
