import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_card.dart';
import 'counter_mode.dart';
import 'settings.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});
  final Store store;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    if (widget.store.pendingAdd) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.store.pendingAdd = false;
        if (mounted) openAddCard(context, widget.store);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        CardsPage(store: widget.store),
        SettingsPage(store: widget.store),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          HapticFeedback.selectionClick();
          setState(() => _tab = i);
        },
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.credit_card_outlined),
              selectedIcon: Icon(Icons.credit_card),
              label: 'Cards'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings'),
        ],
      ),
    );
  }
}

class CardsPage extends StatefulWidget {
  const CardsPage({super.key, required this.store});
  final Store store;

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  String _q = '';
  String? _open;
  final _search = TextEditingController();

  /// The order is fixed when the app opens (most used first) so the list
  /// never jumps around while you're using it. New cards go on top.
  late final Map<String, int> _rank = {
    for (final e in widget.store.sorted.asMap().entries) e.value.id: e.key
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<CardItem> _visible() {
    final list = List<CardItem>.of(widget.store.cards);
    list.sort((a, b) {
      final ra = _rank[a.id], rb = _rank[b.id];
      if (ra == null && rb == null) return b.created.compareTo(a.created);
      if (ra == null) return -1;
      if (rb == null) return 1;
      return ra.compareTo(rb);
    });
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list
        .where((c) =>
            c.name.toLowerCase().contains(q) || c.note.toLowerCase().contains(q))
        .toList();
  }

  void _toggle(CardItem c) {
    HapticFeedback.selectionClick();
    final opening = _open != c.id;
    setState(() => _open = opening ? c.id : null);
    if (opening) widget.store.markUsed(c);
  }

  void _actions(CardItem c) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text('Edit ${c.name}', style: ui(16)),
            onTap: () {
              Navigator.pop(sheet);
              openAddCard(context, widget.store, editing: c);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Pal.warn),
            title: Text('Delete', style: ui(16, color: Pal.warn)),
            onTap: () async {
              Navigator.pop(sheet);
              final ok = await confirmDelete(context, c.name);
              if (ok) widget.store.delete(c.id);
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final cards = _visible();
        return SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: Text('Cards',
                        style: ui(34,
                            weight: FontWeight.w800,
                            color: Colors.white,
                            spacing: -1)),
                  ),
                  IconButton(
                    tooltip: 'Scan a card',
                    onPressed: () =>
                        openAddCard(context, store, scanFirst: true),
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                  IconButton(
                    tooltip: 'Add a card',
                    onPressed: () => openAddCard(context, store),
                    icon: const Icon(Icons.add_rounded, size: 28),
                  ),
                ]),
              ),
              if (store.cards.isEmpty)
                Expanded(child: _Empty(store: store))
              else ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _q = v),
                    textInputAction: TextInputAction.search,
                    style: ui(17),
                    decoration: InputDecoration(
                      hintText: 'Search',
                      prefixIcon: const Icon(Icons.search_rounded, color: Pal.muted),
                      fillColor: Pal.surface2,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none),
                      suffixIcon: _q.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                _search.clear();
                                setState(() => _q = '');
                              },
                              icon: const Icon(Icons.close_rounded)),
                    ),
                  ),
                ),
                Expanded(
                  child: cards.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                              'No card called that. Check the spelling or add it with +.',
                              style: ui(15, color: Pal.muted)),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          itemCount: cards.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final c = cards[i];
                            return _CardRow(
                              card: c,
                              open: _open == c.id,
                              dimmed: _open != null && _open != c.id,
                              onTap: () => _toggle(c),
                              onLongPress: () => _actions(c),
                              onFull: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      CounterMode(store: store, card: c),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.card,
    required this.open,
    required this.dimmed,
    required this.onTap,
    required this.onLongPress,
    required this.onFull,
  });

  final CardItem card;
  final bool open;
  final bool dimmed;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onFull;

  @override
  Widget build(BuildContext context) {
    final a = card.main, b = card.second;
    final fg = open ? onColor(a) : Colors.white;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: dimmed ? 0.4 : 1,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Pal.surface,
          gradient: open ? cardGradient(a, b) : null,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: open ? alpha(a, 0.7) : Colors.transparent),
        ),
        child: Column(children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(children: [
                  CardChip(name: card.name, a: a, b: b),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(card.name,
                        overflow: TextOverflow.ellipsis,
                        style: ui(19, weight: FontWeight.w700, color: fg)),
                  ),
                  AnimatedRotation(
                    duration: const Duration(milliseconds: 250),
                    turns: open ? 0.5 : 0,
                    child: Icon(Icons.expand_more_rounded,
                        color: open ? fg : Pal.faint),
                  ),
                ]),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(children: [
                      BarcodeView(
                          code: card.code, format: card.format, height: 78),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: Text(card.note,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: ui(14, color: alpha(fg, 0.85))),
                        ),
                        FilledButton.tonal(
                          onPressed: onFull,
                          style: FilledButton.styleFrom(
                            backgroundColor: alpha(Colors.black, 0.3),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(44, 44),
                          ),
                          child: Text('Full screen',
                              style: ui(14,
                                  weight: FontWeight.w700,
                                  color: Colors.white)),
                        ),
                      ]),
                    ]),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final acc = store.accent;
    Widget way(IconData icon, String label, VoidCallback onTap) => ListTile(
          leading: Icon(icon, color: Pal.ink),
          title: Text(label, style: ui(16, weight: FontWeight.w600)),
          trailing: const Icon(Icons.chevron_right_rounded, color: Pal.faint),
          onTap: onTap,
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 200,
              height: 126,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFF3A3644), width: 2),
              ),
              child: Text('+', style: pixel(48, color: const Color(0xFF5D5A55))),
            ),
          ),
          const SizedBox(height: 24),
          Text('No cards yet',
              textAlign: TextAlign.center,
              style: ui(26, weight: FontWeight.w800, color: Colors.white)),
          const SizedBox(height: 8),
          Text('Start with the one you show most. It takes about ten seconds.',
              textAlign: TextAlign.center,
              style: ui(15, color: Pal.muted, height: 1.45)),
          const SizedBox(height: 24),
          BigButton(
              label: 'Add a card',
              color: acc,
              height: 60,
              onPressed: () => openAddCard(context, store)),
          const SizedBox(height: 16),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                color: Pal.surface, borderRadius: BorderRadius.circular(18)),
            child: Material(
              type: MaterialType.transparency,
              child: Column(children: [
                way(Icons.qr_code_scanner_rounded, 'Scan the barcode',
                    () => openAddCard(context, store, scanFirst: true)),
                way(Icons.image_outlined, 'From a screenshot',
                    () => openAddCard(context, store, fromImage: true)),
                way(Icons.keyboard_outlined, 'Type the number',
                    () => openAddCard(context, store)),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmDelete(BuildContext context, String name) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Delete $name?', style: ui(20, weight: FontWeight.w800)),
      content: Text('It is only stored on this phone, so this cannot be undone.',
          style: ui(15, color: Pal.muted)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text('Delete', style: ui(15, color: Pal.warn))),
      ],
    ),
  );
  return ok ?? false;
}
