import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'services/chat_giphy_service.dart';
import 'chat_sticker_store.dart';
import 'chat_custom_sticker_store.dart';

class ChatGiphyPanel extends StatefulWidget {
  final bool stickers;
  final bool openMyStickers;
  final int memberId;
  final String Function(String) translate;
  final ValueChanged<ChatGiphyItem> onSelected;
  final VoidCallback onChooseFile;
  final ValueChanged<ChatCustomSticker> onCustomSelected;

  const ChatGiphyPanel({
    super.key,
    required this.stickers,
    this.openMyStickers = false,
    required this.memberId,
    required this.translate,
    required this.onSelected,
    required this.onChooseFile,
    required this.onCustomSelected,
  });

  @override
  State<ChatGiphyPanel> createState() => _ChatGiphyPanelState();
}

class _ChatGiphyPanelState extends State<ChatGiphyPanel> {
  final _service = ChatGiphyService();
  final _searchController = TextEditingController();

  Timer? _debounce;
  List<ChatGiphyItem> _items = [];
  bool _loading = false;
  bool _failed = false;
  int _requestId = 0;
  String _collection = 'trending';
  List<ChatGiphyItem> _favourites = [];
  bool _savingFavourite = false;
  bool _deletingCustomSticker = false;
  List<ChatCustomSticker> _customStickers = [];

  String _tr(String text) => widget.translate(text);

  @override
  void initState() {
    super.initState();

    if (widget.stickers && widget.openMyStickers) {
      _collection = 'custom';
    }

    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;

    if (widget.stickers && _collection == 'custom') {
      final requestId = ++_requestId;

      setState(() {
        _loading = true;
        _failed = false;
        _customStickers = [];
      });

      try {
        final stickers = await ChatCustomStickerStore.load(widget.memberId);

        if (!mounted || requestId != _requestId) return;

        final query = _searchController.text.trim().toLowerCase();

        setState(() {
          _customStickers = stickers.where((item) {
            return item.name.toLowerCase().contains(query);
          }).toList();

          _loading = false;
        });
      } catch (_) {
        if (!mounted || requestId != _requestId) return;

        setState(() {
          _loading = false;
          _failed = true;
        });
      }

      return;
    }

    if (!ChatGiphyService.isConfigured &&
        _collection != 'recent' &&
        _collection != 'favourites') {
      setState(() {
        _items = [];
        _loading = false;
        _failed = false;
      });
      return;
    }

    final requestId = ++_requestId;

    setState(() {
      _loading = true;
      _failed = false;
      _items = [];
    });

    try {
      List<ChatGiphyItem> items;

      if (widget.stickers && _collection == 'recent') {
        items = await ChatStickerStore.loadRecent(widget.memberId);
      } else if (widget.stickers && _collection == 'favourites') {
        items = await ChatStickerStore.loadFavourites(widget.memberId);
      } else {
        items = await _service.loadMedia(
          stickers: widget.stickers,
          query: _searchController.text,
        );
      }

      final favourites = widget.stickers
          ? await ChatStickerStore.loadFavourites(widget.memberId)
          : <ChatGiphyItem>[];

      final query = _searchController.text.trim().toLowerCase();

      if (_collection == 'recent' || _collection == 'favourites') {
        items = items.where((item) {
          return item.title.toLowerCase().contains(query);
        }).toList();
      }

      if (!mounted || requestId != _requestId) return;

      setState(() {
        _items = items;
        _favourites = favourites;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;

      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _requestId++;

    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 220;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _tr(widget.stickers ? 'Choose sticker' : 'Choose GIF'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: _tr(
                    widget.stickers ? 'Search stickers' : 'Search GIFs',
                  ),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _debounce?.cancel();
                      _searchController.clear();
                      _load();
                    },
                  ),
                  filled: true,
                  fillColor: colors.surfaceContainerHighest,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: compact ? 4 : 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            if (widget.stickers && !compact) _buildStickerCategories(),
            Expanded(child: _buildResults()),
            if (!compact)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: _tr('Choose file'),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      onPressed: widget.onChooseFile,
                    ),
                    const Spacer(),
                    Text(
                      'Powered by GIPHY',
                      style: TextStyle(
                        fontSize: 10,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  void _selectCollection(String collection, {String query = ''}) {
    _debounce?.cancel();
    FocusScope.of(context).unfocus();

    setState(() {
      _collection = collection;
      _searchController.text = query;
    });

    _load();
  }

  Future<void> _toggleFavourite(ChatGiphyItem item) async {
    if (_savingFavourite) return;

    _savingFavourite = true;

    try {
      final added = await ChatStickerStore.toggleFavourite(
        widget.memberId,
        item,
      );

      final favourites = await ChatStickerStore.loadFavourites(widget.memberId);

      if (!mounted) return;

      setState(() {
        _favourites = favourites;

        if (_collection == 'favourites' && !added) {
          _items.removeWhere((entry) => entry.id == item.id);
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(added ? 'Added to favourites' : 'Removed from favourites'),
          ),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tr('Could not update favourites'))),
      );
    } finally {
      _savingFavourite = false;
    }
  }

  Widget _collectionButton(
    IconData icon,
    String label,
    String collection, {
    String query = '',
  }) {
    final colors = Theme.of(context).colorScheme;

    return IconButton(
      tooltip: _tr(label),
      color: _collection == collection
          ? colors.primary
          : colors.onSurfaceVariant,
      icon: Icon(icon),
      onPressed: () {
        _selectCollection(collection, query: query);
      },
    );
  }

  Widget _buildStickerCategories() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          IconButton(
            tooltip: _tr('Choose sticker'),
            icon: const Icon(Icons.add_circle_outline),
            onPressed: widget.onChooseFile,
          ),
          _collectionButton(
            Icons.collections_outlined,
            'My Stickers',
            'custom',
          ),
          _collectionButton(Icons.history, 'Recent stickers', 'recent'),
          _collectionButton(
            Icons.star_outline,
            'Favourite stickers',
            'favourites',
          ),
          _collectionButton(
            Icons.local_fire_department_outlined,
            'Trending stickers',
            'trending',
          ),
          _collectionButton(
            Icons.emoji_emotions_outlined,
            'Funny stickers',
            'funny',
            query: 'funny',
          ),
          _collectionButton(
            Icons.favorite_border,
            'Love stickers',
            'love',
            query: 'love',
          ),
          _collectionButton(
            Icons.celebration_outlined,
            'Celebration stickers',
            'celebration',
            query: 'celebration',
          ),
        ],
      ),
    );
  }

  Future<void> _deleteCustomSticker(ChatCustomSticker sticker) async {
    if (_deletingCustomSticker) return;

    _deletingCustomSticker = true;

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_tr('Delete sticker')),
          content: Text(_tr('Remove this sticker from My Stickers?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tr('Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(_tr('Delete')),
            ),
          ],
        ),
      );

      if (!mounted || confirmed != true) return;

      await ChatCustomStickerStore.remove(widget.memberId, sticker.id);

      if (!mounted) return;

      await _load();
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_tr('Could not delete sticker'))));
    } finally {
      _deletingCustomSticker = false;
    }
  }

  Widget _buildCustomStickers() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_failed) {
      return Center(
        child: TextButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh),
          label: Text(_tr('Could not load. Try again')),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: _customStickers.length + 1,
      itemBuilder: (context, index) {
        if (index == _customStickers.length) {
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: widget.onChooseFile,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add_circle_outline),
                  Text(_tr('Create'), style: const TextStyle(fontSize: 11)),
                ],
              ),
            ),
          );
        }

        final sticker = _customStickers[index];

        return GestureDetector(
          onTap: () => widget.onCustomSelected(sticker),
          onLongPress: () => _deleteCustomSticker(sticker),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              sticker.bytes,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Center(child: Icon(Icons.broken_image_outlined)),
            ),
          ),
        );
      },
    );
  }

  Widget _buildResults() {
    if (widget.stickers && _collection == 'custom') {
      return _buildCustomStickers();
    }

    if (!ChatGiphyService.isConfigured &&
        _collection != 'recent' &&
        _collection != 'favourites') {
      return Center(
        child: Text(
          _tr('GIF and sticker service is not configured'),
          textAlign: TextAlign.center,
        ),
      );
    }

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_failed) {
      return Center(
        child: TextButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh),
          label: Text(_tr('Could not load. Try again')),
        ),
      );
    }

    if (_items.isEmpty) {
      final emptyMessage = widget.stickers && _collection == 'favourites'
          ? 'No favourite stickers'
          : widget.stickers && _collection == 'recent'
          ? 'No recent stickers'
          : 'No results found';

      return Center(
        child: Text(_tr(emptyMessage), textAlign: TextAlign.center),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: widget.stickers ? 4 : 3,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: widget.stickers ? 1 : 1.25,
      ),
      itemCount: _items.length,
      itemBuilder: (context, index) {
        final item = _items[index];

        return GestureDetector(
          onTap: () => widget.onSelected(item),
          onLongPress: widget.stickers ? () => _toggleFavourite(item) : null,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  item.previewUrl,
                  fit: widget.stickers ? BoxFit.contain : BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                ),
                if (widget.stickers &&
                    _favourites.any((entry) => entry.id == item.id))
                  const Positioned(
                    top: 3,
                    right: 3,
                    child: Icon(Icons.star, color: Colors.amber, size: 16),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
