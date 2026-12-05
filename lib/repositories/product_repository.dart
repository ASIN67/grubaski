import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/hive_service.dart';
import '../services/open_food_facts_service.dart';
import '../services/supabase_service.dart';
import '../utils/string_utils.dart';

/// Repository managing food products: local cached items, custom user-created
/// products, and remote catalog lookups via Supabase public_products and Open Food Facts.
class ProductRepository {
  final HiveService _hiveService;
  final OpenFoodFactsService _openFoodFactsService;
  final SupabaseService _supabaseService;
  static const _uuid = Uuid();

  ProductRepository({
    HiveService? hiveService,
    OpenFoodFactsService? openFoodFactsService,
    SupabaseService? supabaseService,
  })  : _hiveService = hiveService ?? HiveService.instance,
        _openFoodFactsService = openFoodFactsService ?? OpenFoodFactsService(),
        _supabaseService = supabaseService ?? SupabaseService.instance;

  Box<FoodProduct> get _box => _hiveService.foodProductsBox;
  Map<String, _IndexedProduct>? _cachedIndexById;
  bool _indexDirty = true;
  int _cachedBoxLength = -1;

  @visibleForTesting
  int indexBuildCount = 0;

  void _invalidateIndex() {
    _indexDirty = true;
    _cachedIndexById = null;
  }

  static bool _isSearchableProduct(FoodProduct p) =>
      !p.isRecipe && !p.id.startsWith('recipe_');

  static _IndexedProduct _buildIndexedProduct(FoodProduct p) {
    final nTokens = tokenizeForSearch(p.name);
    final bTokens =
        p.brand != null ? tokenizeForSearch(p.brand!) : const <String>[];
    return _IndexedProduct(
      product: p,
      nameNorm: normalizeForSearch(p.name),
      brandNorm: p.brand != null ? normalizeForSearch(p.brand!) : null,
      barcode: p.barcode?.trim() ?? '',
      nameTokens: nTokens,
      nameStems: nTokens.map(polishStem).toList(growable: false),
      brandTokens: bTokens,
      brandStems: bTokens.map(polishStem).toList(growable: false),
    );
  }

  void _upsertCachedIndex(Iterable<FoodProduct> products) {
    final cached = _cachedIndexById;
    if (_indexDirty || cached == null) {
      _indexDirty = true;
      return;
    }
    for (final p in products) {
      if (_isSearchableProduct(p)) {
        cached[p.id] = _buildIndexedProduct(p);
      } else {
        cached.remove(p.id);
      }
    }
    _cachedBoxLength = _box.length;
  }

  void _removeFromCachedIndex(String id) {
    final cached = _cachedIndexById;
    if (_indexDirty || cached == null) {
      _invalidateIndex();
      return;
    }
    cached.remove(id);
    _cachedBoxLength = _box.length;
  }

  Iterable<_IndexedProduct> _getIndex() {
    final cached = _cachedIndexById;
    final boxLength = _box.length;
    if (!_indexDirty && cached != null && _cachedBoxLength == boxLength) {
      return cached.values;
    }
    indexBuildCount++;
    final indexMap = <String, _IndexedProduct>{
      for (final p in _box.values)
        if (_isSearchableProduct(p)) p.id: _buildIndexedProduct(p),
    };
    _cachedIndexById = indexMap;
    _cachedBoxLength = boxLength;
    _indexDirty = false;
    return indexMap.values;
  }

  /// Returns all food products saved in local storage.
  List<FoodProduct> getAllLocalProducts() {
    return _box.values
        .where((p) => !p.isRecipe && !p.id.startsWith('recipe_'))
        .toList();
  }

  /// Returns a specific product by its internal [id] from local storage, or null if absent.
  FoodProduct? getProductById(String id) {
    return _box.get(id);
  }

  /// Searches local storage for a product matching the given [barcode].
  FoodProduct? getLocalProductByBarcode(String barcode) {
    final cleanBarcode = barcode.trim();
    if (cleanBarcode.isEmpty) return null;

    final index = _getIndex();
    for (final item in index) {
      if (item.barcode == cleanBarcode) {
        return item.product;
      }
    }
    return null;
  }

  /// Finds a product by its [barcode]. First checks local cache. If not found locally
  /// and [searchRemoteIfNotFound] is true, queries Open Food Facts API and caches
  /// the result locally upon successful discovery.
  Future<FoodProduct?> findProductByBarcode(
    String barcode, {
    bool searchRemoteIfNotFound = true,
  }) async {
    final cleanBarcode = barcode.trim();
    if (cleanBarcode.isEmpty) return null;

    // 1. Check local Hive cache
    final localProduct = getLocalProductByBarcode(cleanBarcode);
    if (localProduct != null) {
      return localProduct;
    }

    if (!searchRemoteIfNotFound) {
      return null;
    }

    // 2. Query Supabase public_products catalog
    try {
      final table = _supabaseService.publicProductsTable;
      if (table != null) {
        final row =
            await table.select().eq('barcode', cleanBarcode).maybeSingle();
        if (row != null) {
          final product = _mapRowToFoodProduct(row);
          final cached = await cacheRemoteProducts([product]);
          return cached.single;
        }
      }
    } catch (e) {
      debugPrint('ProductRepository: Supabase barcode search failed ($e)');
    }

    // 3. Query remote Open Food Facts API
    final remoteProduct =
        await _openFoodFactsService.getProductByBarcode(cleanBarcode);

    if (remoteProduct == null) return null;
    final cached = await cacheRemoteProducts([remoteProduct]);
    return cached.single;
  }

  /// Persists a food product in local storage using its [FoodProduct.id] as key.
  Future<void> saveProduct(FoodProduct product) async {
    final canPatch =
        !_indexDirty && _cachedIndexById != null && _box.length == _cachedBoxLength;
    await _box.put(product.id, product);
    if (canPatch) {
      _upsertCachedIndex([product]);
    } else {
      _invalidateIndex();
    }
  }

  /// Persists multiple food products in a single batch operation.
  Future<void> saveProducts(Iterable<FoodProduct> products) async {
    if (products.isEmpty) return;
    final canPatch =
        !_indexDirty && _cachedIndexById != null && _box.length == _cachedBoxLength;
    final map = {for (final p in products) p.id: p};
    await _box.putAll(map);
    if (canPatch) {
      _upsertCachedIndex(map.values);
    } else {
      _invalidateIndex();
    }
  }

  /// Resolves remote results to cached products, preserving their favorite state.
  Future<List<FoodProduct>> cacheRemoteProducts(
    Iterable<FoodProduct> products,
  ) async {
    final canPatch =
        !_indexDirty && _cachedIndexById != null && _box.length == _cachedBoxLength;
    final byBarcode = <String, FoodProduct>{
      for (final product in _box.values)
        if (product.barcode != null && product.barcode!.isNotEmpty)
          product.barcode!: product,
    };
    final newProducts = <String, FoodProduct>{};
    final results = <String, FoodProduct>{};
    for (final product in products) {
      final cached = _box.get(product.id) ??
          byBarcode[product.barcode] ??
          newProducts[product.id];
      final resolved = cached ?? product;
      if (cached == null) {
        newProducts[product.id] = product;
        final barcode = product.barcode;
        if (barcode != null && barcode.isNotEmpty) {
          byBarcode[barcode] = product;
        }
      }
      results[resolved.id] = resolved;
    }
    if (newProducts.isNotEmpty) {
      await _box.putAll(newProducts);
      if (canPatch) {
        _upsertCachedIndex(newProducts.values);
      } else {
        _invalidateIndex();
      }
    }
    return results.values.toList();
  }

  Future<void> toggleFavorite(FoodProduct product) async {
    final current = _box.get(product.id) ??
        (product.barcode == null
            ? null
            : getLocalProductByBarcode(product.barcode!));
    await saveProduct(
      (current ?? product)
          .copyWith(isFavorite: !(current?.isFavorite ?? false)),
    );
  }

  /// Stores the recipe and its computed nutrition in the same Hive record.
  Future<FoodProduct> createRecipe({
    required String name,
    required List<RecipeIngredient> ingredients,
  }) async {
    if (name.trim().isEmpty ||
        ingredients.isEmpty ||
        ingredients.any((ingredient) =>
            ingredient.product.usesPortions ||
            !ingredient.grams.isFinite ||
            ingredient.grams <= 0)) {
      throw ArgumentError('A recipe requires a name and valid ingredients.');
    }

    final totals = RecipeIngredient.totalNutrition(ingredients);
    if ([
      totals.calories,
      totals.protein,
      totals.carbs,
      totals.fat,
      totals.fiber,
    ].any((value) => !value.isFinite || value < 0)) {
      throw ArgumentError('Recipe nutrition must be finite and nonnegative.');
    }
    final recipe = FoodProduct(
      id: _uuid.v4(),
      name: name.trim(),
      caloriesPer100g: totals.calories,
      proteinPer100g: totals.protein,
      carbsPer100g: totals.carbs,
      fatPer100g: totals.fat,
      fiberPer100g: totals.fiber,
      isCustom: true,
      recipeIngredients: List.unmodifiable(ingredients),
    );
    await saveProduct(recipe);
    return recipe;
  }

  /// Deletes a food product by its [id] from local storage.
  Future<void> deleteProduct(String id) async {
    final canPatch =
        !_indexDirty && _cachedIndexById != null && _box.length == _cachedBoxLength;
    await _box.delete(id);
    if (canPatch) {
      _removeFromCachedIndex(id);
    } else {
      _invalidateIndex();
    }
  }

  /// Creates and saves a new custom food product authored by the user.
  Future<FoodProduct> createCustomProduct({
    required String name,
    String? brand,
    String? barcode,
    required double caloriesPer100g,
    required double proteinPer100g,
    required double carbsPer100g,
    required double fatPer100g,
    double? fiberPer100g,
    double servingSizeGrams = 100.0,
    String? servingName,
    bool sharePublicly = false,
  }) async {
    final customProduct = FoodProduct(
      id: _uuid.v4(),
      barcode: barcode?.trim().isEmpty == true ? null : barcode?.trim(),
      name: name.trim(),
      brand: brand?.trim().isEmpty == true ? null : brand?.trim(),
      caloriesPer100g: caloriesPer100g,
      proteinPer100g: proteinPer100g,
      carbsPer100g: carbsPer100g,
      fatPer100g: fatPer100g,
      fiberPer100g: fiberPer100g,
      servingSizeGrams: servingSizeGrams,
      servingName:
          servingName?.trim().isEmpty == true ? null : servingName?.trim(),
      isCustom: true,
    );

    await saveProduct(customProduct);

    // Only upload to Supabase if explicitly requested, and strictly exclude AI meals or recipes.
    if (sharePublicly &&
        !_isPrivateOrAiProduct(customProduct)) {
      unawaited(uploadProductToSupabase(customProduct));
    }

    return customProduct;
  }

  /// Checks if a product is a private AI estimation, AI suggestion, or recipe that should NOT be in public_products.
  static bool _isPrivateOrAiProduct(FoodProduct product) {
    final brand = product.brand?.toLowerCase() ?? '';
    final id = product.id.toLowerCase();
    final name = product.name.toLowerCase();

    return product.isRecipe ||
        id.startsWith('recipe_') ||
        id.startsWith('ai_') ||
        brand == 'ai oszacowanie' ||
        brand == 'ai dokończ moje makro' ||
        brand.startsWith('ai ') ||
        brand == 'przepis' ||
        name.startsWith('✨');
  }

  /// Uploads a custom product to Supabase public_products table so it is shared with other users.
  Future<void> uploadProductToSupabase(FoodProduct product) async {
    // Strictly prevent AI estimates and private user calculations from leaking into public database
    if (_isPrivateOrAiProduct(product)) {
      debugPrint('ProductRepository: Skipped uploading private/AI item ${product.id} (${product.name}) to Supabase.');
      return;
    }

    try {
      final table = _supabaseService.publicProductsTable;
      final userId = _supabaseService.currentUserId;
      if (table == null || !_supabaseService.isAuthenticated || userId == null) {
        return;
      }

      await table.upsert({
        'id': product.id,
        'barcode': product.barcode,
        'name': product.name,
        'brand': product.brand,
        'calories_per_100g': product.caloriesPer100g,
        'protein_per_100g': product.proteinPer100g,
        'carbs_per_100g': product.carbsPer100g,
        'fat_per_100g': product.fatPer100g,
        'fiber_per_100g': product.fiberPer100g,
        'serving_size_grams': product.servingSizeGrams,
        'serving_name': product.servingName,
        'is_custom': true,
        'created_by': userId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      debugPrint('ProductRepository: Uploaded custom product ${product.id} to Supabase.');
    } catch (e) {
      debugPrint('ProductRepository: Failed to upload custom product to Supabase: $e');
    }
  }

  /// Pushes any local custom products to Supabase in the background.
  Future<void> syncLocalCustomProducts() async {
    try {
      final custom = getCustomProducts();
      for (final product in custom) {
        if (!_isPrivateOrAiProduct(product)) {
          unawaited(uploadProductToSupabase(product));
        }
      }
    } catch (e) {
      debugPrint('ProductRepository: Failed to sync local custom products: $e');
    }
  }

  /// Returns all custom products created by the user (excluding recipes and AI estimations).
  List<FoodProduct> getCustomProducts() {
    return _box.values
        .where((p) => p.isCustom && !_isPrivateOrAiProduct(p))
        .toList();
  }

  /// Performs an intelligent, prioritized local search across product name, brand,
  /// and barcode, with full support for Polish diacritics stripping (e.g. "bulka" -> "bułka",
  /// "twarog" -> "twaróg", "jajko" -> "jajko").
  ///
  /// Ranking priority:
  /// 1. Exact match or starts-with query in product name.
  /// 2. Word boundary match or contains query in product name or brand.
  /// 3. Favorite products ([FoodProduct.isFavorite]) receive a light bonus.
  List<FoodProduct> searchLocalProducts(String query) {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return getAllLocalProducts();

    final queryNorm = normalizeForSearch(cleanQuery);
    final queryTokens = tokenizeForSearch(cleanQuery);
    final queryStems = queryTokens.map(polishStem).toList(growable: false);
    final isNumericQuery = RegExp(r'^\d+$').hasMatch(cleanQuery);

    final scored = <_ScoredProduct>[];
    final index = _getIndex();

    for (final item in index) {
      final score = _calculateSearchScore(
        product: item.product,
        nameNorm: item.nameNorm,
        brandNorm: item.brandNorm,
        barcode: item.barcode,
        nameTokens: item.nameTokens,
        nameStems: item.nameStems,
        brandTokens: item.brandTokens,
        brandStems: item.brandStems,
        queryNorm: queryNorm,
        queryTokens: queryTokens,
        queryStems: queryStems,
        cleanBarcodeQuery: isNumericQuery ? cleanQuery : '',
      );

      if (score > 0) {
        scored.add(_ScoredProduct(item.product, score));
      }
    }

    scored.sort();
    return scored.map((item) => item.product).toList();
  }

  int _calculateSearchScore({
    required FoodProduct product,
    required String nameNorm,
    required String? brandNorm,
    required String barcode,
    required List<String> nameTokens,
    required List<String> nameStems,
    required List<String> brandTokens,
    required List<String> brandStems,
    required String queryNorm,
    required List<String> queryTokens,
    required List<String> queryStems,
    required String cleanBarcodeQuery,
  }) {
    var baseScore = 0;

    // 1-3. Exact, starts-with, or contains match on name via single indexOf scan
    final nameIdx = nameNorm.indexOf(queryNorm);
    if (nameIdx == 0) {
      if (nameNorm.length == queryNorm.length) {
        baseScore = 1000;
      } else {
        final closeness = (30 - (nameNorm.length - queryNorm.length)).clamp(0, 30);
        baseScore = 800 + closeness;
      }
    } else if (nameIdx > 0) {
      baseScore = _isWordBoundary(nameNorm, nameIdx) ? 650 : 500;
    }

    // Brand matching (single query match) — max score 450
    if (baseScore < 450 && brandNorm != null) {
      final brandIdx = brandNorm.indexOf(queryNorm);
      if (brandIdx == 0) {
        final brandScore = brandNorm.length == queryNorm.length ? 450 : 400;
        if (brandScore > baseScore) baseScore = brandScore;
      } else if (brandIdx > 0) {
        if (300 > baseScore) baseScore = 300;
      }
    }

    // Barcode matching — max score 950
    if (baseScore < 950 && cleanBarcodeQuery.isNotEmpty && barcode.isNotEmpty) {
      var barcodeScore = 0;
      if (barcode == cleanBarcodeQuery) {
        barcodeScore = 950;
      } else if (barcode.contains(cleanBarcodeQuery)) {
        barcodeScore = 250;
      }
      if (barcodeScore > baseScore) {
        baseScore = barcodeScore;
      }
    }

    // Multi-token Polish inflection & brand alias matching (when query has multiple words) — max score 470
    if (baseScore < 470 && queryTokens.length > 1) {
      var matchedCount = 0;
      var allInName = true;
      var exactWordMatches = 0;

      for (var i = 0; i < queryTokens.length; i++) {
        final qToken = queryTokens[i];
        final qStem = queryStems[i];
        var tokenMatchedInName = false;
        var tokenMatchedInBrand = false;

        // Check name words
        for (var j = 0; j < nameTokens.length; j++) {
          final nToken = nameTokens[j];
          final nStem = nameStems[j];

          if (nToken == qToken) {
            tokenMatchedInName = true;
            exactWordMatches++;
            break;
          } else if (nStem == qStem && qStem.length >= 3) {
            tokenMatchedInName = true;
            break;
          } else if (nToken.startsWith(qToken) || (qToken.length >= 4 && nToken.startsWith(qStem))) {
            tokenMatchedInName = true;
            break;
          } else if (nToken.contains(qToken)) {
            tokenMatchedInName = true;
            break;
          }
        }

        // Check brand & brand aliases
        if (!tokenMatchedInName && brandNorm != null) {
          if (matchBrandAlias(brandNorm, qToken, qStem)) {
            tokenMatchedInBrand = true;
          } else {
            for (var k = 0; k < brandTokens.length; k++) {
              final bToken = brandTokens[k];
              final bStem = brandStems[k];
              if (bToken == qToken || bStem == qStem || bToken.startsWith(qToken)) {
                tokenMatchedInBrand = true;
                break;
              }
            }
          }
        }

        if (tokenMatchedInName) {
          matchedCount++;
        } else if (tokenMatchedInBrand) {
          matchedCount++;
          allInName = false;
        } else {
          allInName = false;
          // Early exit if fewer than 3 tokens (all must match) or more than 1 miss on 3+ tokens
          if (queryTokens.length < 3 || (i + 1 - matchedCount) > 1) {
            break;
          }
        }
      }

      // If ALL query tokens matched
      if (matchedCount == queryTokens.length) {
        final multiScore = allInName
            ? 420 + (exactWordMatches * 10).clamp(0, 50)
            : 390 + (exactWordMatches * 10).clamp(0, 40);
        if (multiScore > baseScore) {
          baseScore = multiScore;
        }
      }
      // Partial match for longer queries (e.g. 2 of 3 words, or 3 of 4 words)
      else if (queryTokens.length >= 3 && matchedCount >= queryTokens.length - 1) {
        const partialScore = 280;
        if (partialScore > baseScore) {
          baseScore = partialScore;
        }
      }
    }

    if (baseScore == 0) return 0;

    // Light bonus for favorite products
    if (product.isFavorite) {
      baseScore += 35;
    }

    return baseScore;
  }

  static bool _isWordBoundary(String text, int index) {
    if (index <= 0) return true;
    final prev = text.codeUnitAt(index - 1);
    return prev == 32 /* space */ ||
        prev == 40 /* ( */ ||
        prev == 41 /* ) */ ||
        prev == 45 /* - */ ||
        prev == 47 /* / */ ||
        prev == 44 /* , */ ||
        prev == 46 /* . */;
  }

  /// Searches for products matching [query]. Returns local results first, and if
  /// [includeRemote] is true, queries Supabase public_products and Open Food Facts
  /// and merges results without duplicates.
  /// Remote products are also cached locally for offline convenience.
  Future<List<FoodProduct>> searchProducts(
    String query, {
    bool includeRemote = true,
    int remotePageSize = 25,
  }) async {
    final cleanQuery = query.trim();
    final localMatches = searchLocalProducts(cleanQuery);

    if (!includeRemote || cleanQuery.length < 2) {
      return localMatches;
    }

    try {
      // Concurrently query remote sources: Supabase public_products and Open Food Facts
      final remoteFutures = <Future<List<FoodProduct>>>[
        _searchSupabaseProducts(cleanQuery, limit: remotePageSize),
        _openFoodFactsService
            .searchProducts(cleanQuery, pageSize: remotePageSize)
            .catchError((e) {
          debugPrint('Open Food Facts search failed: $e');
          return <FoodProduct>[];
        }),
      ];

      final results = await Future.wait(remoteFutures);
      final remoteMatches = [
        ...results[0], // Supabase matches first
        ...results[1], // Open Food Facts matches
      ];

      final cached = await cacheRemoteProducts(remoteMatches);
      return {
        for (final product in searchLocalProducts(cleanQuery))
          product.id: product,
        for (final product in cached) product.id: product,
      }.values.toList();
    } catch (e) {
      // In case of network errors, degrade gracefully to local matches
      debugPrint('Remote product search failed: $e. Returning local matches.');
      return localMatches;
    }
  }

  /// Searches online catalogs (Supabase shared catalog first, then Open Food Facts).
  /// Respects [cancelToken] to abort in-flight requests when typing quickly.
  Future<List<FoodProduct>> searchRemoteProducts(
    String query, {
    int pageSize = 30,
    CancelToken? cancelToken,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.length < 2) return const [];

    try {
      final remoteFutures = <Future<List<FoodProduct>>>[
        _searchSupabaseProducts(cleanQuery, limit: pageSize),
        _openFoodFactsService
            .searchProducts(
              cleanQuery,
              pageSize: pageSize,
              cancelToken: cancelToken,
            )
            .catchError((e) {
          debugPrint('Open Food Facts search failed: $e');
          return <FoodProduct>[];
        }),
      ];

      final results = await Future.wait(remoteFutures);
      if (cancelToken?.isCancelled ?? false) return const [];

      final seenIds = <String>{};
      final seenBarcodes = <String>{};
      final merged = <FoodProduct>[];

      for (final list in results) {
        for (final product in list) {
          if (!seenIds.add(product.id)) continue;
          final barcode = product.barcode;
          if (barcode != null &&
              barcode.isNotEmpty &&
              !seenBarcodes.add(barcode)) {
            continue;
          }
          merged.add(product);
        }
      }

      return merged;
    } catch (e) {
      debugPrint('Remote product search failed: $e');
      return const [];
    }
  }

  @visibleForTesting
  static String sanitizePostgrestPattern(String value) {
    return value
        .replaceAll(RegExp(r'[,()*%_\\"]'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  Future<List<FoodProduct>> _searchSupabaseProducts(
    String query, {
    int limit = 25,
  }) async {
    try {
      final table = _supabaseService.publicProductsTable;
      if (table == null) return const [];
      final clean = query.trim();
      if (clean.isEmpty) return const [];

      final safeClean = sanitizePostgrestPattern(clean);
      final client = _supabaseService.client;
      if (client != null && safeClean.isNotEmpty) {
        try {
          final rpcResponse = await client.rpc(
            'search_public_products',
            params: {'search_query': safeClean, 'max_results': limit},
          );
          if (rpcResponse is List) {
            final rpcList = <FoodProduct>[];
            for (final row in rpcResponse) {
              final map = Map<String, dynamic>.from(row as Map);
              final product = _mapRowToFoodProduct(map);
              if (!_isPrivateOrAiProduct(product)) {
                rpcList.add(product);
              }
            }
            return rpcList;
          }
        } catch (e) {
          debugPrint('ProductRepository: RPC search fallback to filter query ($e)');
        }
      }

      final tokens = tokenizeForSearch(clean);
      final stems = tokens.map(polishStem).toList();

      final conditions = <String>[];
      if (safeClean.isNotEmpty) {
        conditions.add('name.ilike.%$safeClean%');
        conditions.add('brand.ilike.%$safeClean%');
      }
      if (RegExp(r'^\d+$').hasMatch(clean)) {
        conditions.add('barcode.eq.$clean');
      }
      for (final token in tokens.take(4)) {
        final safeToken = sanitizePostgrestPattern(token);
        if (safeToken.isEmpty) continue;
        conditions.add('name.ilike.%$safeToken%');
        conditions.add('brand.ilike.%$safeToken%');
      }
      for (final stem in stems.take(3)) {
        final safeStem = sanitizePostgrestPattern(stem);
        if (!tokens.contains(stem) && safeStem.length >= 3) {
          conditions.add('name.ilike.%$safeStem%');
        }
      }
      for (final t in tokens) {
        if (polishBrandAliases['mcdonald']?.contains(t) ?? false) {
          conditions.add('brand.ilike.%McDonald%');
        } else if (polishBrandAliases['kfc']?.contains(t) ?? false) {
          conditions.add('brand.ilike.%KFC%');
        } else if (polishBrandAliases['biedronka']?.contains(t) ?? false) {
          conditions.add('brand.ilike.%Biedronka%');
        } else if (polishBrandAliases['lidl']?.contains(t) ?? false) {
          conditions.add('brand.ilike.%Lidl%');
        } else if (polishBrandAliases['piatnica']?.contains(t) ?? false) {
          conditions.add('brand.ilike.%Piątnica%');
        }
      }

      if (conditions.isEmpty) return const [];

      final response = await table
          .select()
          .not('brand', 'ilike', 'AI %')
          .neq('brand', 'Przepis')
          .or(conditions.join(','))
          .limit(limit);

      final list = <FoodProduct>[];
      for (final row in response as List) {
        final map = row as Map<String, dynamic>;
        final product = _mapRowToFoodProduct(map);
        if (!_isPrivateOrAiProduct(product)) {
          list.add(product);
        }
      }
      return list;
    } catch (e) {
      debugPrint('ProductRepository: Supabase product search failed: $e');
      return const [];
    }
  }

  static FoodProduct _mapRowToFoodProduct(Map<String, dynamic> row) {
    return FoodProduct(
      id: row['id'] as String,
      barcode: row['barcode'] as String?,
      name: row['name'] as String,
      brand: row['brand'] as String?,
      caloriesPer100g: (row['calories_per_100g'] as num).toDouble(),
      proteinPer100g: (row['protein_per_100g'] as num).toDouble(),
      carbsPer100g: (row['carbs_per_100g'] as num).toDouble(),
      fatPer100g: (row['fat_per_100g'] as num).toDouble(),
      fiberPer100g: (row['fiber_per_100g'] as num?)?.toDouble(),
      servingSizeGrams:
          (row['serving_size_grams'] as num?)?.toDouble() ?? 100.0,
      servingName: row['serving_name'] as String?,
      isCustom: row['is_custom'] as bool? ?? false,
    );
  }

  /// Reactive stream yielding the full list of local products whenever the box changes.
  Stream<List<FoodProduct>> watchProducts() async* {
    yield getAllLocalProducts();
    yield* _box.watch().map((_) => getAllLocalProducts());
  }

  Stream<BoxEvent> get productChanges => _box.watch();

  /// Provides a [ValueListenable] for Flutter UI widgets.
  ValueListenable<Box<FoodProduct>> get productsListenable {
    return _box.listenable();
  }
}

class _ScoredProduct implements Comparable<_ScoredProduct> {
  final FoodProduct product;
  final int score;

  const _ScoredProduct(this.product, this.score);

  @override
  int compareTo(_ScoredProduct other) {
    // 1. Higher score first
    final scoreComp = other.score.compareTo(score);
    if (scoreComp != 0) return scoreComp;

    // 2. Favorite bonus tie-breaker
    if (product.isFavorite != other.product.isFavorite) {
      return product.isFavorite ? -1 : 1;
    }

    // 3. Shorter name length
    final lenComp = product.name.length.compareTo(other.product.name.length);
    if (lenComp != 0) return lenComp;

    // 4. Alphabetical tie-breaker
    return product.name.compareTo(other.product.name);
  }
}

class _IndexedProduct {
  final FoodProduct product;
  final String nameNorm;
  final String? brandNorm;
  final String barcode;
  final List<String> nameTokens;
  final List<String> nameStems;
  final List<String> brandTokens;
  final List<String> brandStems;

  const _IndexedProduct({
    required this.product,
    required this.nameNorm,
    required this.brandNorm,
    required this.barcode,
    required this.nameTokens,
    required this.nameStems,
    required this.brandTokens,
    required this.brandStems,
  });
}
