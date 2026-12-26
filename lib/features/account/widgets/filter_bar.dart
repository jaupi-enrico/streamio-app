import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/core_providers.dart';
import '../library_filters.dart';
import '../../../shared/widgets/back_menu_anchor.dart';

/// Search and source, plus whatever [extra] a tab adds.
class LibraryFilterBar extends ConsumerStatefulWidget {
  const LibraryFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
    this.extra = const [],
  });

  final LibraryFilter filter;
  final ValueChanged<LibraryFilter> onChanged;
  final List<Widget> extra;

  @override
  ConsumerState<LibraryFilterBar> createState() => _LibraryFilterBarState();
}

class _LibraryFilterBarState extends ConsumerState<LibraryFilterBar> {
  late final _search = TextEditingController(text: widget.filter.search);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _submit() =>
      widget.onChanged(widget.filter.withSearch(_search.text.trim()));

  @override
  Widget build(BuildContext context) {
    final providers =
        ref.watch(providerCatalogProvider).value?.providers ?? const [];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'Search',
              isDense: true,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward),
                tooltip: 'Apply',
                onPressed: _submit,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterDropdown<String>(
                value: widget.filter.provider,
                any: 'All sources',
                options: {for (final p in providers) p.name: p.displayName},
                onChanged: (v) =>
                    widget.onChanged(widget.filter.withProvider(v)),
              ),
              ...widget.extra,
              if (!widget.filter.isEmpty)
                TextButton(
                  onPressed: () {
                    _search.clear();
                    widget.onChanged(const LibraryFilter());
                  },
                  child: const Text('Clear filters'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A menu button whose first entry, null, means "no filter". Sized to the
/// current choice (a `DropdownButton` takes the width of its longest one, which
/// puts every filter on a line of its own).
class FilterDropdown<T> extends StatelessWidget {
  const FilterDropdown({
    super.key,
    required this.value,
    required this.any,
    required this.options,
    required this.onChanged,
  });

  final T? value;
  final String any;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = options.containsKey(value) ? value : null;

    Widget item(T? option, String label) => MenuItemButton(
          autofocus: option == current,
          onPressed: () => onChanged(option),
          trailingIcon:
              option == current ? const Icon(Icons.check, size: 18) : null,
          child: Text(label),
        );

    return BackMenuAnchor(
      style: const MenuStyle(
          maximumSize: WidgetStatePropertyAll(Size.fromHeight(360))),
      menuChildren: [
        item(null, any),
        for (final entry in options.entries) item(entry.key, entry.value),
      ],
      builder: (context, menu, _) => TextButton.icon(
        iconAlignment: IconAlignment.end,
        icon: const Icon(Icons.arrow_drop_down),
        label: Text(current == null ? any : options[current]!),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}
