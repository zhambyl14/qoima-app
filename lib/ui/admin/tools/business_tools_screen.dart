import 'package:flutter/material.dart';

import '../../../core/lang.dart';
import '../../../theme/qoima_design.dart';
import '../../shared/cash_shift_screen.dart';
import '../accounting/commissions_screen.dart';
import '../accounting/finance_screen.dart';
import '../accounting/low_stock_screen.dart';
import '../accounting/suppliers_screen.dart';
import '../integration/export_catalog_tile.dart';
import '../integration/import_products_screen.dart';
import '../integration/integration_screen.dart';

/// «Бизнес құралдары» — дүкен иесінің есеп жүргізу құралдарының бір жері:
/// импорт, сыртқы жүйемен байланыс және т.б. (тек иесіне көрінеді).
class BusinessToolsScreen extends StatelessWidget {
  const BusinessToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) => Navigator.push(
        context, MaterialPageRoute(builder: (_) => screen));

    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: tr('Инструменты', 'Құралдар'),
          subtitle: tr('Учёт, деньги и обмен данными',
              'Есеп, ақша және дерек алмасу'),
          showBack: true,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              QSecLabel(tr('Excel и другие программы',
                  'Excel және басқа бағдарламалар')),
              QMenuItem(
                icon: Icons.upload_file_rounded,
                tone: 'green',
                title: tr('Импорт из Excel / CSV', 'Excel / CSV-тен импорт'),
                subtitle: tr('Перенести товары, цены и остатки файлом',
                    'Тауар, баға және қалдықты файлмен көшіру'),
                onTap: () => open(const ImportProductsScreen()),
              ),
              const SizedBox(height: 10),
              const ExportCatalogTile(),
              const SizedBox(height: 10),
              QMenuItem(
                icon: Icons.sync_alt_rounded,
                tone: 'blue',
                title: tr('Связь с 1С', '1С-пен байланыс'),
                subtitle: tr('Общий склад: остатки и продажи в обе стороны',
                    'Ортақ қойма: қалдық пен сатылым екі жаққа'),
                onTap: () => open(const IntegrationScreen()),
              ),
              const SizedBox(height: 22),
              QSecLabel(tr('Деньги', 'Ақша')),
              QMenuItem(
                icon: Icons.account_balance_wallet_outlined,
                tone: 'green',
                title: tr('Расходы и чистая прибыль', 'Шығын мен таза пайда'),
                subtitle: tr('Аренда, зарплата, реклама — и сколько осталось',
                    'Жалға алу, жалақы, жарнама — және қанша қалды'),
                onTap: () => open(const FinanceScreen()),
              ),
              const SizedBox(height: 10),
              QMenuItem(
                icon: Icons.point_of_sale_rounded,
                tone: 'blue',
                title: tr('Кассовая смена', 'Касса ауысымы'),
                subtitle: tr('Открыть, закрыть, сверить наличные',
                    'Ашу, жабу, қолма-қол ақшаны салыстыру'),
                onTap: () => open(const CashShiftScreen()),
              ),
              const SizedBox(height: 10),
              QMenuItem(
                icon: Icons.local_shipping_outlined,
                tone: 'amber',
                title: tr('Поставщики', 'Жеткізушілер'),
                subtitle: tr('Приходы, оплаты и ваш долг',
                    'Кіріс, төлем және қарызыңыз'),
                onTap: () => open(const SuppliersScreen()),
              ),
              const SizedBox(height: 10),
              QMenuItem(
                icon: Icons.percent_rounded,
                tone: 'purple',
                title: tr('Зарплата продавцов', 'Сатушылар жалақысы'),
                subtitle: tr('Процент от продаж и расчёт за месяц',
                    'Сатылымнан пайыз және айлық есеп'),
                onTap: () => open(const CommissionsScreen()),
              ),
              const SizedBox(height: 22),
              QSecLabel(tr('Склад', 'Қойма')),
              QMenuItem(
                icon: Icons.notification_important_outlined,
                tone: 'red',
                title: tr('Пора довезти', 'Қайта әкелу керек'),
                subtitle: tr('Что заканчивается и на сколько дней хватит',
                    'Не бітіп жатыр және неше күнге жетеді'),
                onTap: () => open(const LowStockScreen()),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}
