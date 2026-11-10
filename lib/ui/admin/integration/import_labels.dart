import '../../../core/lang.dart';
import '../../../data/services/import_parser.dart';
import '../../../theme/qoima_design.dart';

/// Импорт/интеграция экрандарының мәтіндері (таза функциялар — тесттеледі).

String importFieldLabel(ImportField f) {
  switch (f) {
    case ImportField.name:
      return tr('Название', 'Атауы');
    case ImportField.code:
      return tr('Код (1С)', 'Код (1С)');
    case ImportField.articul:
      return tr('Артикул', 'Артикул');
    case ImportField.barcode:
      return tr('Штрихкод', 'Штрих-код');
    case ImportField.size:
      return tr('Размер', 'Өлшем');
    case ImportField.quantity:
      return tr('Количество', 'Саны');
    case ImportField.price:
      return tr('Цена', 'Бағасы');
    case ImportField.cost:
      return tr('Себестоимость', 'Өзіндік құн');
    case ImportField.brand:
      return tr('Бренд', 'Бренд');
    case ImportField.color:
      return tr('Цвет', 'Түсі');
    case ImportField.category:
      return tr('Категория', 'Категория');
  }
}

/// Файл оқылмағандағы түсінікті хабар.
String importFormatError(String code) {
  switch (code) {
    case 'xls':
      return tr(
          'Это старый формат .xls. Откройте файл в Excel и сохраните как .xlsx.',
          'Бұл ескі .xls пішімі. Файлды Excel-де ашып, .xlsx етіп сақтаңыз.');
    case 'empty':
      return tr('Файл пустой.', 'Файл бос.');
    case 'too_big':
      return tr('Файл слишком большой (до 15 МБ).',
          'Файл тым үлкен (15 МБ-қа дейін).');
    default:
      return tr('Не удалось прочитать файл. Сохраните его как .xlsx или .csv.',
          'Файл оқылмады. Оны .xlsx не .csv етіп сақтаңыз.');
  }
}

/// Сервер қайтарған жол қатесінің коды → адамға түсінікті мәтін.
String importRowError(String error) {
  if (error.contains('name_required')) {
    return tr('нет названия', 'атауы жоқ');
  }
  if (error.contains('warehouse_not_mapped')) {
    return tr('склад с таким кодом не привязан',
        'мұндай кодты қойма байланбаған');
  }
  if (error.contains('warehouse_not_found')) {
    return tr('склад не найден', 'қойма табылмады');
  }
  if (error.contains('invalid_price') || error.contains('invalid_cost')) {
    return tr('некорректная цена', 'баға қате');
  }
  if (error.contains('product_barcodes_format')) {
    return tr('некорректный штрихкод', 'штрих-код қате');
  }
  if (error.contains('products_owner_external_uidx')) {
    return tr('код уже занят другим товаром', 'код басқа тауарда бар');
  }
  if (error.contains('non_returnable_not_allowed')) {
    return tr('ограничение магазина', 'дүкен шектеуі');
  }
  return tr('не удалось сохранить', 'сақталмады');
}

/// Алдын ала қараудағы бір жолдық қысқаша: «42×3, 43×2 · 25 000 ₸».
String importItemSummary(ImportItem item) {
  final parts = <String>[];
  final sizes = item.sizes;
  if (sizes != null && sizes.isNotEmpty) {
    final shown = sizes.entries.take(6).map((e) => e.key == kImportOneSize
        ? tr('${e.value} шт.', '${e.value} дана')
        : '${e.key}×${e.value}');
    parts.add(shown.join(', ') + (sizes.length > 6 ? '…' : ''));
  }
  if (item.price != null) parts.add(money(item.price!));
  if (item.externalId.isNotEmpty) {
    parts.add(tr('код ${item.externalId}', 'код ${item.externalId}'));
  }
  return parts.isEmpty ? tr('только карточка', 'тек карточка') : parts.join(' · ');
}

/// Журнал жолының тақырыбы.
String integrationLogTitle(String source, String kind) {
  final who = switch (source) {
    'excel' => tr('Файл', 'Файл'),
    '1c' => '1С',
    _ => 'API',
  };
  final what = switch (kind) {
    'items' => tr('товары и остатки', 'тауар мен қалдық'),
    'sales' => tr('продажи', 'сатылымдар'),
    'ack' => tr('подтверждение продаж', 'сатылымды растау'),
    _ => kind,
  };
  return '$who · $what';
}
