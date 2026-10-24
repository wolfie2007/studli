import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'design.dart';

/// The page number is edited here, in the reading toolbar, without a modal.
class PdfReaderToolbar extends StatelessWidget {
  final int page, total;
  final bool bookmarked, enabled;
  final VoidCallback? onPrevious, onNext, onFit, onBookmark;
  final ValueChanged<int> onPage;
  const PdfReaderToolbar({
    super.key,
    required this.page,
    required this.total,
    required this.bookmarked,
    required this.enabled,
    required this.onPage,
    this.onPrevious,
    this.onNext,
    this.onFit,
    this.onBookmark,
  });

  @override
  Widget build(BuildContext context) {
    final navigation = <Widget>[
      SketchButton(
        Sketch.previous,
        label: 'Previous page',
        onPressed: onPrevious,
      ),
      Expanded(
        child: _PageNumberField(
          page: page,
          total: total,
          enabled: enabled,
          onPage: onPage,
        ),
      ),
      SketchButton(Sketch.arrow, label: 'Next page', onPressed: onNext),
    ];
    final actions = <Widget>[
      AppIconButton(
        icon: AppIcons.arrowsH,
        semanticLabel: 'Fit page',
        onPressed: onFit,
      ),
      Tooltip(
        message: bookmarked ? 'Remove page bookmark' : 'Bookmark page',
        child: Semantics(
          button: true,
          toggled: bookmarked,
          label: bookmarked ? 'Remove page bookmark' : 'Bookmark page',
          child: ExcludeSemantics(
            child: PressScale(
              child: IconButton(
                onPressed: onBookmark,
                icon: BookmarkMark(active: bookmarked),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ),
          ),
        ),
      ),
    ];
    if (MediaQuery.textScalerOf(context).scale(13) > 16) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: navigation),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: actions,
          ),
        ],
      );
    }
    return Row(children: [...navigation, ...actions]);
  }
}

class _PageNumberField extends StatefulWidget {
  final int page, total;
  final bool enabled;
  final ValueChanged<int> onPage;
  const _PageNumberField({
    required this.page,
    required this.total,
    required this.enabled,
    required this.onPage,
  });
  @override
  State<_PageNumberField> createState() => _PageNumberFieldState();
}

class _PageNumberFieldState extends State<_PageNumberField> {
  late final input = TextEditingController(text: '${widget.page}');
  final focus = FocusNode();
  String? error;
  @override
  void initState() {
    super.initState();
    focus.addListener(sync);
  }

  void sync() {
    if (!focus.hasFocus) input.text = '${widget.page}';
  }

  @override
  void didUpdateWidget(_PageNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!focus.hasFocus) input.text = '${widget.page}';
  }

  @override
  void dispose() {
    focus.removeListener(sync);
    focus.dispose();
    input.dispose();
    super.dispose();
  }

  void submit(String value) {
    final number = int.tryParse(value);
    if (number == null || number < 1 || number > widget.total) {
      setState(() => error = 'Use 1–${widget.total}');
      return;
    }
    setState(() => error = null);
    widget.onPage(number);
    focus.unfocus();
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Flexible(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 100),
          child: TextField(
            key: const ValueKey('pdf-page-number'),
            controller: input,
            focusNode: focus,
            enabled: widget.enabled,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.go,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(9),
            ],
            onTap: () => input.selection = TextSelection(
              baseOffset: 0,
              extentOffset: input.text.length,
            ),
            onTapOutside: (_) => focus.unfocus(),
            onChanged: (_) {
              if (error != null) setState(() => error = null);
            },
            onSubmitted: submit,
            decoration: InputDecoration(
              labelText: 'Page',
              errorText: error,
              errorMaxLines: 2,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Text(
          '/ ${widget.total > 0 ? widget.total : '—'}',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
    ],
  );
}

/// Lazy thumbnails. Number entry remains in the reading toolbar.
class PdfPageBrowser extends StatefulWidget {
  final PdfDocument document;
  final int page;
  final List<int> bookmarks;
  const PdfPageBrowser({
    super.key,
    required this.document,
    required this.page,
    required this.bookmarks,
  });
  @override
  State<PdfPageBrowser> createState() => _PdfPageBrowserState();
}

class _PdfPageBrowserState extends State<PdfPageBrowser> {
  bool savedOnly = false;
  late final scroll = ScrollController();
  bool positioned = false;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = savedOnly
        ? widget.bookmarks
        : List.generate(widget.document.pages.length, (i) => i + 1);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .74,
      child: Column(
        children: [
          sheetHeader(context, 'Pages'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All pages'),
                  selected: !savedOnly,
                  onSelected: (_) => setState(() {
                    savedOnly = false;
                    positioned = false;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Bookmarks'),
                  selected: savedOnly,
                  onSelected: (_) => setState(() {
                    savedOnly = true;
                    positioned = false;
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: pages.isEmpty
                ? const Center(child: Text('No bookmarked pages.'))
                : LayoutBuilder(
                    builder: (context, box) {
                      final columns = box.maxWidth >= 480 ? 4 : 3;
                      final cellWidth =
                          (box.maxWidth - 40 - (columns - 1) * 12) / columns;
                      final textHeight =
                          MediaQuery.textScalerOf(context).scale(14) + 12;
                      final cellHeight = cellWidth * 1.42 + textHeight;
                      if (!positioned) {
                        positioned = true;
                        final index = pages.indexOf(widget.page);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && scroll.hasClients) {
                            scroll.jumpTo(
                              ((index < 0 ? 0 : index) ~/
                                      columns *
                                      (cellHeight + 16))
                                  .clamp(0.0, scroll.position.maxScrollExtent),
                            );
                          }
                        });
                      }
                      return GridView.builder(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisExtent: cellHeight,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 16,
                        ),
                        itemCount: pages.length,
                        itemBuilder: (context, index) {
                          final number = pages[index];
                          return Semantics(
                            selected: number == widget.page,
                            child: PressScale(
                              child: InkWell(
                                onTap: () => Navigator.pop(context, number),
                                borderRadius: BorderRadius.circular(10),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(3),
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: number == widget.page
                                                ? Theme.of(
                                                    context,
                                                  ).colorScheme.primary
                                                : Theme.of(
                                                    context,
                                                  ).colorScheme.outline,
                                            width: number == widget.page
                                                ? 2
                                                : 1,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: PdfPageView(
                                          decoration: const BoxDecoration(
                                            color: Colors.white,
                                          ),
                                          document: widget.document,
                                          pageNumber: number,
                                          maximumDpi: 80,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '$number',
                                      semanticsLabel: 'Page $number',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.labelMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
