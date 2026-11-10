import 'package:flutter/material.dart';

import '../../../core/lang.dart';
import '../../../theme/qoima_design.dart';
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
          subtitle: tr('Учёт и обмен данными', 'Есеп және дерек алмасу'),
          showBack: true,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              QSecLabel(tr('Товары из другой программы',
                  'Басқа бағдарламадағы тауарлар')),
              QMenuItem(
                icon: Icons.upload_file_rounded,
                tone: 'green',
                title: tr('Импорт из Excel / CSV', 'Excel / CSV-тен импорт'),
                subtitle: tr('Перенести товары, цены и остатки файлом',
                    'Тауар, баға және қалдықты файлмен көшіру'),
                onTap: () => open(const ImportProductsScreen()),
              ),
              const SizedBox(height: 10),
              QMenuItem(
                icon: Icons.sync_alt_rounded,
                tone: 'blue',
                title: tr('Связь с 1С', '1С-пен байланыс'),
                subtitle: tr('Общий склад: остатки и продажи в обе стороны',
                    'Ортақ қойма: қалдық пен сатылым екі жаққа'),
                onTap: () => open(const IntegrationScreen()),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}
