import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/error_text.dart';
import '../../../core/lang.dart';
import '../../../data/services/import_parser.dart' show kImportOneSize;
import '../../../data/services/integration_service.dart';
import '../../../theme/qoima_design.dart';
import '../../shared/barcode_scanner_screen.dart';

/// Тауар карточкасындағы «Штрих-кодтар» жолы (0091 product_barcodes).
///
/// Кодты камерамен сканерлеп не қолмен теріп тауарға (не нақты размерге)
/// байлайды — кейін кассада сканерлегенде тауар бірден табылады, ал 1С-пен
/// алмасуда сәйкестік кілті болады.
///
/// 0091 миграциясы әлі қолданылмаған БД-да жол мүлде көрінбейді (қате
/// шығармайды).
class ProductBarcodesTile extends StatefulWidget {
  final String productId;

  /// Тауардың размерлері (партиялардан). «Один размер» ғана болса — размер
  /// таңдау көрсетілмейді.
  final List<String> sizes;

  const ProductBarcodesTile(
      {super.key, required this.productId, required this.sizes});

  @override
  State<ProductBarcodesTile> createState() => _ProductBarcodesTileState();
}

class _ProductBarcodesTileState extends State<ProductBarcodesTile> {
  final _service = IntegrationService();
  List<ProductBarcode>? _codes;
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final codes = await _service.barcodesOf(widget.productId);
      if (mounted) setState(() => _codes = codes);
    } catch (_) {
      if (mounted) setState(() => _unavailable = true);
    }
  }

  Future<void> _open() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _BarcodesSheet(
        service: _service,
        productId: widget.productId,
        sizes: widget.sizes,
        initial: _codes ?? const [],
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final codes = _codes;
    if (_unavailable || codes == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: _open,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: cSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cLine),
          ),
          child: Row(children: [
            Icon(Icons.qr_code_2_rounded, color: cGreen, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(tr('Штрихкоды', 'Штрих-кодтар'),
                  style: manrope(13.5, FontWeight.w700, color: cInk)),
            ),
            Text(
                codes.isEmpty
                    ? tr('не заданы', 'қойылмаған')
                    : codes.length == 1
                        ? codes.first.barcode
                        : '${codes.length}',
                style: manrope(12.5, FontWeight.w600,
                    color: codes.isEmpty ? cInk3 : cInk2)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: cInk3, size: 20),
          ]),
        ),
      ),
    );
  }
}

/// Размер кілтінің көрсетілімі: '' → «бүкіл тауар».
String barcodeSizeLabel(String size) => size.isEmpty
    ? tr('Весь товар', 'Бүкіл тауар')
    : size == kImportOneSize
        ? tr('Один размер', 'Бір өлшем')
        : size;

class _BarcodesSheet extends StatefulWidget {
  final IntegrationService service;
  final String productId;
  final List<String> sizes;
  final List<ProductBarcode> initial;

  const _BarcodesSheet({
    required this.service,
    required this.productId,
    required this.sizes,
    required this.initial,
  });

  @override
  State<_BarcodesSheet> createState() => _BarcodesSheetState();
}

class _BarcodesSheetState extends State<_BarcodesSheet> {
  late List<ProductBarcode> _codes = widget.initial;
  String _size = '';
  bool _busy = false;
  String? _error;

  /// Размер таңдау тек нақты размерлері бар тауарға керек.
  List<String> get _realSizes =>
      widget.sizes.where((s) => s.isNotEmpty && s != kImportOneSize).toList();

  Future<void> _reload() async {
    final codes = await widget.service.barcodesOf(widget.productId);
    if (mounted) setState(() => _codes = codes);
  }

  Future<void> _add() async {
    if (_busy) return;
    final code = await scanBarcode(context,
        title: _size.isEmpty
            ? null
            : tr('Код размера $_size', '$_size өлшемінің коды'));
    if (code == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service
          .attachBarcode(productId: widget.productId, barcode: code, size: _size);
      HapticFeedback.selectionClick();
      await _reload();
    } on BarcodeTakenException {
      setState(() => _error = tr(
          'Код $code уже привязан к другому товару. Сначала удалите его там.',
          '$code коды басқа тауарға байланған. Алдымен оны сол жерден өшіріңіз.'));
    } on BarcodeFormatException {
      setState(() => _error = tr(
          'Код должен состоять из 3–64 букв и цифр.',
          'Код 3–64 әріп пен цифрдан тұруы керек.'));
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(ProductBarcode code) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.detachBarcode(code.barcode);
      await _reload();
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sizes = _realSizes;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            18, 14, 18, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                        color: cLine, borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 14),
              Text(tr('Штрихкоды товара', 'Тауардың штрих-кодтары'),
                  style: manrope(16, FontWeight.w800, color: cInk)),
              const SizedBox(height: 4),
              Text(
                  tr('Отсканируйте код с бирки — на кассе товар будет находиться одним сканированием.',
                      'Биркадағы кодты сканерлеңіз — кассада тауар бір сканерлеумен табылады.'),
                  style: manrope(12, FontWeight.w500, color: cInk3, height: 1.4)),
              const SizedBox(height: 12),
              if (_codes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(tr('Кодов пока нет', 'Әзірге код жоқ'),
                      style: manrope(13, FontWeight.w600, color: cInk3)),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView(shrinkWrap: true, children: [
                    for (final c in _codes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(children: [
                          Expanded(
                            child: Text(c.barcode,
                                style: const TextStyle(
                                    fontFamily: 'monospace', fontSize: 13.5)),
                          ),
                          QPill(barcodeSizeLabel(c.size),
                              tone: c.size.isEmpty ? 'gray' : 'blue'),
                          IconButton(
                            tooltip: tr('Удалить код', 'Кодты өшіру'),
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.delete_outline_rounded,
                                color: cRed, size: 20),
                            onPressed: _busy ? null : () => _remove(c),
                          ),
                        ]),
                      ),
                  ]),
                ),
              if (sizes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('Новый код — для', 'Жаңа код — мынаған'),
                    style: manrope(12.5, FontWeight.w700, color: cInk2)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in ['', ...sizes])
                    ChoiceChip(
                      label: Text(barcodeSizeLabel(s)),
                      selected: _size == s,
                      selectedColor: cGreenTint,
                      labelStyle: manrope(12.5, FontWeight.w700,
                          color: _size == s ? cGreen : cInk2),
                      onSelected: (_) => setState(() => _size = s),
                    ),
                ]),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!,
                    style: manrope(12.5, FontWeight.w600,
                        color: cRed, height: 1.35)),
              ],
              const SizedBox(height: 14),
              QPrimaryButton(
                label: tr('Сканировать код', 'Кодты сканерлеу'),
                isLoading: _busy,
                icon: const Icon(Icons.qr_code_scanner_rounded,
                    color: Colors.white, size: 20),
                onPressed: _busy ? null : _add,
              ),
            ]),
      ),
    );
  }
}
