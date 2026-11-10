import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/error_text.dart';
import '../../../core/lang.dart';
import '../../../core/warehouse_context.dart';
import '../../../data/models/category_data.dart';
import '../../../data/models/warehouse_model.dart';
import '../../../data/services/catalog_export.dart';
import '../../../theme/qoima_design.dart';

/// «Excel-ге экспорт» жолы: бір қойманың каталогын CSV етіп бөліседі.
/// Файлды Excel-де түзетіп, «Импорт» арқылы кері жүктеуге болады.
class ExportCatalogTile extends StatefulWidget {
  const ExportCatalogTile({super.key});

  @override
  State<ExportCatalogTile> createState() => _ExportCatalogTileState();
}

class _ExportCatalogTileState extends State<ExportCatalogTile> {
  bool _busy = false;

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? cRed : cGreenFill,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<WarehouseModel?> _pickWarehouse(List<WarehouseModel> all) =>
      showModalBottomSheet<WarehouseModel>(
        context: context,
        backgroundColor: cSurface,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
              child: Text(tr('Какой склад выгрузить?', 'Қай қойманы шығарамыз?'),
                  style: manrope(16, FontWeight.w800, color: cInk)),
            ),
            for (final w in all)
              ListTile(
                leading: Icon(Icons.warehouse_outlined, color: cGreen),
                title: Text(w.name,
                    style: manrope(14.5, FontWeight.w700, color: cInk)),
                onTap: () => Navigator.pop(ctx, w),
              ),
            const SizedBox(height: 8),
          ]),
        ),
      );

  Future<void> _export() async {
    if (_busy) return;
    final all = context.read<WarehouseContext>().all;
    if (all.isEmpty) {
      _snack(tr('Сначала создайте склад', 'Алдымен қойма ашыңыз'), error: true);
      return;
    }
    // Бөлісу терезесінің iPad-тағы орны (await-қа дейін есептейміз).
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;

    final warehouse = all.length == 1 ? all.first : await _pickWarehouse(all);
    if (warehouse == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final result = await CatalogExportService().exportWarehouse(
        warehouse.id,
        categoryName: (key) => categoryByKey(key).nameRu,
      );
      if (result.rows == 0) {
        _snack(tr('На этом складе нет товаров', 'Бұл қоймада тауар жоқ'),
            error: true);
        return;
      }
      final d = DateTime.now();
      final name =
          'qoima-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.csv';
      await Share.shareXFiles(
        [XFile.fromData(result.bytes, mimeType: 'text/csv', name: name)],
        fileNameOverrides: [name],
        subject: '${warehouse.name} · Qoima',
        sharePositionOrigin: origin,
      );
    } catch (e) {
      _snack(friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => QMenuItem(
        icon: Icons.download_rounded,
        tone: 'green',
        title: tr('Экспорт в Excel', 'Excel-ге экспорт'),
        subtitle: _busy
            ? tr('Готовим файл…', 'Файл дайындалуда…')
            : tr('Товары, остатки и цены склада одним файлом',
                'Қойманың тауары, қалдығы және бағасы бір файлда'),
        onTap: _busy ? null : _export,
      );
}
