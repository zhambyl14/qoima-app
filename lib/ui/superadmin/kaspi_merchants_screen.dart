import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/error_text.dart';
import '../../core/lang.dart';
import '../../data/services/kaspi_service.dart';
import '../../theme/qoima_design.dart';
import '../admin/my_store/kaspi_autopay_screen.dart';

/// Superadmin: дүкендердің Kaspi автотөлем қосылымдары.
///   • кім қосқан, күйі (жұмыс істеп тұр / үзілген / тоқтатылған);
///   • бұғаттау / ашу (себебімен);
///   • иесінің атынан қосу (SMS коды кассир нөміріне келеді — иесі айтады).
class KaspiMerchantsScreen extends StatefulWidget {
  const KaspiMerchantsScreen({super.key});

  @override
  State<KaspiMerchantsScreen> createState() => _KaspiMerchantsScreenState();
}

class _KaspiMerchantsScreenState extends State<KaspiMerchantsScreen> {
  final _svc = KaspiService();
  final _sb = Supabase.instance.client;

  bool _loading = true;
  Object? _error;
  List<KaspiMerchant> _merchants = const [];
  Map<String, String> _storeNames = const {}; // admin_uid → store_name

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final merchants = await _svc.listMerchants();
      final rows = await _sb.from('stores').select('admin_uid,store_name').order('store_name');
      final names = <String, String>{
        for (final r in rows as List) (r as Map)['admin_uid'].toString(): (r['store_name'] ?? '').toString(),
      };
      if (!mounted) return;
      setState(() {
        // Модератор шешімін күтетіндер — ең жоғарыда (0097).
        _merchants = merchants.where((m) => m.status != 'none' || m.blocked).toList()
          ..sort((a, b) => (b.inReview ? 1 : 0).compareTo(a.inReview ? 1 : 0));
        _storeNames = names;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  int get _pending => _merchants.where((m) => m.inReview).length;

  String _name(String uid) {
    final n = _storeNames[uid] ?? '';
    return n.isEmpty ? '${uid.substring(0, 8)}…' : n;
  }

  Future<void> _openOwner(String uid) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => KaspiAutopayScreen(ownerUid: uid, storeName: _name(uid))),
    );
    if (mounted) _load();
  }

  Future<void> _pickStore() async {
    final entries = _storeNames.entries.where((e) => e.value.isNotEmpty).toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _StorePicker(entries: entries),
    );
    if (picked != null && mounted) _openOwner(picked);
  }

  Future<void> _toggleBlock(KaspiMerchant m) async {
    String reason = '';
    if (!m.blocked) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Заблокировать автооплату?', 'Автотөлемді бұғаттау керек пе?')),
          content: TextField(
            controller: ctrl,
            maxLength: 300,
            decoration: InputDecoration(hintText: tr('Причина (видна владельцу)', 'Себебі (иесіне көрінеді)')),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Отмена', 'Болдырмау'))),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('Заблокировать', 'Бұғаттау'), style: const TextStyle(color: cRed))),
          ],
        ),
      );
      reason = ctrl.text.trim();
      ctrl.dispose();
      if (ok != true) return;
    }
    try {
      await _svc.setBlocked(m.ownerUid, !m.blocked, reason: reason);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e)), backgroundColor: cRed, behavior: SnackBarBehavior.floating));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cBg,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: cGreen,
        onPressed: _loading ? null : _pickStore,
        icon: const Icon(Icons.add_link_rounded, color: Colors.white),
        label: Text(tr('Подключить за владельца', 'Иесінің атынан қосу'),
            style: manrope(13.5, FontWeight.w800, color: Colors.white)),
      ),
      body: Column(children: [
        QGradientHeader(
          title: tr('Kaspi автооплата', 'Kaspi автотөлем'),
          subtitle: _pending > 0
              ? tr('Ждут проверки: $_pending', 'Тексеруді күтуде: $_pending')
              : tr('Кассиры магазинов', 'Дүкендердің кассирлері'),
          showBack: true,
          onBack: () => Navigator.pop(context),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: cGreen))
              : _error != null
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(friendlyError(_error), style: manrope(13, FontWeight.w600, color: cInk3)),
                        const SizedBox(height: 12),
                        QSoftButton(label: tr('Повторить', 'Қайталау'), onPressed: _load),
                      ]),
                    )
                  : RefreshIndicator(
                      color: cGreen,
                      onRefresh: _load,
                      child: _merchants.isEmpty
                          ? ListView(children: [
                              const SizedBox(height: 80),
                              Center(
                                child: Text(
                                    tr('Пока ни один магазин не подключил Kaspi',
                                        'Әзірге бірде-бір дүкен Kaspi қоспаған'),
                                    style: manrope(13.5, FontWeight.w600, color: cInk3)),
                              ),
                            ])
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                              itemCount: _merchants.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) => _tile(_merchants[i]),
                            ),
                    ),
        ),
      ]),
    );
  }

  Widget _tile(KaspiMerchant m) {
    final (String label, Color color) = m.blocked
        ? (tr('Заблокирован', 'Бұғатталған'), cRed)
        : switch (m.status) {
            'active' => m.enabled
                ? (tr('Работает', 'Жұмыс істеп тұр'), cGreen)
                : (tr('Приостановлен владельцем', 'Иесі тоқтатқан'), cAmber),
            'expired' => (tr('Сессия прервана', 'Сессия үзілген'), cRed),
            'pending_sms' => (tr('Ждёт SMS-код', 'SMS кодын күтуде'), cAmber),
            'review' => (tr('Ждёт вашей проверки', 'Сіздің тексеруіңізді күтуде'), cAmber),
            'rejected' => (tr('Отклонён', 'Қабылданбаған'), cRed),
            _ => (tr('Не подключён', 'Қосылмаған'), cInk3),
          };
    return QCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_name(m.ownerUid), style: manrope(14.5, FontWeight.w800, color: cInk)),
              const SizedBox(height: 2),
              Text(label, style: manrope(12, FontWeight.w700, color: color)),
              if (m.cashierPhone.isNotEmpty || m.phoneMasked.isNotEmpty || m.orgName.isNotEmpty)
                Text(
                    [m.cashierPhone.isNotEmpty ? m.cashierPhone : m.phoneMasked, m.orgName]
                        .where((e) => e.isNotEmpty)
                        .join(' · '),
                    style: manrope(12, FontWeight.w500, color: cInk3)),
              if (m.blocked && m.blockedReason.isNotEmpty)
                Text(m.blockedReason, style: manrope(12, FontWeight.w500, color: cRed)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: QSoftButton(
              label: m.inReview ? tr('Проверить', 'Тексеру') : tr('Открыть', 'Ашу'),
              tone: 'blue',
              onPressed: () => _openOwner(m.ownerUid),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: QSoftButton(
              label: m.blocked ? tr('Разблокировать', 'Бұғаттан шығару') : tr('Заблокировать', 'Бұғаттау'),
              tone: m.blocked ? 'green' : 'red',
              onPressed: () => _toggleBlock(m),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _StorePicker extends StatefulWidget {
  final List<MapEntry<String, String>> entries;
  const _StorePicker({required this.entries});

  @override
  State<_StorePicker> createState() => _StorePickerState();
}

class _StorePickerState extends State<_StorePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.entries.where((e) => e.value.toLowerCase().contains(_q.toLowerCase())).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: tr('Поиск магазина', 'Дүкенді іздеу'),
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: cBg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) => ListTile(
                leading: const Icon(Icons.storefront_outlined, color: cGreen),
                title: Text(list[i].value, style: manrope(14, FontWeight.w700, color: cInk)),
                onTap: () => Navigator.pop(context, list[i].key),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
