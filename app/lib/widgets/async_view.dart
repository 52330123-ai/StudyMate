import 'package:flutter/material.dart';

import 'common.dart';

/// Loads data and shows the matching state: spinner, error with retry, empty
/// message or the content. Pull down to refresh.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({
    super.key,
    required this.load,
    required this.builder,
    this.isEmpty,
    this.emptyText = 'Nothing here yet.',
    this.emptyIcon = Icons.inbox_outlined,
    this.header = const [],
  });

  final Future<T> Function() load;
  final List<Widget> Function(BuildContext context, T data, VoidCallback refresh) builder;
  final bool Function(T data)? isEmpty;
  final String emptyText;
  final IconData emptyIcon;

  /// Widgets that stay visible in every state (for example filters).
  final List<Widget> header;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.load();
      if (!mounted || request != _request) return; // an older answer arrived late
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> content;
    final data = _data;
    if (_loading) {
      content = const [Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))];
    } else if (_error != null || data == null) {
      content = [
        StateMessage(
          icon: Icons.cloud_off_outlined,
          text: '$_error',
          action: FilledButton.icon(onPressed: _reload, icon: const Icon(Icons.refresh), label: const Text('Retry')),
        )
      ];
    } else if (widget.isEmpty?.call(data) ?? false) {
      content = [StateMessage(icon: widget.emptyIcon, text: widget.emptyText)];
    } else {
      content = widget.builder(context, data, _reload);
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [...widget.header, ...content],
      ),
    );
  }
}
