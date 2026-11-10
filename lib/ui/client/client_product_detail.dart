import '../shared/store_logo.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../data/models/category_attributes.dart';
import '../../data/models/product_model.dart';
import '../../data/models/store_model.dart';
import '../../data/models/batch_model.dart';
import '../../data/models/cart_item_model.dart';
import '../../core/feature_flags.dart';
import '../../data/services/client_service.dart';
import '../../theme/qoima_design.dart';
import '../admin/products/country_chips.dart' show countryLabel;
import '../shared/favorite_fly_animation.dart';
import '../shared/photo_gallery_viewer.dart';
import 'ai/complete_look_section.dart';
import 'ai/try_on_button.dart';
import 'client_shell.dart';
import 'gift/gift_create_sheet.dart';
import 'registry/add_to_registry_sheet.dart';
import 'related_products_section.dart';
import 'report_sheet.dart';
import 'size_guide_sheet.dart';
import 'returnability_badge.dart';
import 'reviews_section.dart';
import 'questions_section.dart';
import 'store_public_screen.dart';

import '../../core/lang.dart';

class ClientProductDetail extends StatefulWidget {
  final ProductModel product;
  final StoreModel store;
  // Все цветовые варианты группы (для переключателя цвета). По умолчанию — сам товар.
  final List<ProductModel> allVariants;
  // Дүкен парақшасынан ашылды ма — дүкен карточкасын басқанда жаңа экран
  // орнына артқа ораламыз (шексіз стек болмауы үшін).
  final bool openedFromStore;
  // Дүкен иесінің «клиент көзімен» алдын ала қарауы: сатып алу/таңдаулы/шағым
  // әрекеттері жасырылады (иесі өз тауарын сатып ала алмайды).
  final bool previewMode;
  const ClientProductDetail({
    super.key,
    required this.product,
    required this.store,
    this.allVariants = const [],
    this.openedFromStore = false,
    this.previewMode = false,
  });

  @override
  State<ClientProductDetail> createState() => _ClientProductDetailState();
}

class _ClientProductDetailState extends State<ClientProductDetail> {
  final _service = ClientService();

  // Цветовые варианты + текущий выбранный.
  late final List<ProductModel> _variants =
      widget.allVariants.isEmpty ? [widget.product] : widget.allVariants;
  late int _variantIndex = () {
    final i = _variants.indexWhere((v) => v.id == widget.product.id);
    return i < 0 ? 0 : i;
  }();
  ProductModel get _currentProduct => _variants[_variantIndex];

  List<BatchModel> _batches = [];
  Map<String, String> _warehouseAddress = {};
  bool _loading = true;
  String? _selectedSize;
  int _pageIndex = 0;
  final _pageCtrl = PageController();
  Set<String> _favIds = {};
  bool _togglingFav = false;
  StreamSubscription<List<String>>? _favSub;
  // Таңдаулыға қосу батырмасының орны — профильге ұшу анимациясының
  // бастау нүктесі.
  final GlobalKey _favKey = GlobalKey();

  bool get _isFavorite => _favIds.contains(_currentProduct.id);

  // Тек қолжетімді размерлер — «В корзину» батырмасы мен _totalAvail үшін.
  Map<String, int> get _available {
    final map = <String, int>{};
    for (final b in _batches) {
      b.availableSizes.forEach((size, avail) {
        map[size] = (map[size] ?? 0) + avail;
      });
    }
    return map;
  }

  // Барлық анықталған размерлер (0-дылар сызылған күйде UI-да көрсетіледі).
  Map<String, int> get _allSizes {
    final map = <String, int>{};
    for (final b in _batches) {
      for (final size in b.sizesQuantity.keys) {
        map[size] = (map[size] ?? 0) + b.availableForSize(size);
      }
    }
    return map;
  }

  BatchModel? get _priceBatch {
    final sized = _batchForSize;
    if (sized != null) return sized;
    return _batches.isNotEmpty ? _batches.first : null;
  }

  // Базовая (зачёркнутая) цена и итоговая цена со скидкой товара
  double get _basePrice => _priceBatch?.sellingPrice ?? 0.0;
  double get _price => _priceBatch != null ? effectivePrice(_priceBatch!) : 0.0;
  bool get _hasDiscount =>
      _priceBatch != null && hasActiveDiscount(_priceBatch!);
  int get _discountPct =>
      _priceBatch != null ? discountBadgePercent(_priceBatch!) : 0;

  BatchModel? get _batchForSize {
    for (final b in _batches) {
      if (b.availableForSize(_selectedSize ?? '') > 0) return b;
    }
    return null;
  }

  String get _batchId => _batchForSize?.id ?? '';
  String get _warehouseId => _batchForSize?.warehouseId ?? '';
  String get _pickupAddress => _batchForSize != null
      ? (_warehouseAddress[_batchForSize!.warehouseId] ?? '')
      : '';

  @override
  void initState() {
    super.initState();
    _loadBatches();
    _favSub = _service.watchFavoriteIds().listen((ids) {
      if (mounted) setState(() => _favIds = ids.toSet());
    });
    _service.incrementProductView(_currentProduct.id);
  }

  @override
  void dispose() {
    _favSub?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  /// Нұсқа чипінің жазуы: түс + айырмашылық белгісі («Ақ · қара табан»).
  String _variantChipLabel(ProductModel v, int i) {
    final parts = <String>[
      if (v.color.isNotEmpty) trValue(v.color),
      if (v.variantNote.trim().isNotEmpty) v.variantNote.trim(),
    ];
    if (parts.isEmpty) return tr('Вариант ${i + 1}', 'Нұсқа ${i + 1}');
    return parts.join(' · ');
  }

  /// Переключение цветового варианта: меняем товар и перезагружаем батчи.
  void _onSelectVariant(int i) {
    if (i == _variantIndex) return;
    setState(() {
      _variantIndex = i;
      _selectedSize = null;
      _pageIndex = 0;
      _batches = [];
      _warehouseAddress = {};
      _loading = true;
    });
    if (_pageCtrl.hasClients) _pageCtrl.jumpToPage(0);
    _loadBatches();
  }

  /// Суретті толық экранда ашады (зум). Жабылғанда галерея сол бетке ауысады.
  Future<void> _openGallery(List<String> images, int index) async {
    final last = await openPhotoGallery(
      context,
      images: images,
      initialIndex: index,
      heroTagPrefix: 'pd_${_currentProduct.id}_',
    );
    if (last != null && last != _pageIndex && _pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(last);
    }
  }

  /// «Ұқсас тауарлар» блогынан таңдалған тауарға ауысу. Жаңа экран ашпаймыз
  /// (стек шексіз өспеуі үшін — түс нұсқасын ауыстырумен бірдей идиома):
  /// ағымдағы экранның өзін сол тауарға ауыстырамыз.
  void _openRelated(ProductModel p) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ClientProductDetail(
          product: p,
          store: widget.store,
          openedFromStore: widget.openedFromStore,
        ),
      ),
    );
  }

  Future<void> _toggleFavorite() async {
    if (_togglingFav) return;
    final p = _currentProduct;
    final adding = !_isFavorite;
    HapticFeedback.lightImpact();
    // Оптимистикалық жаңарту — желі/realtime күтпей бірден иконка ауысады;
    // қате болса төменде қайта артқа қайтарамыз.
    setState(() {
      _togglingFav = true;
      if (adding) {
        _favIds = {..._favIds, p.id};
      } else {
        _favIds = {..._favIds}..remove(p.id);
      }
    });
    try {
      if (!adding) {
        await _service.removeFavorite(p.id);
      } else {
        final price = _batches.isNotEmpty ? _batches.first.sellingPrice : 0.0;
        final img = p.images.isNotEmpty ? p.images.first : '';
        await _service.addFavorite(
          productId: p.id,
          productName: p.name,
          imageUrl: img,
          adminUid: widget.store.adminUid,
          storeName: widget.store.storeName,
          price: price,
        );
        // Тек ҚОСҚАНДА ұшады — өшіргенде емес.
        if (mounted) {
          flyToFavorites(context, _favKey, imageUrl: img);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (adding) {
            _favIds = {..._favIds}..remove(p.id);
          } else {
            _favIds = {..._favIds, p.id};
          }
        });
      }
    } finally {
      if (mounted) setState(() => _togglingFav = false);
    }
  }

  Future<void> _loadBatches() async {
    try {
      // Detail-де барлық batch-тарды жүктейміз (OOS да) — пайдаланушы
      // қандай размерлер бар екенін, қайсысы бітіп кеткенін көру үшін.
      final batches = await _service.getProductBatches(
        widget.store.adminUid,
        _currentProduct.id,
        widget.store.visibleWarehouseIds,
        onlyAvailable: false,
      );

      // Батч-тарды бірінші орнатамыз — размерлер бірден көрінеді.
      // Мекенжай жүктеуі guest үшін permission-denied бере алады (warehouses
      // тек авторизацияланған үшін), сол себепті try-catch-пен жеке жасаймыз.
      if (mounted) {
        setState(() {
          _batches = batches;
          _loading = false;
        });
      }

      // Мекенжайларды жеке жүктейміз — сәтсіз болса да размерлерге әсер жоқ.
      final ids = batches.map((b) => b.warehouseId).toSet();
      final Map<String, String> addresses = {};
      for (final id in ids) {
        if (id.isEmpty) continue;
        try {
          final wh = await _service.getWarehouseById(widget.store.adminUid, id);
          if (wh != null && (wh.address ?? '').isNotEmpty) {
            addresses[id] = wh.address!;
          }
        } catch (_) {}
      }
      if (addresses.isNotEmpty && mounted) {
        setState(() => _warehouseAddress = addresses);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  CartItemModel? _buildCartItem() {
    if (_selectedSize == null) return null;
    final p = _currentProduct;
    return CartItemModel(
      productId: p.id,
      productName: p.name,
      batchId: _batchId,
      size: _selectedSize!,
      qty: 1,
      price: _price,
      originalPrice: _hasDiscount ? _basePrice : 0,
      adminUid: widget.store.adminUid,
      storeName: widget.store.storeName,
      imageUrl: p.images.isNotEmpty ? p.images.first : '',
      // Сатушы қоймадан ДӘЛ осы тауарды табуы үшін (снапшот).
      brand: p.brand,
      type: p.type,
      color: p.color,
      variantNote: p.variantNote,
      articul: p.articul,
      warehouseId: _warehouseId,
      warehouseAddress: _pickupAddress,
      nonReturnable: _currentProduct.nonReturnable,
    );
  }

  void _addToCart() {
    if (_selectedSize == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('Выберите размер', 'Өлшемді таңдаңыз')),
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    context.read<CartProvider>().addItem(_buildCartItem()!);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(tr('${_currentProduct.name} добавлен в корзину',
          '${_currentProduct.name} себетке қосылды')),
      backgroundColor: cGreenFill,
      behavior: SnackBarBehavior.floating,
    ));
    Navigator.pop(context);
  }

  /// Дүкен парақшасын ашу. Дүкеннен келген болсақ — жай артқа ораламыз.
  /// Дүкен ішінен «Купить сейчас» болса (true) — сигналды әрі қарай жеткіземіз.
  Future<void> _openStore() async {
    if (widget.openedFromStore) {
      Navigator.pop(context);
      return;
    }
    final buyNow = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => StorePublicScreen(store: widget.store)),
    );
    if (buyNow == true && mounted) Navigator.pop(context, true);
  }

  /// Тауарға шағымдану (кез келген қолданушы; guest — логинге бағытталады).
  void _reportProduct() => showReportSheet(
        context,
        targetType: 'product',
        targetId: _currentProduct.id,
        targetName: _currentProduct.name,
        adminUid: widget.store.adminUid,
        storeName: widget.store.storeName,
      );

  void _buyNow() {
    if (_selectedSize == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('Выберите размер', 'Өлшемді таңдаңыз')),
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    context.read<CartProvider>().addItem(_buildCartItem()!);
    // true-ны сигнал ретінде жіберіп, шақырушы cart-табқа ауысады
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final images = _currentProduct.images;
    final allSizes = _allSizes; // барлық размерлер (0-дылар сызылған)
    final avail = _available; // тек қолжетімді (корзина/батырма үшін)

    return Scaffold(
      backgroundColor: cBg,
      body: _loading
          ? Center(child: CircularProgressIndicator(color: cGreen))
          : Stack(children: [
              // ── Бәрі бірге скролл болады (сурет + сипаттама) ──────────
              SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Hero image — контентпен бірге скролл. Жоғарғы бос орын
                    // статус-бар мен артқа/таңдаулы батырмаларға арналған
                    // (сурет олардың астына кірмейді). Суреттер 1:1 кесіліп
                    // жүктеледі, сондықтан contain — ештеңе кесілмейді.
                    // Басқанда толық экран + зум ашылады.
                    Container(
                      color: cSurface,
                      padding: EdgeInsets.only(
                          top: MediaQuery.paddingOf(context).top + 64),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: images.isNotEmpty
                            ? Stack(children: [
                                PageView.builder(
                                  controller: _pageCtrl,
                                  itemCount: images.length,
                                  onPageChanged: (i) =>
                                      setState(() => _pageIndex = i),
                                  itemBuilder: (_, i) => GestureDetector(
                                    onTap: () => _openGallery(images, i),
                                    child: Hero(
                                      tag: 'pd_${_currentProduct.id}_$i',
                                      child: Image.network(images[i],
                                          fit: BoxFit.contain,
                                          width: double.infinity,
                                          height: double.infinity,
                                          errorBuilder: (_, __, ___) =>
                                              _shoePlaceholder()),
                                    ),
                                  ),
                                ),
                                // Зумға болатынын көрсететін белгі.
                                Positioned(
                                  right: 12,
                                  bottom: 10,
                                  child: IgnorePointer(
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: cSurface
                                            .withValues(alpha: 0.92),
                                        shape: BoxShape.circle,
                                        boxShadow: kShadowXs,
                                      ),
                                      child: Icon(
                                          Icons.zoom_out_map_rounded,
                                          size: 17,
                                          color: cInk2),
                                    ),
                                  ),
                                ),
                                if (images.length > 1)
                                  Positioned(
                                    bottom: 12,
                                    left: 0,
                                    right: 0,
                                    child: IgnorePointer(
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: List.generate(
                                            images.length,
                                            (i) => AnimatedContainer(
                                                  duration: const Duration(
                                                      milliseconds: 200),
                                                  width:
                                                      i == _pageIndex ? 20 : 7,
                                                  height: 7,
                                                  margin: const EdgeInsets
                                                      .symmetric(horizontal: 2),
                                                  decoration: BoxDecoration(
                                                    color: i == _pageIndex
                                                        ? cGreen
                                                        : cInk.withValues(
                                                            alpha: 0.18),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            4),
                                                  ),
                                                )),
                                      ),
                                    ),
                                  ),
                              ])
                            : _shoePlaceholder(),
                      ),
                    ),

                    // ── Details ───────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Name
                          Text(_currentProduct.name,
                              style: manrope(22, FontWeight.w800,
                                  color: cInk, letterSpacing: -0.4)),
                          if (_currentProduct.type.isNotEmpty)
                            Text(_currentProduct.type,
                                style: manrope(13.5, FontWeight.w500,
                                    color: cInk3)),
                          if (_currentProduct.ratingCount > 0) ...[
                            const SizedBox(height: 6),
                            Row(children: [
                              RatingStars(
                                  rating: _currentProduct.ratingAvg, size: 15),
                              const SizedBox(width: 6),
                              Text(
                                '${_currentProduct.ratingAvg.toStringAsFixed(1)} · ${_currentProduct.ratingCount} ${tr('отзывов', 'пікір')}',
                                style: manrope(12.5, FontWeight.w600,
                                    color: cInk3),
                              ),
                            ]),
                          ],
                          const SizedBox(height: 10),

                          // Price (со скидкой товара — зачёркнутая старая + новая + бейдж)
                          if (_price > 0)
                            Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(money(_price),
                                      style: manrope(28, FontWeight.w800,
                                          color: _hasDiscount ? cRed : cInk)),
                                  if (_hasDiscount) ...[
                                    const SizedBox(width: 10),
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 5),
                                      child: Text(money(_basePrice),
                                          style: manrope(16, FontWeight.w600,
                                                  color: cInk3)
                                              .copyWith(
                                                  decoration: TextDecoration
                                                      .lineThrough)),
                                    ),
                                    const SizedBox(width: 8),
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: cRed,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text('−$_discountPct%',
                                            style: manrope(
                                                12.5, FontWeight.w800,
                                                color: Colors.white)),
                                      ),
                                    ),
                                  ],
                                ]),

                          const SizedBox(height: 16),

                          // ── Нұсқалар (түс + айырмашылық белгісі) ─────────
                          if (_variants.length > 1) ...[
                            QSecLabel(
                                _variants.any((v) => v.variantNote.isNotEmpty) ||
                                        _variants.every((v) => v.color.isEmpty)
                                    ? tr('Варианты', 'Нұсқалары')
                                    : tr('Цвет', 'Түсі')),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: List.generate(_variants.length, (i) {
                                final v = _variants[i];
                                final selected = i == _variantIndex;
                                final dot =
                                    v.effectiveColor ?? const Color(0xFFBDBDBD);
                                return GestureDetector(
                                  onTap: () => _onSelectVariant(i),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 11, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: selected ? cGreenTint : cSurface,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color: selected ? cGreen : cLine,
                                          width: 1.5),
                                    ),
                                    child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          // Түссіз нұсқада боз нүкте мағынасыз.
                                          if (v.color.isNotEmpty) ...[
                                            Container(
                                              width: 16,
                                              height: 16,
                                              decoration: BoxDecoration(
                                                color: dot,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                    color:
                                                        const Color(0xFFE0E0E0),
                                                    width: 1),
                                              ),
                                            ),
                                            const SizedBox(width: 7),
                                          ],
                                          Text(_variantChipLabel(v, i),
                                              style: manrope(
                                                  13, FontWeight.w700,
                                                  color: selected
                                                      ? cGreenDeep
                                                      : cInk)),
                                        ]),
                                  ),
                                );
                              }),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Sizes — барлық анықталған размерлер; қолжетімді
                          // емес болса үсті сызылған күйде көрінеді.
                          if (allSizes.isNotEmpty) ...[
                            QSecLabel(tr('Размер', 'Өлшем')),
                            Wrap(
                              spacing: 9,
                              runSpacing: 9,
                              children: (allSizes.entries.toList()
                                    ..sort((a, b) =>
                                        (double.tryParse(a.key) ?? 0).compareTo(
                                            double.tryParse(b.key) ?? 0)))
                                  .map((e) {
                                final isAvailable = e.value > 0;
                                final selected = _selectedSize == e.key;
                                return GestureDetector(
                                  onTap: isAvailable
                                      ? () =>
                                          setState(() => _selectedSize = e.key)
                                      : null,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    width: 56,
                                    height: 50,
                                    decoration: BoxDecoration(
                                      color: !isAvailable
                                          ? cLine2
                                          : selected
                                              ? cGreenTint
                                              : cSurface,
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: selected ? cGreen : cLine,
                                        width: 1.5,
                                      ),
                                      boxShadow: selected
                                          ? [
                                              BoxShadow(
                                                  color: cGreenTint,
                                                  blurRadius: 0,
                                                  spreadRadius: 3)
                                            ]
                                          : null,
                                    ),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Opacity(
                                          opacity: isAvailable ? 1.0 : 0.38,
                                          child: Text(e.key,
                                              style: manrope(
                                                  15.5, FontWeight.w800,
                                                  color: cInk)),
                                        ),
                                        if (!isAvailable)
                                          Positioned.fill(
                                            child: CustomPaint(
                                                painter: _StrikePainter()),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            // Өлшем кестесі + «сізге 42 сәйкес келеді» (өлшем
                            // сәйкес келмеуінен болатын қайтаруды азайтады).
                            SizeGuideHint(
                              categoryKey:
                                  _currentProduct.effectiveCategoryKey,
                              sizes: allSizes,
                              onPick: (size) =>
                                  setState(() => _selectedSize = size),
                            ),
                          ],

                          // ── Қайтаруға бола ма (сатып алмас бұрын көрінеді) ─
                          ReturnabilityBadge(
                              product: _currentProduct, store: widget.store),

                          // ── AI: онлайн киіп көру (жарамды киімде ғана) ───
                          if (!widget.previewMode)
                            TryOnButton(
                              key: ValueKey('tryon_${_currentProduct.id}'),
                              product: _currentProduct,
                              store: widget.store,
                            ),

                          // ── Описание (маркетплейс-стиль, жайылмалы) ─────
                          // Қосымша тіліне сай (kk/ru), бос болса екінші тілге түседі.
                          // Тіл ауысқанда MaterialApp key-мен қайта құрылады, сондықтан
                          // бетті қайта ашпай-ақ жаңа тіл көрінеді.
                          if (_currentProduct.hasDescription)
                            _DescriptionSection(
                                text: _currentProduct.localizedDescription),

                          // ── Характеристики ──────────────────────────────
                          ProductSpecSection(product: _currentProduct),

                          const SizedBox(height: 16),

                          // Store card — дүкен парақшасына өтеді (тек осы дүкен
                          // тауарлары). Дүкеннен ашылған болсақ — артқа оралады.
                          GestureDetector(
                            onTap: _openStore,
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: cGreenTint,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              // Логотип + атауы + мекенжайы, оң жақта ӘРҚАШАН
                              // «Дүкенге» түймесі (бұрын мекенжай болса бұл
                              // жазу мекенжаймен ауыстырылып, жоғалатын).
                              child: Row(children: [
                                StoreLogo(
                                  name: widget.store.storeName,
                                  logoUrl: widget.store.logoUrl,
                                  size: 40,
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(widget.store.storeName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: manrope(
                                                13.5, FontWeight.w700,
                                                color: cGreenDeep)),
                                        if (widget.store.address.isNotEmpty)
                                          Text(widget.store.address,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: manrope(
                                                  12, FontWeight.w500,
                                                  color: cInk2)),
                                      ]),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: cCta,
                                    borderRadius: BorderRadius.circular(kR12),
                                  ),
                                  child: Text(tr('В магазин', 'Дүкенге'),
                                      style: manrope(12.5, FontWeight.w700,
                                          color: Colors.white)),
                                ),
                              ]),
                            ),
                          ),

                          // ── Отзывы (тек сатып алғандар жазады) ──────────
                          // Key: түс нұсқасы ауысқанда секция қайта жүктеледі.
                          ReviewsSection(
                            key: ValueKey('reviews_${_currentProduct.id}'),
                            product: _currentProduct,
                            store: widget.store,
                          ),

                          // ── Вопросы и ответы (сатып алу міндетті емес) ──
                          if (!widget.previewMode)
                            QuestionsSection(
                              key: ValueKey('questions_${_currentProduct.id}'),
                              product: _currentProduct,
                              store: widget.store,
                            ),

                          // ── AI-стилист: басқа дүкендерден толық образ ────
                          if (!widget.previewMode)
                            CompleteLookSection(
                              key: ValueKey('look_${_currentProduct.id}'),
                              product: _currentProduct,
                              store: widget.store,
                            ),

                          // ── Ұқсас тауарлар (сол дүкеннен) ───────────────
                          if (!widget.previewMode)
                            RelatedProductsSection(
                              key: ValueKey('related_${_currentProduct.id}'),
                              product: _currentProduct,
                              store: widget.store,
                              excludeIds: _variants.map((v) => v.id).toSet(),
                              onTap: _openRelated,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // ── Бекітілген артқа/таңдаулы батырмалар (скроллда қозғалмайды)
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _RoundBtn(
                          icon: Icons.chevron_left_rounded,
                          onTap: () => Navigator.pop(context),
                        ),
                        if (widget.previewMode)
                          const SizedBox.shrink()
                        else
                          Row(children: [
                            // Шағымдану (App Store 1.2 — UGC report)
                            _RoundBtn(
                              icon: Icons.flag_outlined,
                              iconColor: cInk2,
                              onTap: _reportProduct,
                            ),
                            const SizedBox(width: 8),
                            _RoundBtn(
                              key: _favKey,
                              icon: _isFavorite
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              iconColor: cRed,
                              onTap: _toggleFavorite,
                            ),
                            // Тілек тізіміне қосу (суперадмин өшірсе жасырылады)
                            ListenableBuilder(
                              listenable: FeatureFlags.instance,
                              builder: (_, __) => FeatureFlags.instance
                                      .isOn(FeatureFlags.giftRegistry)
                                  ? Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: _RoundBtn(
                                        icon: Icons.card_giftcard_rounded,
                                        iconColor: cGreen,
                                        onTap: () => showAddToRegistrySheet(
                                            context,
                                            product: _currentProduct,
                                            store: widget.store,
                                            size: _selectedSize),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ]),
                      ]),
                ),
              ),
            ]),
      bottomNavigationBar: (avail.isEmpty || widget.previewMode)
          ? null
          // Түс SafeArea-ның СЫРТЫНДА: жүйелік навбардың астына дейін жетеді
          // (бұрын төменгі шетте ескі фон жолағы көрінетін). Бұрыштары тік —
          // дөңгелек бұрыштың артынан экран фоны көрінбеуі үшін.
          : Container(
              decoration: BoxDecoration(
                color: QTheme.isV2 ? cPanel : cSurface,
                border: QTheme.isV2
                    ? null
                    : Border(top: BorderSide(color: cLine)),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 18,
                      offset: const Offset(0, -6)),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Row(children: [
                  // Cart icon button
                  GestureDetector(
                    onTap: _addToCart,
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: QTheme.isV2
                            ? Colors.white.withValues(alpha: 0.12)
                            : cGreenTint,
                        borderRadius: BorderRadius.circular(kR16),
                        border: Border.all(
                            color: QTheme.isV2
                                ? Colors.white.withValues(alpha: 0.2)
                                : cGreenTint2),
                      ),
                      child: Icon(Icons.shopping_cart_outlined,
                          color: QTheme.isV2
                              ? const Color(0xFF7FE0B0)
                              : cGreenDeep,
                          size: 22),
                    ),
                  ),
                  // Сыйлау — өлшем таңдалмаса да жұмыс істейді (алушы өзі
                  // таңдайды); суперадмин өшірсе жасырылады.
                  ListenableBuilder(
                    listenable: FeatureFlags.instance,
                    builder: (_, __) =>
                        FeatureFlags.instance.isOn(FeatureFlags.giftLinks)
                            ? Padding(
                                padding: const EdgeInsets.only(left: 9),
                                child: GestureDetector(
                                  onTap: () => showGiftSheet(context,
                                      product: _currentProduct,
                                      store: widget.store),
                                  child: Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      color: cAmberTint,
                                      borderRadius: BorderRadius.circular(kR16),
                                      border: Border.all(
                                          color: const Color(0xFFF8E3B8)),
                                    ),
                                    child: Icon(
                                        Icons.card_giftcard_rounded,
                                        color: cAmberInk,
                                        size: 22),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                  ),
                  const SizedBox(width: 11),
                  // Buy button
                  Expanded(
                    child: QPrimaryButton(
                      label: _price > 0
                          ? tr('Купить · ${money(_price)}',
                              'Сатып алу · ${money(_price)}')
                          : tr('В корзину', 'Себетке'),
                      onPressed: _buyNow,
                      height: 52,
                    ),
                  ),
                ]),
              ),
              ),
            ),
    );
  }

  Widget _shoePlaceholder() => Container(
        height: 180,
        margin: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [cGreenTint, Color(0xFFCCF0DF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(kR20),
        ),
        child: const Center(
          child: Icon(Icons.inventory_2_outlined,
              size: 64, color: Color(0x380B1512)),
        ),
      );
}

class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final VoidCallback onTap;
  const _RoundBtn(
      {super.key,
      required this.icon,
      this.iconColor,
      required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: cSurface.withValues(alpha: 0.92),
            shape: BoxShape.circle,
            boxShadow: kShadowXs,
          ),
          child: Icon(icon, color: iconColor ?? cInk, size: 20),
        ),
      );
}

// ── Spec row data ─────────────────────────────────────────────────────────────
class _SpecRow {
  final String label;
  final String value;
  final bool copyable;
  const _SpecRow(this.label, this.value, {this.copyable = false});
}

// ── Описание секциясы (ұзын мәтін жиналып тұрады — «Читать далее») ───────────
class _DescriptionSection extends StatefulWidget {
  final String text;
  const _DescriptionSection({required this.text});

  @override
  State<_DescriptionSection> createState() => _DescriptionSectionState();
}

class _DescriptionSectionState extends State<_DescriptionSection> {
  static const int _collapsedLines = 5;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style =
        manrope(13.5, FontWeight.w500, color: cInk2).copyWith(height: 1.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        QSecLabel(tr('Описание', 'Сипаттама')),
        LayoutBuilder(builder: (ctx, constraints) {
          // Мәтін 5 жолдан асатынын өлшеп, «Читать далее» керек пе — соны
          // анықтаймыз (қысқа сипаттамаға артық батырма көрсетпейміз).
          final painter = TextPainter(
            text: TextSpan(text: widget.text, style: style),
            maxLines: _collapsedLines,
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: constraints.maxWidth);
          final needsToggle = painter.didExceedMaxLines;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.topCenter,
                child: Text(
                  widget.text,
                  style: style,
                  maxLines: _expanded ? null : _collapsedLines,
                  overflow:
                      _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                ),
              ),
              if (needsToggle)
                GestureDetector(
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(
                          _expanded
                              ? tr('Свернуть', 'Жасыру')
                              : tr('Читать далее', 'Толығырақ оқу'),
                          style: manrope(13.5, FontWeight.w700,
                              color: cGreenDeep)),
                      Icon(
                          _expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: cGreenDeep),
                    ]),
                  ),
                ),
            ],
          );
        }),
      ],
    );
  }
}

// ── Характеристики секциясы ───────────────────────────────────────────────────
/// Тауардың сипаттамалар блогы (клиент беті). Ортақ жолдардан кейін
/// категория сипаттамалары (0085) схема ретімен келеді; олар жоқ ескі
/// тауарда ештеңе қосылмайды.
class ProductSpecSection extends StatelessWidget {
  final ProductModel product;
  const ProductSpecSection({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    final rows = <_SpecRow>[
      if (product.category.isNotEmpty)
        _SpecRow(tr('Для кого', 'Кімге'), trValue(product.category)),
      if (product.material.isNotEmpty)
        _SpecRow('Материал', trValue(product.material)),
      if (product.brand.isNotEmpty) _SpecRow('Бренд', product.brand),
      if (product.color.isNotEmpty)
        _SpecRow(tr('Цвет', 'Түсі'), trValue(product.color)),
      if (product.variantNote.trim().isNotEmpty)
        _SpecRow(tr('Особенность', 'Ерекшелігі'), product.variantNote.trim()),
      if (product.type.isNotEmpty)
        _SpecRow(tr('Тип', 'Түрі'), trValue(product.type)),
      if (product.seasonList.isNotEmpty)
        _SpecRow(tr('Сезон', 'Маусым'), product.seasonLabel),
      if (product.country.isNotEmpty)
        // Ел орысша сақталады — негізгі елдер ағымдағы тілде көрінеді.
        _SpecRow(tr('Страна', 'Өндірілген ел'), countryLabel(product.country)),
      // Категория сипаттамалары: тек толтырылғандары, схема ретімен.
      // Артикул (ID) әрқашан ең соңында қалады.
      for (final a in displayAttributes(
          product.effectiveCategoryKey, product.attributes))
        _SpecRow(a.label, a.value),
      if (product.articul.isNotEmpty)
        _SpecRow('Артикул', product.articul, copyable: true),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        QSecLabel(tr('Характеристики', 'Сипаттамалар')),
        QCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              for (int i = 0; i < rows.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 96,
                      child: Text(rows[i].label,
                          style: manrope(13, FontWeight.w500, color: cInk3)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(rows[i].value,
                          style: manrope(13.5, FontWeight.w700, color: cInk)),
                    ),
                    if (rows[i].copyable)
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: rows[i].value));
                          HapticFeedback.selectionClick();
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(
                                tr('Артикул скопирован', 'Артикул көшірілді')),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: cGreenFill,
                          ));
                        },
                        child: Padding(
                          padding: EdgeInsets.only(left: 6),
                          child:
                              Icon(Icons.copy_rounded, size: 16, color: cInk3),
                        ),
                      ),
                  ]),
                ),
                if (i < rows.length - 1) Container(height: 1, color: cLine),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StrikePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, 0),
      Paint()
        ..color = cInk3.withValues(alpha: 0.5)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
