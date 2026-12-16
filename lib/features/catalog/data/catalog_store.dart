import 'package:flutter/foundation.dart';

import '../../scanner/domain/code_format.dart';
import '../domain/catalog_import.dart';
import '../domain/product.dart';
import 'catalog_repository.dart';

/// Local product catalogue with a small lookup cache.
class CatalogStore extends ChangeNotifier {
  CatalogStore(this._repo);

  final CatalogRepository _repo;
  final Map<String, Product?> _cache = {};
  int _count = 0;
  int get count => _count;
  bool get isEmpty => _count == 0;

  Future<void> load() async {
    _count = await _repo.count();
    notifyListeners();
  }

  /// Cached synchronous read; null if unknown or not looked up yet.
  Product? cached(String value, CodeFormat format) =>
      _cache['${format.id}\u0000$value'];

  Future<Product?> lookup(String value, CodeFormat format) async {
    if (_count == 0) return null;
    final key = '${format.id}\u0000$value';
    if (_cache.containsKey(key)) return _cache[key];
    final p = await _repo.lookup(catalogKeysFor(value, format));
    _cache[key] = p;
    return p;
  }

  Future<List<Product>> search(String q) => _repo.search(q);

  Future<CatalogImportResult> importCsv(List<int> bytes) async {
    final result = importCatalogCsv(bytes);
    await _repo.upsertAll(result.products);
    _cache.clear();
    await load();
    return result;
  }

  Future<void> delete(String barcode) async {
    await _repo.delete(barcode);
    _cache.clear();
    await load();
  }

  Future<int> clear() async {
    final n = await _repo.clear();
    _cache.clear();
    await load();
    return n;
  }
}
