import 'package:flutter/material.dart';

import 'lib_api.dart';

class EventsPage extends StatefulWidget {
  const EventsPage({super.key});

  @override
  State<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends State<EventsPage> {
  Object? _data;
  String? _err;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final m = await Api.schoolEventList();
      final c = m['code'] == null ? '' : m['code'].toString();
      _data =
          (c == '0' || c == '200' || c == '1') ? (m['content'] ?? m['data'] ?? m) : m;
    } catch (e) {
      _err = e.toString();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _pick(Map m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v != null && v.toString().isNotEmpty) return v.toString();
    }
    return '';
  }

  Widget _item(Map e) {
    final title =
        _pick(e, ['title', 'event_name', 'name', 'act_title', 'activity_name']);
    final time = _pick(e, ['start_time', 'time', 'activity_time', 'date']);
    final place = _pick(e, ['location', 'address', 'place', 'sign_address']);
    final id = _pick(e, ['id', 'event_id', 'act_id']);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ListTile(
        title: Text(title.isEmpty ? '(无标题) #' + id : title,
            maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
            [if (time.isNotEmpty) time, if (place.isNotEmpty) place]
                .join(' · '),
            style: const TextStyle(fontSize: 12),
            maxLines: 2,
            overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Widget _render(Object? d) {
    if (d is List) {
      if (d.isEmpty) return const Center(child: Text('暂无活动'));
      return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: d.length,
          itemBuilder: (c, i) {
            final e = d[i];
            if (e is Map) return _item(e.cast<String, dynamic>());
            return Card(
                margin: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 6),
                child: ListTile(title: Text(e.toString())));
          });
    }
    if (d is Map) {
      if (d.isEmpty) return const Center(child: Text('暂无学生活动'));
      final inner = d['list'] ?? d['events'] ?? d['data'] ?? d['items'] ?? d['school_events'];
      if (inner is List) return _render(inner);
      // content may nest: {content: {list: []}} etc.
      for (final v in d.values) {
        if (v is List) return _render(v);
      }
    }
    final t = d == null ? '' : d.toString();
    return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(
            t.length > 8000 ? t.substring(0, 8000) + '…' : t,
            style: const TextStyle(fontSize: 12)));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: _busy
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_err!,
                                style: const TextStyle(color: Colors.red)),
                            const SizedBox(height: 12),
                            ElevatedButton(
                                onPressed: _load, child: const Text('重试')),
                          ])))
              : _render(_data),
    );
  }
}
