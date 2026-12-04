import 'package:flutter/material.dart';
import 'package:myreklam/services/api_client.dart';
import 'package:myreklam/services/share_service.dart';

List<String> postHashtags(String text) => RegExp(r'(?:^|[^\p{L}\p{N}_])#([\p{L}\p{N}_]{1,80})(?![\p{L}\p{N}_])', unicode: true)
    .allMatches(text).map((match) => match[1]!.toLowerCase()).toSet().toList();

class PostHashtags extends StatelessWidget {
  final String text;
  const PostHashtags({super.key, required this.text});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, children: postHashtags(text).map((tag) => ActionChip(
    label: Text('#$tag'), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _HashtagFeed(tag: tag))),
  )).toList());
}

class _HashtagFeed extends StatefulWidget {
  final String tag;
  const _HashtagFeed({required this.tag});
  @override
  State<_HashtagFeed> createState() => _HashtagFeedState();
}
class _HashtagFeedState extends State<_HashtagFeed> {
  final List<Map<String, dynamic>> _items = [];
  int _page = 0;
  bool _loading = false, _more = true;
  String? _error;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    if (_loading || !_more) return;
    setState(() { _loading = true; _error = null; });
    try {
      final result = await ApiClient().authenticatedGet('/feed/latest?type=post&hashtag=${Uri.encodeQueryComponent(widget.tag)}&sort=recent&limit=20&page=${_page + 1}&view=cards');
      if (!mounted) return;
      final data = result['data'];
      setState(() { _items.addAll(List<Map<String, dynamic>>.from(data?['items'] ?? [])); _page++; _more = data?['meta']?['has_more'] == true; });
    } catch (_) { if (mounted) setState(() => _error = 'Chargement impossible. Réessayez.'); }
    finally { if (mounted) setState(() => _loading = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text('#${widget.tag}')), body: ListView(padding: const EdgeInsets.all(16), children: [
    if (!_loading && _items.isEmpty && _error == null) const Text('Aucune publication pour ce hashtag.'),
    ..._items.map((item) {
      final resource = item['resource'] as Map? ?? {};
      final author = item['author'] as Map? ?? {};
      return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(author['display_name']?.toString() ?? author['name']?.toString() ?? 'Membre MyReklam', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8), Text(resource['content']?.toString() ?? ''),
        IconButton(tooltip: 'Partager la publication', icon: const Icon(Icons.share_outlined), onPressed: () => ShareService.shareEntity('posts', item['id'].toString())),
      ])));
    }),
    if (_error != null) Text(_error!),
    if (_loading) const Center(child: CircularProgressIndicator()),
    if (!_loading && _more) TextButton(onPressed: _load, child: Text(_error == null ? 'Voir plus' : 'Réessayer')),
  ]));
}
