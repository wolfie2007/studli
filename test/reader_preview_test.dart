import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:study_library/core/reader_preview.dart';

class _Document extends Fake implements PdfDocument {
  _Document({this.isEncrypted = false});

  @override
  final bool isEncrypted;
  int requests = 0;

  @override
  List<PdfPage> get pages {
    requests++;
    return const [];
  }
}

void main() {
  testWidgets('preview skips locked files and cancels stale page work', (
    tester,
  ) async {
    final cache = ReaderPreview();
    final owner = Object();
    final locked = _Document(isEncrypted: true);
    final first = _Document();
    final last = _Document();
    const key = ('library', 'item', 'file', 'hash', 1);
    const wait = Duration(seconds: 1);

    cache.schedule(owner, key, locked);
    await tester.pump(wait);
    expect(locked.requests, 0);

    cache.schedule(owner, key, first);
    cache.schedule(owner, key, last);
    cache.cancel(Object());
    await tester.pump(wait);
    expect(first.requests, 0);
    expect(last.requests, 1);
    expect(cache.read(key), isNull);

    cache.schedule(owner, key, first);
    cache.cancel(owner);
    await tester.pump(wait);
    cache.schedule(owner, key, first);
    cache.clear();
    await tester.pump(wait);
    expect(first.requests, 0);
  });
}
