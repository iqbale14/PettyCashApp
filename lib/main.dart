import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/* ============================================================
 *  WARNA  (ubah di sini kalau mau ganti suasana)
 * ============================================================ */
class C {
  static const bg = Color(0xFFFFF0F5);
  static const pink = Color(0xFFFF7EB3);
  static const pinkDeep = Color(0xFFE5558F);
  static const pinkSoft = Color(0xFFFFD9E8);
  static const lavender = Color(0xFFD6C2FF);
  static const butter = Color(0xFFFFE08A);
  static const mintBg = Color(0xFFDFF6EA);
  static const mintInk = Color(0xFF2E7D5B);
  static const berryBg = Color(0xFFFFE3E3);
  static const berryInk = Color(0xFFC23B4E);
  static const ink = Color(0xFF4A2B3A);
  static const muted = Color(0xFF9A7A8A);
}

/* ============================================================
 *  FORMAT RUPIAH
 * ============================================================ */
final _nf = NumberFormat.decimalPattern('id_ID');
String fmt(int n) => _nf.format(n);
String rp(int n) => n < 0 ? '-Rp ${_nf.format(-n)}' : 'Rp ${_nf.format(n)}';

class ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    final t = _nf.format(int.parse(digits));
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

int parseAmount(String s) => int.tryParse(s.replaceAll(RegExp(r'\D'), '')) ?? 0;

/* ============================================================
 *  DATA
 * ============================================================ */
class Item {
  String id;
  String label;
  int amount;
  Item({required this.id, required this.label, required this.amount});

  factory Item.fromJson(Map<String, dynamic> j) => Item(
        id: j['id'] as String,
        label: (j['label'] ?? '') as String,
        amount: j['amount'] as int,
      );

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'amount': amount};
}

class Store extends ChangeNotifier {
  static const denoms = [100000, 50000, 20000, 10000, 5000, 2000, 1000, 500];
  static const _key = 'kaskecil.v1';

  int saldoAwal = 0;
  List<Item> proses = [];
  List<Item> belum = [];
  Map<int, int> pecahan = {};
  int _seq = 0;

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}-${_seq++}';

  int get totalProses => proses.fold(0, (t, e) => t + e.amount);
  int get totalBelum => belum.fold(0, (t, e) => t + e.amount);
  int get cash => saldoAwal - totalProses - totalBelum;
  int get fisik => denoms.fold(0, (t, d) => t + d * (pecahan[d] ?? 0));
  int get selisih => fisik - cash;

  // Data awal sesuai spreadsheet. Bisa dikosongkan lewat tombol "Kosongkan data".
  void _sample() {
    saldoAwal = 5000000;
    proses = [
      Item(id: _newId(), label: '0100COAP02269000004984', amount: 1938000),
      Item(id: _newId(), label: '0100COAP02269000005138', amount: 1480000),
    ];
    belum = [
      145000, 61000, 209000, 51500, 82000, 88000,
      22000, 65000, 10000, 50000, 65000, 63000,
    ].map((a) => Item(id: _newId(), label: '', amount: a)).toList();
    pecahan = {
      100000: 0, 50000: 9, 20000: 0, 10000: 0,
      5000: 38, 2000: 0, 1000: 26, 500: 9,
    };
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) {
      _sample();
      return;
    }
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      saldoAwal = m['saldoAwal'] as int;
      proses = (m['proses'] as List)
          .map((e) => Item.fromJson(e as Map<String, dynamic>))
          .toList();
      belum = (m['belum'] as List)
          .map((e) => Item.fromJson(e as Map<String, dynamic>))
          .toList();
      pecahan = (m['pecahan'] as Map<String, dynamic>)
          .map((k, v) => MapEntry(int.parse(k), v as int));
    } catch (_) {
      _sample();
    }
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _key,
      jsonEncode({
        'saldoAwal': saldoAwal,
        'proses': proses.map((e) => e.toJson()).toList(),
        'belum': belum.map((e) => e.toJson()).toList(),
        'pecahan': pecahan.map((k, v) => MapEntry(k.toString(), v)),
      }),
    );
  }

  void _commit() {
    _save();
    notifyListeners();
  }

  void setSaldo(int v) {
    saldoAwal = v;
    _commit();
  }

  void addItem(bool isProses, String label, int amount) {
    (isProses ? proses : belum)
        .add(Item(id: _newId(), label: label, amount: amount));
    _commit();
  }

  void updateItem(bool isProses, String id, String label, int amount) {
    final it = (isProses ? proses : belum).firstWhere((e) => e.id == id);
    it.label = label;
    it.amount = amount;
    _commit();
  }

  void removeItem(bool isProses, String id) {
    (isProses ? proses : belum).removeWhere((e) => e.id == id);
    _commit();
  }

  void setCount(int denom, int n) {
    pecahan[denom] = max(0, n);
    _commit();
  }

  void clearAll() {
    saldoAwal = 0;
    proses = [];
    belum = [];
    pecahan = {};
    _commit();
  }

  String summaryText() {
    final tgl = DateFormat('d MMMM y', 'id_ID').format(DateTime.now());
    return [
      'Kas Kecil $tgl',
      'Saldo awal: ${rp(saldoAwal)}',
      'Proses payment (belum cair): ${rp(totalProses)}',
      'Belum diproses payment: ${rp(totalBelum)}',
      'Cash on hand: ${rp(cash)}',
      'Uang fisik (pecahan): ${rp(fisik)} - '
          '${selisih == 0 ? 'cocok' : 'selisih ${rp(selisih)}'}',
    ].join('\n');
  }
}

/* ============================================================
 *  MAIN
 * ============================================================ */
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  final store = Store();
  await store.load();
  runApp(KasKecilApp(store: store));
}

class KasKecilApp extends StatelessWidget {
  final Store store;
  const KasKecilApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: C.pink,
      brightness: Brightness.light,
    ).copyWith(primary: C.pinkDeep, surface: C.bg);

    return MaterialApp(
      title: 'PETTY CASH SINDI RENATA',
      debugShowCheckedModeBanner: false,
     theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: C.bg,
        fontFamily: GoogleFonts.fredoka().fontFamily,
        textTheme: ThemeData.light()
            .textTheme
            .apply(bodyColor: C.ink, displayColor: C.ink),
        appBarTheme: AppBarTheme(
          backgroundColor: C.bg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: GoogleFonts.fredoka(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: C.pinkDeep,
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          indicatorColor: C.pinkSoft,
          labelTextStyle: MaterialStatePropertyAll(
            GoogleFonts.fredoka(fontSize: 12, color: C.ink),
          ),
        ),
      ),
      home: HomePage(store: store),
    );
  }
}

class HomePage extends StatefulWidget {
  final Store store;
  const HomePage({super.key, required this.store});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: const Text(' PETTY CASH SIREN 🎀'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 18),
            child: Center(
              child: Text(
                DateFormat('d MMM y', 'id_ID').format(DateTime.now()),
                style: const TextStyle(color: C.muted, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _i,
        children: [
          SummaryPage(store: s),
          PaymentPage(store: s),
          DenomPage(store: s),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (v) => setState(() => _i = v),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.favorite_border_rounded),
            selectedIcon: Icon(Icons.favorite_rounded, color: C.pinkDeep),
            label: 'Ringkasan',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded, color: C.pinkDeep),
            label: 'Payment',
          ),
          NavigationDestination(
            icon: Icon(Icons.savings_outlined),
            selectedIcon: Icon(Icons.savings_rounded, color: C.pinkDeep),
            label: 'Pecahan',
          ),
        ],
      ),
    );
  }
}

/* ============================================================
 *  KOMPONEN UMUM
 * ============================================================ */
class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1AE5558F),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: color,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: C.pinkSoft, width: 1.5),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class CheckCard extends StatelessWidget {
  final int cash;
  final int fisik;
  const CheckCard({super.key, required this.cash, required this.fisik});

  @override
  Widget build(BuildContext context) {
    final diff = fisik - cash;
    final ok = diff == 0;
    final ink = ok ? C.mintInk : C.berryInk;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ok ? C.mintBg : C.berryBg,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Text(ok ? '🎉' : '🥺', style: const TextStyle(fontSize: 30)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ok ? 'Uang fisik cocok!' : 'Uang fisik belum cocok',
                  style: TextStyle(
                      color: ink, fontWeight: FontWeight.w600, fontSize: 15),
                ),
                Text(
                  'Hitungan pecahan ${rp(fisik)}',
                  style: TextStyle(color: ink, fontSize: 13),
                ),
              ],
            ),
          ),
          Text(
            ok ? 'OK ✔' : '${diff > 0 ? 'Lebih' : 'Kurang'}\n${rp(diff.abs())}',
            textAlign: TextAlign.right,
            style: TextStyle(color: ink, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

InputDecoration _deco(String label, {String? prefix, String? error}) =>
    InputDecoration(
      labelText: label,
      prefixText: prefix,
      errorText: error,
      filled: true,
      fillColor: C.bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: C.pink, width: 2),
      ),
    );

/* ---------- Bottom sheet tambah / ubah ---------- */
Future<void> showEntrySheet(
  BuildContext context, {
  required String title,
  String? labelText,
  String initialLabel = '',
  int initialAmount = 0,
  String amountLabel = 'Nominal (Rp)',
  String amountPrefix = 'Rp ',
  bool allowZero = false,
  required void Function(String label, int amount) onSave,
  VoidCallback? onDelete,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => _EntrySheet(
      title: title,
      labelText: labelText,
      initialLabel: initialLabel,
      initialAmount: initialAmount,
      amountLabel: amountLabel,
      amountPrefix: amountPrefix,
      allowZero: allowZero,
      onSave: onSave,
      onDelete: onDelete,
    ),
  );
}

class _EntrySheet extends StatefulWidget {
  final String title;
  final String? labelText;
  final String initialLabel;
  final int initialAmount;
  final String amountLabel;
  final String amountPrefix;
  final bool allowZero;
  final void Function(String, int) onSave;
  final VoidCallback? onDelete;

  const _EntrySheet({
    required this.title,
    required this.labelText,
    required this.initialLabel,
    required this.initialAmount,
    required this.amountLabel,
    required this.amountPrefix,
    required this.allowZero,
    required this.onSave,
    required this.onDelete,
  });

  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  late final TextEditingController _label =
      TextEditingController(text: widget.initialLabel);
  late final TextEditingController _amount = TextEditingController(
      text: widget.initialAmount > 0 ? fmt(widget.initialAmount) : '');
  bool _error = false;

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final a = parseAmount(_amount.text);
    if (a == 0 && !widget.allowZero) {
      setState(() => _error = true);
      return;
    }
    widget.onSave(_label.text.trim(), a);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 22, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: C.pinkDeep)),
          const SizedBox(height: 16),
          if (widget.labelText != null) ...[
            TextField(
              controller: _label,
              textCapitalization: TextCapitalization.characters,
              decoration: _deco(widget.labelText!),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsFormatter()],
            decoration: _deco(
              widget.amountLabel,
              prefix: widget.amountPrefix.isEmpty ? null : widget.amountPrefix,
              error: _error ? 'Isi nominalnya dulu ya 🌷' : null,
            ),
            onChanged: (_) {
              if (_error) setState(() => _error = false);
            },
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              if (widget.onDelete != null) ...[
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: C.berryInk,
                    side: const BorderSide(color: C.berryBg, width: 2),
                    minimumSize: const Size(0, 52),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onDelete!();
                  },
                  child: const Text('Hapus'),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: C.pinkDeep,
                    minimumSize: const Size(0, 52),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                  ),
                  onPressed: _save,
                  child:
                      const Text('Simpan 💖', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/* ============================================================
 *  HALAMAN 1: RINGKASAN
 * ============================================================ */
class _BarPart {
  final Color color;
  final int value;
  const _BarPart(this.color, this.value);
}

class SummaryPage extends StatelessWidget {
  final Store store;
  const SummaryPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            _hero(s),
            const SizedBox(height: 14),
            CheckCard(cash: s.cash, fisik: s.fisik),
            const SizedBox(height: 14),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  _line(
                    'Saldo awal 👛',
                    rp(s.saldoAwal),
                    hint: 'Ketuk untuk ubah',
                    onTap: () => showEntrySheet(
                      context,
                      title: 'Ubah saldo awal',
                      initialAmount: s.saldoAwal,
                      allowZero: true,
                      onSave: (_, a) => s.setSaldo(a),
                    ),
                  ),
                  _line(
                      'Proses payment (belum cair)', '− ${rp(s.totalProses)}'),
                  _line('Belum diproses payment', '− ${rp(s.totalBelum)}'),
                  const Divider(height: 1, color: C.pinkSoft),
                  _line('Cash on hand', rp(s.cash), bold: true),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: C.pinkDeep,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18)),
              ),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: s.summaryText()));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: C.pinkDeep,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      content: const Text('Ringkasan disalin 💌'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Salin ringkasan'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: C.berryInk,
                side: const BorderSide(color: C.pinkSoft, width: 2),
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18)),
              ),
              onPressed: () => _confirmReset(context),
              icon: const Icon(Icons.delete_sweep_rounded),
              label: const Text('Kosongkan data'),
            ),
          ],
        );
      },
    );
  }

  Widget _hero(Store s) {
    final base = max(max(s.saldoAwal, s.totalProses + s.totalBelum), 1);
    int f(int v) => ((v / base) * 1000).round();
    final parts = <_BarPart>[
      _BarPart(C.lavender, s.totalProses),
      _BarPart(C.butter, s.totalBelum),
      _BarPart(Colors.white, max(s.cash, 0)),
    ];
    final used = parts.fold<int>(0, (a, p) => a + f(p.value));

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFFFF8FBD), Color(0xFFFF6FA3)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x40E5558F), blurRadius: 20, offset: Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          const Positioned(
            right: 0,
            top: 0,
            child: Text('🌸', style: TextStyle(fontSize: 34)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Cash on hand',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  rp(s.cash),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: 14,
                  color: const Color(0x33FFFFFF),
                  child: Row(
                    children: [
                      for (final p in parts)
                        if (f(p.value) > 0)
                          Expanded(
                            flex: f(p.value),
                            child: Container(
                              margin: const EdgeInsets.only(right: 2),
                              color: p.color,
                            ),
                          ),
                      if (used < 1000) Spacer(flex: 1000 - used),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _legend(C.lavender, 'Proses payment', rp(s.totalProses)),
              _legend(C.butter, 'Belum diproses', rp(s.totalBelum)),
              _legend(Colors.white, 'Cash on hand', rp(s.cash)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(Color c, String t, String v) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                  color: c, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 8),
            Text(t, style: const TextStyle(color: Colors.white)),
            const Spacer(),
            Text(v,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _line(String t, String v,
      {String? hint, VoidCallback? onTap, bool bold = false}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t,
                      style: TextStyle(
                          fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
                  if (hint != null)
                    Text(hint,
                        style: const TextStyle(color: C.muted, fontSize: 12)),
                ],
              ),
            ),
            Text(v,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                    color: bold ? C.pinkDeep : C.ink)),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Kosongkan semua data? 🥺'),
        content: const Text('Saldo awal, payment, dan pecahan akan dihapus.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.pinkDeep),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kosongkan'),
          ),
        ],
      ),
    );
    if (yes == true) store.clearAll();
  }
}

/* ============================================================
 *  HALAMAN 2: PAYMENT
 * ============================================================ */
class PaymentPage extends StatefulWidget {
  final Store store;
  const PaymentPage({super.key, required this.store});

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  int seg = 0; // 0 = proses (belum cair), 1 = belum diproses

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final isProses = seg == 0;
        final list = isProses ? s.proses : s.belum;
        final total = isProses ? s.totalProses : s.totalBelum;
        final labelText = isProses ? 'Nomor PR' : 'Keterangan (opsional)';

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: C.pinkDeep,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20)),
            onPressed: () => showEntrySheet(
              context,
              title:
                  isProses ? 'Tambah proses payment' : 'Tambah belum diproses',
              labelText: labelText,
              onSave: (l, a) => s.addItem(isProses, l, a),
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Tambah'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
            children: [
              SegmentedButton<int>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: C.pinkDeep,
                  selectedBackgroundColor: C.pinkDeep,
                  selectedForegroundColor: Colors.white,
                  side: const BorderSide(color: C.pinkSoft, width: 1.5),
                ),
                segments: const [
                  ButtonSegment(value: 0, label: Text('Proses payment')),
                  ButtonSegment(value: 1, label: Text('Belum diproses')),
                ],
                selected: {seg},
                onSelectionChanged: (v) => setState(() => seg = v.first),
              ),
              const SizedBox(height: 14),
              SoftCard(
                color: C.pinkSoft,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        isProses
                            ? 'Total belum cair (${list.length})'
                            : 'Total belum diproses (${list.length})',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    Text(rp(total),
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: C.pinkDeep)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Column(
                    children: [
                      Text('🧸', style: TextStyle(fontSize: 54)),
                      SizedBox(height: 8),
                      Text('Belum ada data. Ketuk “Tambah” ya!',
                          style: TextStyle(color: C.muted)),
                    ],
                  ),
                )
              else
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < list.length; i++) ...[
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: C.pinkSoft,
                            child: Text(isProses ? '🧾' : '💸'),
                          ),
                          title: Text(
                            list[i].label.isEmpty
                                ? 'Tanpa keterangan'
                                : list[i].label,
                            style: TextStyle(
                              fontSize: 14,
                              color: list[i].label.isEmpty ? C.muted : C.ink,
                            ),
                          ),
                          trailing: Text(rp(list[i].amount),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          onTap: () => showEntrySheet(
                            context,
                            title: 'Ubah data',
                            labelText: labelText,
                            initialLabel: list[i].label,
                            initialAmount: list[i].amount,
                            onSave: (l, a) =>
                                s.updateItem(isProses, list[i].id, l, a),
                            onDelete: () => s.removeItem(isProses, list[i].id),
                          ),
                        ),
                        if (i < list.length - 1)
                          const Divider(
                              height: 1,
                              indent: 16,
                              endIndent: 16,
                              color: C.pinkSoft),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/* ============================================================
 *  HALAMAN 3: PECAHAN
 * ============================================================ */
class DenomPage extends StatelessWidget {
  final Store store;
  const DenomPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  for (final d in Store.denoms) _row(context, s, d),
                  const Divider(height: 16, color: C.pinkSoft),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Row(
                      children: [
                        const Text('Total uang fisik 💰',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Text(rp(s.fisik),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: C.pinkDeep,
                                fontSize: 17)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            CheckCard(cash: s.cash, fisik: s.fisik),
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, Store s, int d) {
    final n = s.pecahan[d] ?? 0;
    final btnStyle = IconButton.styleFrom(
      backgroundColor: C.pinkSoft,
      foregroundColor: C.pinkDeep,
      disabledBackgroundColor: const Color(0xFFF6EAF0),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: Text(fmt(d),
                style:
                    const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          ),
          IconButton(
            style: btnStyle,
            onPressed: n > 0 ? () => s.setCount(d, n - 1) : null,
            icon: const Icon(Icons.remove_rounded),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showEntrySheet(
              context,
              title: 'Jumlah lembar ${fmt(d)}',
              initialAmount: n,
              amountLabel: 'Jumlah lembar',
              amountPrefix: '',
              allowZero: true,
              onSave: (_, a) => s.setCount(d, a),
            ),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Text('$n',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
          IconButton(
            style: btnStyle,
            onPressed: () => s.setCount(d, n + 1),
            icon: const Icon(Icons.add_rounded),
          ),
          Expanded(
            child: Text(
              n > 0 ? fmt(n * d) : '-',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: n > 0 ? FontWeight.w600 : FontWeight.w400,
                color: n > 0 ? C.ink : C.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}