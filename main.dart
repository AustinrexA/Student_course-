import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xls;
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ExpenseDb.instance.database;
  await ExpenseDb.instance.loadCategorySettings();
  runApp(const ExpenseTrackerApp());
}

// ---------------------------------------------------------------------------
// CONFIG
// ---------------------------------------------------------------------------

/// Name shown in the greeting on the Home page, for example "Hello, User!".
const userName = 'User';

/// Shows the small red dot on the bell icon in the Home header.
const kShowBellDot = true;

final List<String> categories = ['Needs', 'Wants', 'Culture', 'Unexpected'];

const Map<String, Color> categoryColors = {
  'Needs': Color(0xFF2585E8),
  'Wants': Color(0xFFE64DA8),
  'Culture': Color(0xFF16A34A),
  'Unexpected': Color(0xFFF59E0B),
};

Map<String, List<String>> subcategories = {
  'Needs': [
    'Rent',
    'Electricity',
    'Water',
    'Groceries',
    'Internet & Mobile',
    'Gas',
    'Fuel',
    'Transportation',
    'Insurance',
    'Education Fees',
    'Household Supplies',
    'Loan Payments'
  ],
  'Wants': [
    'Swiggy',
    'Zomato',
    'Restaurants',
    'Shopping',
    'Movies',
    'Entertainment',
    'Travel & Vacation',
    'Subscriptions',
    'Gaming',
    'Gadgets',
    'Cafes',
    'Personal Care'
  ],
  'Culture': [
    'Online Course',
    'Books',
    'Skill Development',
    'Workshops',
    'Seminars',
    'Certifications',
    'Cultural Events',
    'Music Classes',
    'Art Classes',
    'Sports Activities',
    'Professional Development'
  ],
  'Unexpected': [
    'Hospital Emergency',
    'Medical Emergency',
    'Car Repair',
    'Bike Repair',
    'Household Repairs',
    'Functions & Celebrations',
    'Appliance Repair',
    'Emergency Travel',
    'Family Emergency',
    'Accidental Damage',
    'Plumbing & Electrical Repairs'
  ],
};

// Design colours (taken from the reference design)
const kNavy = Color(0xFF063A66);
const kTealDark = Color(0xFF0B5F5C);
const kTeal = Color(0xFF008C83);
const kGreen = Color(0xFF12A65A);
const kGreenDark = Color(0xFF0B8A55);
const kInk = Color(0xFF10243A);
const kBorder = Color(0xFFD8DEE6);

// Dashboard income / expense colours
const kIncomeGreen = Color(0xFF1E8E3E);
const kExpenseRed = Color(0xFFE5322D);

String money(num value) => NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format(value);

/// ₹35,850 for whole numbers, ₹35,850.50 when there are paise.
String moneyAuto(num value) {
  final whole = value == value.roundToDouble();

  return NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: whole ? 0 : 2,
  ).format(value);
}

String shortMoney(num value) => NumberFormat.compactCurrency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    ).format(value);

bool _inMonth(String isoDate, DateTime month) {
  final d = DateTime.tryParse(isoDate);

  return d != null && d.year == month.year && d.month == month.month;
}

/// Finds which category a subcategory belongs to (used for icons/colours).
String _categoryOfSub(String sub) {
  for (final entry in subcategories.entries) {
    if (entry.value.contains(sub)) return entry.key;
  }

  return 'Needs';
}

// ---------------------------------------------------------------------------
// MODEL + DATABASE
// ---------------------------------------------------------------------------

class Expense {
  final int? id;
  final String date;
  final String category;
  final String subcategory;
  final String note;
  final String source;
  final String fingerprint;
  final String paymentMode;
  final double amount;

  Expense({
    this.id,
    required this.date,
    required this.category,
    required this.subcategory,
    required this.amount,
    this.note = '',
    this.source = 'Manual',
    this.fingerprint = '',
    this.paymentMode = 'Others',
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date,
        'category': category,
        'subcategory': subcategory,
        'amount': amount,
        'note': note,
        'source': source,
        'fingerprint': fingerprint.isEmpty ? null : fingerprint,
        'payment_mode': paymentMode,
      };

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: m['date'] as String,
        category: m['category'] as String,
        subcategory: m['subcategory'] as String,
        amount: (m['amount'] as num).toDouble(),
        note: (m['note'] ?? '') as String,
        source: (m['source'] ?? 'Manual') as String,
        fingerprint: (m['fingerprint'] ?? '') as String,
        paymentMode: (m['payment_mode'] ?? 'Others') as String,
      );
}

class Income {
  final int? id;
  final String date;
  final String source;
  final double amount;
  final String note;

  const Income({
    this.id,
    required this.date,
    required this.source,
    required this.amount,
    this.note = '',
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date,
        'source': source,
        'amount': amount,
        'note': note,
      };

  factory Income.fromMap(Map<String, Object?> map) => Income(
        id: map['id'] as int?,
        date: map['date'] as String,
        source: map['source'] as String,
        amount: (map['amount'] as num).toDouble(),
        note: (map['note'] ?? '') as String,
      );
}

class ExpenseDb {
  ExpenseDb._();

  static final instance = ExpenseDb._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;

    final dbPath = p.join(
      await getDatabasesPath(),
      'expense_tracker.db',
    );

    _db = await openDatabase(
      dbPath,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE expenses(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date TEXT NOT NULL,
            category TEXT NOT NULL,
            subcategory TEXT NOT NULL,
            amount REAL NOT NULL,
            note TEXT,
            source TEXT,
            fingerprint TEXT UNIQUE,
            payment_mode TEXT NOT NULL DEFAULT 'Others'
          )
        ''');
        await db.execute('''
          CREATE TABLE monthly_budget(
            id INTEGER PRIMARY KEY CHECK (id = 1),
            amount REAL NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE incomes(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date TEXT NOT NULL,
            source TEXT NOT NULL,
            amount REAL NOT NULL,
            note TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE app_settings(
            setting_key TEXT PRIMARY KEY,
            setting_value TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE expenses ADD COLUMN payment_mode TEXT NOT NULL DEFAULT 'Others'",
          );
          await db.execute('''
            CREATE TABLE IF NOT EXISTS monthly_budget(
              id INTEGER PRIMARY KEY CHECK (id = 1),
              amount REAL NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS incomes(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              date TEXT NOT NULL,
              source TEXT NOT NULL,
              amount REAL NOT NULL,
              note TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS app_settings(
              setting_key TEXT PRIMARY KEY,
              setting_value TEXT NOT NULL
            )
          ''');
        }
      },
    );

    return _db!;
  }

  Future<List<Expense>> all() async {
    final rows = await (await database).query(
      'expenses',
      orderBy: 'date DESC, id DESC',
    );

    return rows.map(Expense.fromMap).toList();
  }

  Future<void> add(Expense e) async {
    await (await database).insert(
      'expenses',
      e.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> delete(int id) async {
    await (await database).delete(
      'expenses',
      where: 'id=?',
      whereArgs: [id],
    );
  }

  Future<void> clear() async {
    await (await database).delete('expenses');
  }

  Future<List<Income>> allIncomes() async {
    final rows = await (await database).query(
      'incomes',
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(Income.fromMap).toList();
  }

  Future<void> addIncome(Income income) async {
    await (await database).insert('incomes', income.toMap());
  }

  Future<void> deleteIncome(int id) async {
    await (await database).delete('incomes', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> renameExpenseCategory(String oldName, String newName) async {
    await (await database).update(
      'expenses',
      {'category': newName},
      where: 'category = ?',
      whereArgs: [oldName],
    );
  }

  Future<void> renameExpenseSubcategory(
      String category, String oldName, String newName) async {
    await (await database).update(
      'expenses',
      {'subcategory': newName},
      where: 'category = ? AND subcategory = ?',
      whereArgs: [category, oldName],
    );
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.delete('expenses');
    await db.delete('incomes');
    await db.delete('monthly_budget');
    await db.delete('app_settings',
        where: "setting_key = ? OR setting_key LIKE 'category_budgets_%'",
        whereArgs: ['budget_alerts']);
  }

  Future<void> saveCategorySettings() async {
    final db = await database;
    await db.insert(
      'app_settings',
      {
        'setting_key': 'categories',
        'setting_value': jsonEncode({
          for (final c in categories) c: subcategories[c] ?? <String>[],
        }),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> loadCategorySettings() async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      where: 'setting_key = ?',
      whereArgs: ['categories'],
    );
    if (rows.isEmpty) return;
    try {
      final decoded = jsonDecode(rows.first['setting_value'] as String)
          as Map<String, dynamic>;
      categories
        ..clear()
        ..addAll(decoded.keys);
      subcategories = {
        for (final entry in decoded.entries)
          entry.key: (entry.value as List).map((e) => e.toString()).toList(),
      };
    } catch (_) {
      // Keep built-in defaults if a saved settings record cannot be read.
    }
  }

  Future<double> getMonthlyBudget() async {
    final rows = await (await database).query(
      'monthly_budget',
      where: 'id = 1',
    );

    return rows.isEmpty ? 0 : (rows.first['amount'] as num).toDouble();
  }

  Future<void> setMonthlyBudget(double amount) async {
    await (await database).insert(
      'monthly_budget',
      {'id': 1, 'amount': amount},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getSetting(String key) async {
    final rows = await (await database).query('app_settings',
        columns: ['setting_value'],
        where: 'setting_key = ?',
        whereArgs: [key],
        limit: 1);
    return rows.isEmpty ? null : rows.first['setting_value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    await (await database).insert(
        'app_settings', {'setting_key': key, 'setting_value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  String _categoryBudgetKey(DateTime month) =>
      'category_budgets_${month.year}-${month.month.toString().padLeft(2, '0')}';

  Future<Map<String, double>> getCategoryBudgets(DateTime month) async {
    final raw = await getSetting(_categoryBudgetKey(month));
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, (v as num).toDouble()));
    } catch (_) {
      return {};
    }
  }

  Future<void> setCategoryBudgets(DateTime month, Map<String, double> values) =>
      setSetting(_categoryBudgetKey(month), jsonEncode(values));

  String _incomeBudgetKey(DateTime month) =>
      'income_budget_${month.year}-${month.month.toString().padLeft(2, '0')}';

  Future<double> getIncomeBudget(DateTime month) async {
    final raw = await getSetting(_incomeBudgetKey(month));
    return raw == null ? 0 : (double.tryParse(raw) ?? 0);
  }

  Future<void> setIncomeBudget(DateTime month, double amount) =>
      setSetting(_incomeBudgetKey(month), amount.toString());

  Future<List<Map<String, dynamic>>> getBudgetAlerts() async {
    final raw = await getSetting('budget_alerts');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveBudgetAlerts(List<Map<String, dynamic>> values) =>
      setSetting('budget_alerts', jsonEncode(values));
}

// ---------------------------------------------------------------------------
// APP
// ---------------------------------------------------------------------------

class ExpenseTrackerApp extends StatelessWidget {
  const ExpenseTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Expense Tracker',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6FAFB),
        colorScheme: ColorScheme.fromSeed(
          seedColor: kTeal,
        ),
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: kInk,
        ),
      ),
      home: const MainShell(),
    );
  }
}

// ---------------------------------------------------------------------------
// SHARED DESIGN WIDGETS
// ---------------------------------------------------------------------------

/// Wavy bottom edge used by the Home header.
class BottomWaveClipper extends CustomClipper<Path> {
  final double depth;

  const BottomWaveClipper({this.depth = 26});

  @override
  Path getClip(Size size) {
    final path = Path()..lineTo(0, size.height - depth);

    path.cubicTo(
      size.width * .25,
      size.height,
      size.width * .6,
      size.height - depth * 1.5,
      size.width,
      size.height - depth * .55,
    );

    path.lineTo(size.width, 0);
    path.close();

    return path;
  }

  @override
  bool shouldReclip(covariant BottomWaveClipper oldClipper) =>
      oldClipper.depth != depth;
}

/// Soft translucent waves painted inside the gradient header.
class HeaderWavesPainter extends CustomPainter {
  const HeaderWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final a = Paint()..color = const Color(0xFF22D3EE).withValues(alpha: .10);

    final pathA = Path()
      ..moveTo(0, size.height * .70)
      ..cubicTo(
        size.width * .3,
        size.height * .58,
        size.width * .6,
        size.height * .92,
        size.width,
        size.height * .66,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(pathA, a);

    final b = Paint()..color = const Color(0xFF2DD4BF).withValues(alpha: .12);

    final pathB = Path()
      ..moveTo(0, size.height * .84)
      ..cubicTo(
        size.width * .35,
        size.height * .98,
        size.width * .65,
        size.height * .70,
        size.width,
        size.height * .86,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(pathB, b);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ReceiptIllustration extends StatelessWidget {
  const _ReceiptIllustration();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: .2,
            child: Container(
              width: 78,
              height: 94,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF1D4ED8).withValues(alpha: .25),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.receipt_long_rounded,
                color: Colors.white,
                size: 46,
              ),
            ),
          ),
          Positioned(
            right: 4,
            bottom: 8,
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFF59E0B),
              ),
              alignment: Alignment.center,
              child: const Text(
                '₹',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const Positioned(
            left: 2,
            top: 6,
            child: Icon(
              Icons.auto_awesome,
              size: 18,
              color: Color(0xFFF5B301),
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable pale mint background used by the secondary pages.
class _MintPageBackground extends StatelessWidget {
  final Widget child;
  const _MintPageBackground({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFEFFAF5), Color(0xFFF8FCFB), Colors.white],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -60,
            right: -50,
            child: Container(
              width: 230,
              height: 230,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kGreen.withValues(alpha: .10),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            left: -70,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kGreen.withValues(alpha: .08),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Title block matching the Add Expense page, with a contextual illustration.
class _MintPageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback? onBack;

  const _MintPageHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Material(
            color: Colors.white,
            elevation: 1.5,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onBack ??
                  () {
                    if (Navigator.canPop(context)) Navigator.pop(context);
                  },
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: Icon(Icons.arrow_back_rounded, color: kInk, size: 27),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 29,
                      fontWeight: FontWeight.w900,
                      color: kInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFF4B5563),
                      fontSize: 14.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _PageHeroIllustration(icon: icon),
          ],
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _PageHeroIllustration extends StatelessWidget {
  final IconData icon;
  const _PageHeroIllustration({required this.icon});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(
        children: [
          Positioned(
            right: 10,
            top: 8,
            child: Transform.rotate(
              angle: .16,
              child: Container(
                width: 78,
                height: 88,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(17),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF1D4ED8).withValues(alpha: .22),
                      blurRadius: 13,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 43),
              ),
            ),
          ),
          Positioned(
            right: 1,
            bottom: 7,
            child: Container(
              width: 39,
              height: 39,
              decoration: const BoxDecoration(
                color: Color(0xFFF59E0B),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Text(
                '₹',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const Positioned(
            left: 3,
            top: 5,
            child: Icon(Icons.auto_awesome, size: 18, color: Color(0xFFF5B301)),
          ),
        ],
      ),
    );
  }
}

IconData _catIcon(String c) {
  return switch (c) {
    'Needs' => Icons.home_rounded,
    'Wants' => Icons.shopping_cart_rounded,
    'Culture' => Icons.school_rounded,
    _ => Icons.warning_rounded,
  };
}

IconData _incomeSourceIcon(String source) {
  return switch (source.trim().toLowerCase()) {
    'salary' => Icons.account_balance_wallet_rounded,
    'freelance' => Icons.laptop_mac_rounded,
    'investment' => Icons.trending_up_rounded,
    'business' => Icons.business_center_rounded,
    'fd interest' => Icons.savings_rounded,
    'rental' || 'rent' => Icons.home_work_rounded,
    'bonus' => Icons.card_giftcard_rounded,
    'pension' => Icons.elderly_rounded,
    'other' => Icons.category_rounded,
    _ => Icons.payments_rounded,
  };
}

IconData _subIcon(String category, String sub) {
  return switch (sub) {
    'Swiggy' ||
    'Zomato' ||
    'Restaurants' ||
    'Cafes' =>
      Icons.restaurant_rounded,
    'Electricity' => Icons.bolt_rounded,
    'Online Course' ||
    'Books' ||
    'Skill Development' ||
    'Certifications' ||
    'Professional Development' =>
      Icons.menu_book_rounded,
    'Rent' => Icons.home_rounded,
    'Water' => Icons.water_drop_rounded,
    'Groceries' => Icons.shopping_basket_rounded,
    'Internet & Mobile' => Icons.wifi_rounded,
    'Gas' => Icons.local_fire_department_rounded,
    'Fuel' => Icons.local_gas_station_rounded,
    'Medical' ||
    'Hospital' ||
    'Hospital Emergency' ||
    'Medical Emergency' =>
      Icons.local_hospital_rounded,
    'Family Emergency' => Icons.family_restroom_rounded,
    'Functions & Celebrations' => Icons.celebration_rounded,
    'Transportation' => Icons.directions_car_rounded,
    'Insurance' => Icons.shield_rounded,
    'Education Fees' => Icons.school_rounded,
    'Shopping' => Icons.shopping_bag_rounded,
    'Movies' => Icons.movie_rounded,
    'Entertainment' => Icons.theater_comedy_rounded,
    'Travel & Vacation' || 'Emergency Travel' => Icons.flight_rounded,
    'Subscriptions' => Icons.subscriptions_rounded,
    'Gaming' => Icons.sports_esports_rounded,
    'Gadgets' => Icons.devices_rounded,
    'Car Repair' || 'Bike Repair' => Icons.build_rounded,
    _ => _catIcon(category),
  };
}

Color _subColor(String category, String sub) {
  if (const ['Swiggy', 'Zomato', 'Restaurants', 'Cafes'].contains(sub)) {
    return const Color(0xFFF59E0B);
  }

  return categoryColors[category] ?? Colors.blue;
}

/// Green pill button (same look as "Save Expense").
class _GreenButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _GreenButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: kGreen.withValues(alpha: .30),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: const LinearGradient(
              colors: [Color(0xFF1DB866), kGreenDark],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(30),
            child: SizedBox(
              height: 56,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: Colors.white, size: 21),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// MAIN SHELL + BOTTOM BAR  (two tabs: Home and Expense)
// ---------------------------------------------------------------------------

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int tab = 0;
  int refresh = 0;

  void changed() {
    if (mounted) setState(() => refresh++);
  }

  void go(int value) => setState(() => tab = value);

  /// Opens a page and refreshes Home when the user comes back.
  void openPage(Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    ).then((_) => changed());
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(
        key: ValueKey('home$refresh'),
        onAdd: () => openPage(const AddExpensePage()),
        onAddIncome: () => openPage(const AddIncomePage()),
        onOpenRecent: () => openPage(const BudgetNotificationsPage()),
        onOpenInsights: () => go(3),
        onOpenReport: () => openPage(const ReportPage()),
        onOpenMore: () => go(4),
      ),
      IncomePage(onOpen: openPage, refreshKey: refresh),
      ExpensePage(onOpen: openPage, refreshKey: refresh),
      InsightsPage(key: ValueKey('insights$refresh'), onBack: () => go(0)),
      MorePage(onOpen: openPage, onChanged: changed, onBack: () => go(0)),
    ];

    // Home has a dark header (light status-bar icons).
    final lightIcons = tab == 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            lightIcons ? Brightness.light : Brightness.dark,
        statusBarBrightness: lightIcons ? Brightness.dark : Brightness.light,
      ),
      child: Scaffold(
        body: IndexedStack(
          index: tab,
          children: pages,
        ),
        bottomNavigationBar: _BottomBar(
          tab: tab,
          onTap: go,
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final int tab;
  final ValueChanged<int> onTap;

  const _BottomBar({
    required this.tab,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const selectedColor = Color(0xFF2676C9);
    const inactiveColor = Color(0xFF777777);

    return SizedBox(
      height: 104,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: Colors.white,
                  width: 1.4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .09),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 82,
                  child: Row(
                    children: [
                      Expanded(
                        child: _BottomNavItem(
                          icon: Icons.home_outlined,
                          selectedIcon: Icons.home_rounded,
                          label: 'Home',
                          selected: tab == 0,
                          selectedColor: selectedColor,
                          inactiveColor: inactiveColor,
                          onTap: () => onTap(0),
                        ),
                      ),
                      Expanded(
                        child: _BottomNavItem(
                          icon: Icons.account_balance_wallet_outlined,
                          selectedIcon: Icons.account_balance_wallet_rounded,
                          label: 'Income',
                          selected: tab == 1,
                          selectedColor: selectedColor,
                          inactiveColor: inactiveColor,
                          onTap: () => onTap(1),
                        ),
                      ),
                      const Expanded(child: SizedBox()),
                      Expanded(
                        child: _BottomNavItem(
                          icon: Icons.trending_up_rounded,
                          selectedIcon: Icons.trending_up_rounded,
                          label: 'Insights',
                          selected: tab == 3,
                          selectedColor: selectedColor,
                          inactiveColor: inactiveColor,
                          onTap: () => onTap(3),
                        ),
                      ),
                      Expanded(
                        child: _BottomNavItem(
                          icon: Icons.grid_view_outlined,
                          selectedIcon: Icons.grid_view_rounded,
                          label: 'More',
                          selected: tab == 4,
                          selectedColor: selectedColor,
                          inactiveColor: inactiveColor,
                          onTap: () => onTap(4),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Raised centre navigation button for Expense.
          Positioned(
            top: -16,
            child: GestureDetector(
              onTap: () => onTap(2),
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                width: 76,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tab == 2 ? null : Colors.white,
                        gradient: tab == 2
                            ? const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0xFF3989DC),
                                  Color(0xFF1764B5),
                                ],
                              )
                            : null,
                        border: Border.all(
                          color: Colors.white,
                          width: 3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: tab == 2
                                ? const Color(0xFF1764B5).withValues(alpha: .28)
                                : Colors.black.withValues(alpha: .08),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.receipt_long_rounded,
                        color:
                            tab == 2 ? Colors.white : const Color(0xFF171717),
                        size: 27,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Expense',
                      style: TextStyle(
                        color: tab == 2 ? selectedColor : inactiveColor,
                        fontSize: 10.5,
                        fontWeight:
                            tab == 2 ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  const _BottomNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.inactiveColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? selectedColor : inactiveColor;

    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 82,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? selectedIcon : icon,
              color: color,
              size: 26,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 3,
              width: selected ? 56 : 0,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

Future<DateTime?> showMonthYearPicker(BuildContext context, DateTime initial) {
  int selectedYear = initial.year;
  int selectedMonth = initial.month;
  return showDialog<DateTime>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Select month and year'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(
            initialValue: selectedMonth,
            decoration: const InputDecoration(labelText: 'Month'),
            items: List.generate(
                12,
                (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text(
                          DateFormat('MMMM').format(DateTime(2020, i + 1))),
                    )),
            onChanged: (value) {
              if (value != null) setDialogState(() => selectedMonth = value);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: selectedYear,
            decoration: const InputDecoration(labelText: 'Year'),
            items: List.generate(31, (i) => DateTime.now().year - 15 + i)
                .map((year) =>
                    DropdownMenuItem(value: year, child: Text('$year')))
                .toList(),
            onChanged: (value) {
              if (value != null) setDialogState(() => selectedYear = value);
            },
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(
                  dialogContext, DateTime(selectedYear, selectedMonth)),
              child: const Text('Apply')),
        ],
      ),
    ),
  );
}

String _monthKey(String date) {
  final parsed = DateTime.tryParse(date);
  return parsed == null
      ? 'Unknown month'
      : DateFormat('MMMM yyyy').format(parsed);
}

DateTime _monthDate(String date) {
  final parsed = DateTime.tryParse(date);
  return parsed == null ? DateTime(1900) : DateTime(parsed.year, parsed.month);
}

// HOME  (dashboard)
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// IN-APP CATEGORY BUDGET ALERTS
// One alert per category/month at 60%, 70%, 80%, 90%, 100%, and every +10%.
// ---------------------------------------------------------------------------

Future<void> _refreshBudgetAlerts(List<Expense> all, DateTime month) async {
  final budgets = await ExpenseDb.instance.getCategoryBudgets(month);
  if (budgets.isEmpty) return;
  final rows = all.where((e) => _inMonth(e.date, month)).toList();
  final alerts = await ExpenseDb.instance.getBudgetAlerts();
  final keys = alerts.map((e) => (e['alert_key'] ?? '').toString()).toSet();

  for (final category in categories) {
    final budget = budgets[category] ?? 0;
    if (budget <= 0) continue;
    final spent = rows
        .where((e) => e.category == category)
        .fold<double>(0, (sum, e) => sum + e.amount);
    final percent = (spent / budget * 100).floor();
    for (var threshold = 60;
        threshold <= (percent ~/ 10) * 10;
        threshold += 10) {
      final key = '${month.year}-${month.month}|$category|$threshold';
      if (!keys.add(key)) continue;
      alerts.insert(0, {
        'alert_key': key,
        'category': category,
        'month': DateFormat('MMMM yyyy').format(month),
        'threshold': threshold,
        'spent': spent,
        'budget': budget,
        'created_at': DateTime.now().toIso8601String(),
        'read': false,
      });
    }
  }
  if (alerts.length > 100) alerts.removeRange(100, alerts.length);
  await ExpenseDb.instance.saveBudgetAlerts(alerts);
}

class BudgetNotificationsPage extends StatefulWidget {
  const BudgetNotificationsPage({super.key});
  @override
  State<BudgetNotificationsPage> createState() =>
      _BudgetNotificationsPageState();
}

class _BudgetNotificationsPageState extends State<BudgetNotificationsPage> {
  List<Map<String, dynamic>> alerts = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final data = await ExpenseDb.instance.getBudgetAlerts();
    if (mounted) setState(() => alerts = data);
  }

  Future<void> markRead() async {
    for (final a in alerts) {
      a['read'] = true;
    }
    await ExpenseDb.instance.saveBudgetAlerts(alerts);
    if (mounted) setState(() {});
  }

  Future<void> clear() async {
    await ExpenseDb.instance.saveBudgetAlerts([]);
    if (mounted) setState(() => alerts = []);
  }

  @override
  Widget build(BuildContext context) {
    final unread = alerts.where((a) => a['read'] != true).length;
    return Scaffold(
      body: _MintPageBackground(
          child: SafeArea(
              child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
        children: [
          const _MintPageHeader(
              title: 'Notifications',
              subtitle: 'Category budget alerts and spending updates.',
              icon: Icons.notifications_active_rounded),
          if (alerts.isNotEmpty)
            Row(children: [
              Expanded(
                  child: Text('$unread unread alert(s)',
                      style: const TextStyle(color: Color(0xFF596579)))),
              TextButton(
                  onPressed: markRead, child: const Text('Mark all read')),
              IconButton(
                  onPressed: clear,
                  icon: const Icon(Icons.delete_outline_rounded)),
            ]),
          if (alerts.isEmpty)
            const Card(
                child: Padding(
              padding: EdgeInsets.all(22),
              child: Text(
                  'No budget alerts yet. Alerts appear here when a category reaches 60% of its budget.',
                  textAlign: TextAlign.center),
            ))
          else
            ...alerts.map((a) {
              final pct = (a['threshold'] as num).toInt();
              final spent = (a['spent'] as num).toDouble();
              final budget = (a['budget'] as num).toDouble();
              final color = pct >= 100
                  ? Colors.red
                  : pct >= 80
                      ? Colors.deepOrange
                      : const Color(0xFFDA9A16);
              return Card(
                color:
                    a['read'] == true ? Colors.white : const Color(0xFFFFF9E9),
                child: ListTile(
                  leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: .12),
                      child: Icon(Icons.notifications_active_rounded,
                          color: color)),
                  title: Text('${a['category']} budget reached $pct%',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                      '${moneyAuto(spent)} spent of ${moneyAuto(budget)} • ${a['month']}'),
                  trailing: a['read'] == true
                      ? null
                      : const Icon(Icons.circle, size: 9, color: kGreen),
                  onTap: () async {
                    a['read'] = true;
                    await ExpenseDb.instance.saveBudgetAlerts(alerts);
                    if (mounted) setState(() {});
                  },
                ),
              );
            }),
        ],
      ))),
    );
  }
}

class _BudgetComparisonCard extends StatelessWidget {
  final String title; // 'Income' or 'Expense'
  final double budget;
  final double actual;
  final Color actualColor;
  const _BudgetComparisonCard({
    required this.title,
    required this.budget,
    required this.actual,
    required this.actualColor,
  });

  Widget _bar(double value, double maxV, String label, List<Color> colors,
      Color bubble) {
    const chartH = 88.0;
    final h = maxV <= 0 ? 6.0 : math.max(6.0, value / maxV * chartH);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
              color: bubble, borderRadius: BorderRadius.circular(5)),
          child: Text(value > 0 ? moneyAuto(value) : '₹0',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800)),
        ),
        Transform.translate(
          offset: const Offset(0, -3),
          child: Icon(Icons.arrow_drop_down, size: 16, color: bubble),
        ),
        Container(
          width: 64,
          height: h,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
            gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: colors),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF1E88F5);
    final maxV = math.max(budget, actual);
    final ratio = budget <= 0 ? 0.0 : (actual / budget).clamp(0.0, 1.0);
    final percent = budget <= 0 ? 0 : (actual / budget * 100).round();

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFEDF2F4)),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF0B5F5C).withValues(alpha: .08),
              blurRadius: 16,
              offset: const Offset(0, 5))
        ],
      ),
      child: Column(children: [
        Row(children: [
          Icon(Icons.bar_chart_rounded, color: actualColor, size: 30),
          const SizedBox(width: 8),
          Expanded(
              child: Text('$title: Budgeted vs Actual',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: kInk))),
          const Icon(Icons.info_outline, size: 19, color: Color(0xFF6B7280)),
        ]),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // ---- bars
            Expanded(
              flex: 6,
              child: Row(children: [
                const RotatedBox(
                    quarterTurns: 3,
                    child: Text('Amount (₹)',
                        style: TextStyle(fontSize: 11, color: kInk))),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(children: [
                    Container(
                      height: 132,
                      decoration: const BoxDecoration(
                        border: Border(
                          left: BorderSide(color: kInk, width: 1),
                          bottom: BorderSide(color: kInk, width: 1),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _bar(budget, maxV, 'Budgeted',
                              const [Color(0xFF2FA0FF), Color(0xFF1565D8)],
                              blue),
                          _bar(actual, maxV, 'Actual', [
                            Color.lerp(actualColor, Colors.white, .25)!,
                            actualColor
                          ], actualColor),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Text('Budgeted',
                            style: TextStyle(fontSize: 12.5, color: kInk)),
                        Text('Actual',
                            style: TextStyle(fontSize: 12.5, color: kInk)),
                      ],
                    ),
                  ]),
                ),
              ]),
            ),
            const VerticalDivider(width: 18, color: Color(0xFFE1E6EA)),
            // ---- donut + legend
            Expanded(
              flex: 4,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 54,
                    height: 54,
                    child: Stack(alignment: Alignment.center, children: [
                      SizedBox(
                        width: 54,
                        height: 54,
                        child: CircularProgressIndicator(
                            value: ratio,
                            strokeWidth: 5,
                            backgroundColor: actualColor.withValues(alpha: .18),
                            color: actualColor),
                      ),
                      Text(budget > 0 ? '$percent%' : '—',
                          style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: kInk)),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Text('of Budgeted\n$title',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                          color: kInk)),
                  const SizedBox(height: 8),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, color: blue),
                    const SizedBox(width: 5),
                    const Text('Budgeted', style: TextStyle(fontSize: 11.5)),
                  ]),
                  const SizedBox(height: 3),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, color: actualColor),
                    const SizedBox(width: 5),
                    const Text('Actual  ', style: TextStyle(fontSize: 11.5)),
                  ]),
                ],
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class HomePage extends StatefulWidget {
  final VoidCallback onAdd;
  final VoidCallback onAddIncome;
  final VoidCallback onOpenRecent;
  final VoidCallback onOpenInsights;
  final VoidCallback onOpenReport;
  final VoidCallback onOpenMore;

  const HomePage({
    super.key,
    required this.onAdd,
    required this.onAddIncome,
    required this.onOpenRecent,
    required this.onOpenInsights,
    required this.onOpenReport,
    required this.onOpenMore,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Expense> expenses = [];
  List<Income> incomes = [];
  int unreadBudgetAlerts = 0;
  double incomeBudget = 0;
  double expenseBudget = 0;
  DateTime month = DateTime.now();

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final expenseRows = await ExpenseDb.instance.all();
    final incomeRows = await ExpenseDb.instance.allIncomes();
    final savedIncomeBudget = await ExpenseDb.instance.getIncomeBudget(month);
    final categoryBudgets = await ExpenseDb.instance.getCategoryBudgets(month);
    final savedExpenseBudget =
        categoryBudgets.values.fold<double>(0, (a, b) => a + b);
    await _refreshBudgetAlerts(expenseRows, DateTime(month.year, month.month));
    final savedAlerts = await ExpenseDb.instance.getBudgetAlerts();
    final unread = savedAlerts.where((a) => a['read'] != true).length;
    if (mounted) {
      setState(() {
        expenses = expenseRows;
        incomes = incomeRows;
        unreadBudgetAlerts = unread;
        incomeBudget = savedIncomeBudget;
        expenseBudget = savedExpenseBudget;
      });
    }
  }

  List<Expense> get monthExpenses =>
      expenses.where((e) => _inMonth(e.date, month)).toList();

  List<Income> get monthIncomes =>
      incomes.where((e) => _inMonth(e.date, month)).toList();

  Future<void> pickMonth() async {
    final selected = await showMonthYearPicker(context, month);
    if (selected != null) {
      setState(() => month = DateTime(selected.year, selected.month));
      await _refreshBudgetAlerts(expenses, month);
      final value = await ExpenseDb.instance.getIncomeBudget(month);
      final categoryBudgets =
          await ExpenseDb.instance.getCategoryBudgets(month);
      final expenseValue =
          categoryBudgets.values.fold<double>(0, (a, b) => a + b);
      if (mounted)
        setState(() {
          incomeBudget = value;
          expenseBudget = expenseValue;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final monthExpense =
        monthExpenses.fold<double>(0, (sum, e) => sum + e.amount);
    final monthIncome =
        monthIncomes.fold<double>(0, (sum, e) => sum + e.amount);

    final panelDecoration = BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFEDF2F4)),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF0B5F5C).withValues(alpha: .08),
          blurRadius: 16,
          offset: const Offset(0, 5),
        ),
      ],
    );

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFF0FAF7),
            Color(0xFFF7FCFA),
            Color(0xFFFFFFFF),
          ],
        ),
      ),
      child: RefreshIndicator(
        onRefresh: load,
        edgeOffset: top + 20,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // -------------------------------------------------- header
            ClipPath(
              clipper: const BottomWaveClipper(depth: 30),
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF0A566C),
                      Color(0xFF0A8087),
                      Color(0xFF16BDB5),
                    ],
                  ),
                ),
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: CustomPaint(painter: HeaderWavesPainter()),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(18, top + 12, 18, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Title row: logo, title, bell, profile
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFF9BE15D),
                                      Color(0xFF3FBF6B),
                                    ],
                                  ),
                                ),
                                child: const Icon(
                                  Icons.account_balance_wallet_rounded,
                                  color: kTealDark,
                                  size: 27,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Expense Tracker',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 25,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              _HeaderIconButton(
                                icon: Icons.notifications_none_rounded,
                                showDot: kShowBellDot,
                                onTap: widget.onOpenRecent,
                              ),
                              const SizedBox(width: 6),
                              _HeaderIconButton(
                                icon: Icons.account_circle_outlined,
                                size: 33,
                                onTap: widget.onOpenMore,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Greeting and slogan
                          Text(
                            'Hello, $userName! 👋',
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const _SloganLine(),

                          const SizedBox(height: 13),

                          // Month selector sits below the greeting, as in the reference.
                          InkWell(
                            onTap: pickMonth,
                            borderRadius: BorderRadius.circular(30),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(30),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: .12),
                                    blurRadius: 9,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.calendar_month_rounded,
                                    color: kInk,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 9),
                                  Text(
                                    DateFormat('MMM yyyy').format(month),
                                    style: const TextStyle(
                                      color: kInk,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: kInk,
                                    size: 22,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ------------------------------------ income / expense totals
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: _SummaryAmountCard(
                      title: 'Total Income',
                      amount: monthIncome,
                      color: kIncomeGreen,
                      icon: Icons.savings_rounded,
                      badge: Icons.trending_up_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SummaryAmountCard(
                      title: 'Total Expense',
                      amount: monthExpense,
                      color: kExpenseRed,
                      icon: Icons.receipt_long_outlined,
                    ),
                  ),
                ],
              ),
            ),

            // ----------------------------------- budget vs actual overview
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _BudgetComparisonCard(
                    title: 'Income',
                    budget: incomeBudget,
                    actual: monthIncome,
                    actualColor: kIncomeGreen,
                  ),
                  const SizedBox(height: 9),
                  _BudgetComparisonCard(
                    title: 'Expense',
                    budget: expenseBudget,
                    actual: monthExpense,
                    actualColor: kExpenseRed,
                  ),
                ],
              ),
            ),

            // ------------------------------------------- quick actions
            CustomPaint(
              painter: const _QuickActionsWavePainter(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          color: Color(0xFF22C55E),
                          size: 32,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Quick Actions',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            color: kInk,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _CompactQuickAction(
                            label: 'Add Income',
                            icon: Icons.add_rounded,
                            color: const Color(0xFF22A34A),
                            filledBadge: true,
                            onTap: widget.onAddIncome,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _CompactQuickAction(
                            label: 'Add Expense',
                            icon: Icons.remove_rounded,
                            color: const Color(0xFFEF4A3A),
                            filledBadge: true,
                            onTap: widget.onAdd,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _CompactQuickAction(
                            label: 'Insights',
                            icon: Icons.bar_chart_rounded,
                            color: const Color(0xFF2F80ED),
                            onTap: widget.onOpenInsights,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _CompactQuickAction(
                            label: 'Report',
                            icon: Icons.description_rounded,
                            color: const Color(0xFF7B3FE4),
                            onTap: widget.onOpenReport,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Track • Control • Save Your Money" with green dot separators.
class _SloganLine extends StatelessWidget {
  const _SloganLine();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: Colors.white,
      fontSize: 15,
      fontWeight: FontWeight.w600,
      letterSpacing: .2,
    );

    Widget dot() => Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          decoration: const BoxDecoration(
            color: Color(0xFF7CE38B),
            shape: BoxShape.circle,
          ),
        );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Track', style: style),
        dot(),
        const Text('Control', style: style),
        dot(),
        const Text('Save', style: style),
      ],
    );
  }
}

/// White icon button used in the Home header (bell, profile).
class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool showDot;
  final double size;

  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    this.showDot = false,
    this.size = 30,
  });

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, color: Colors.white, size: size),
            if (showDot)
              Positioned(
                top: 6,
                right: 8,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF3B30),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF0A7C86),
                      width: 1.3,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Faint teal wave behind the Quick Actions section.
class _QuickActionsWavePainter extends CustomPainter {
  const _QuickActionsWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF19C3B5).withValues(alpha: .16),
          const Color(0xFF19C3B5).withValues(alpha: .03),
        ],
      ).createShader(Offset.zero & size);

    final path = Path()
      // Top edge of the wave
      ..moveTo(0, size.height * .35)
      ..cubicTo(
        size.width * .28,
        size.height * .20,
        size.width * .62,
        size.height * .48,
        size.width,
        size.height * .30,
      )

      // Bottom edge of the wave
      ..lineTo(size.width, size.height * .48)
      ..cubicTo(
        size.width * .65,
        size.height * .62,
        size.width * .30,
        size.height * .38,
        0,
        size.height * .52,
      )
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Map<String, double> _incomeSourceBreakdown(List<Income> rows) {
  final totals = <String, double>{};
  for (final income in rows) {
    final source =
        income.source.trim().isEmpty ? 'Other' : income.source.trim();
    totals[source] = (totals[source] ?? 0) + income.amount;
  }
  final sorted = totals.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  if (sorted.length <= 4) return {for (final e in sorted) e.key: e.value};

  final result = <String, double>{};
  for (final e in sorted.take(3)) {
    result[e.key] = e.value;
  }
  result['Other'] = sorted.skip(3).fold<double>(0, (sum, e) => sum + e.value);
  return result;
}

class _HoverLift extends StatefulWidget {
  final Widget child;
  const _HoverLift({required this.child});

  @override
  State<_HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<_HoverLift> {
  bool hovering = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => hovering = true),
      onExit: (_) => setState(() => hovering = false),
      child: AnimatedScale(
        scale: hovering ? 1.015 : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: hovering
                ? [
                    BoxShadow(
                        color: kTealDark.withValues(alpha: .13),
                        blurRadius: 18,
                        offset: const Offset(0, 7))
                  ]
                : const [],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _MonthlyBreakdownPieChart extends StatelessWidget {
  final String title;
  final Map<String, double> values;
  final Map<String, Color> colorByKey;
  final List<Color> fallbackColors;
  final Color accent;

  const _MonthlyBreakdownPieChart({
    required this.title,
    required this.values,
    required this.colorByKey,
    required this.fallbackColors,
    required this.accent,
  });

  String _percent(double value, double total) {
    if (total <= 0) return '0%';
    final pct = value / total * 100;
    final rounded = double.parse(pct.toStringAsFixed(1));
    return rounded == rounded.roundToDouble()
        ? '${rounded.toStringAsFixed(0)}%'
        : '${rounded.toStringAsFixed(1)}%';
  }

  @override
  Widget build(BuildContext context) {
    final allEntries = values.entries.toList();
    final entries = allEntries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalValue =
        entries.fold<double>(0, (sum, entry) => sum + entry.value);

    Color colorFor(String key) {
      final fixed = colorByKey[key];
      if (fixed != null) return fixed;
      final index = allEntries.indexWhere((entry) => entry.key == key);
      if (index < 0 || fallbackColors.isEmpty) return accent;
      return fallbackColors[index % fallbackColors.length];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: kInk,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        LayoutBuilder(
          builder: (context, constraints) {
            final donutSize = math.min(constraints.maxWidth * .46, 78.0);
            final ring = donutSize * .21;
            final hole = donutSize / 2 - ring;

            final sections = entries.isEmpty
                ? [
                    PieChartSectionData(
                      value: 1,
                      color: const Color(0xFFE7EDF0),
                      radius: ring,
                      showTitle: false,
                    ),
                  ]
                : entries
                    .map((entry) => PieChartSectionData(
                          value: entry.value,
                          color: colorFor(entry.key),
                          radius: ring,
                          showTitle: false,
                        ))
                    .toList();

            final donut = SizedBox(
              width: donutSize,
              height: donutSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sections: sections,
                      centerSpaceRadius: hole,
                      sectionsSpace: 1.5,
                      startDegreeOffset: -90,
                      pieTouchData: PieTouchData(enabled: false),
                    ),
                  ),
                  SizedBox(
                    width: hole * 1.8,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            totalValue <= 0
                                ? '₹0'
                                : totalValue >= 100000
                                    ? shortMoney(totalValue)
                                    : moneyAuto(totalValue),
                            style: const TextStyle(
                              color: kInk,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const Text(
                            'Total',
                            style: TextStyle(
                              color: Color(0xFF4B5563),
                              fontSize: 9,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );

            final legend = entries.isEmpty
                ? const Text(
                    'No records yet',
                    style: TextStyle(fontSize: 10, color: Colors.black45),
                  )
                : LayoutBuilder(
                    builder: (context, lc) {
                      // The rows keep one line like the design; on narrow
                      // phones the whole legend scales down slightly.
                      final designWidth = math.max(lc.maxWidth, 96.0);
                      return FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: designWidth,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final entry in entries)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: colorFor(entry.key),
                                          borderRadius:
                                              BorderRadius.circular(2.5),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          entry.key,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            color: kInk,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _percent(entry.value, totalValue),
                                        maxLines: 1,
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          color: kInk,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  );

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                donut,
                const SizedBox(width: 8),
                Expanded(child: legend),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Quick action tile: a soft gradient card with a coloured icon.
/// [filledBadge] draws the icon in a solid rounded square (Add Income /
/// Add Expense); otherwise the icon is drawn on its own.
class _CompactQuickAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool filledBadge;
  final VoidCallback onTap;

  const _CompactQuickAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.filledBadge = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          height: 84,
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(Colors.white, color, .10)!,
                Color.lerp(Colors.white, color, .22)!,
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white, width: 2.4),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: .18),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (filledBadge)
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: Colors.white, size: 25),
                )
              else
                SizedBox(
                  height: 34,
                  child: Icon(icon, color: color, size: 32),
                ),
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  label.replaceFirst(' ', '\n'),
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: kInk,
                    fontSize: 11.5,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soft wave along the bottom of the summary cards.
class _CardWavePainter extends CustomPainter {
  final Color color;
  const _CardWavePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: .20);
    final path = Path()
      ..moveTo(0, size.height * .86)
      ..cubicTo(
        size.width * .30,
        size.height * 1.00,
        size.width * .62,
        size.height * .62,
        size.width,
        size.height * .70,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CardWavePainter old) => old.color != color;
}

/// Summary card: big icon on the left, title and amount on the right.
class _SummaryAmountCard extends StatelessWidget {
  final String title;
  final double amount;
  final Color color;
  final IconData icon;
  final IconData? badge;

  const _SummaryAmountCard({
    required this.title,
    required this.amount,
    required this.color,
    required this.icon,
    this.badge,
  });

  @override
  Widget build(BuildContext context) => _HoverLift(
        child: Container(
          height: 112,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(Colors.white, color, .06)!,
                Color.lerp(Colors.white, color, .19)!,
              ],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.white, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: .17),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _CardWavePainter(color)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 12, 11, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: .10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(icon, color: color, size: 24),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: kInk,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Padding(
                      padding: const EdgeInsets.only(left: 1),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          moneyAuto(amount),
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                            color: color,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _ChartEntry {
  final String date;
  final double amount;
  const _ChartEntry(this.date, this.amount);
}

List<double> _lastSixMonths(List<_ChartEntry> entries, DateTime current) {
  final months =
      List.generate(6, (i) => DateTime(current.year, current.month - (5 - i)));
  return months
      .map((m) => entries
          .where((e) => _inMonth(e.date, m))
          .fold<double>(0, (sum, e) => sum + e.amount))
      .toList();
}

/// Line chart with a "Dec ₹35,000" callout above the latest month.
class _MonthlyMiniChart extends StatelessWidget {
  final String title;
  final Color color;
  final List<double> values;
  final DateTime currentMonth;

  const _MonthlyMiniChart({
    required this.title,
    required this.color,
    required this.values,
    required this.currentMonth,
  });

  // Compact plot area: no Y-axis labels or oversized callout area.
  static const double _bottomReserved = 22;
  static const double _topPad = 36;
  static const double _rightPad = 5;

  /// A round axis step (1, 2, 2.5, 5 x 10^n) so the y-axis reads 0, 10K, 20K...
  static double _niceStep(double maxValue) {
    if (maxValue <= 0) return 25;
    final target = maxValue * 1.08 / 4;
    final mag = math.pow(10, (math.log(target) / math.ln10).floor()).toDouble();
    final n = target / mag;
    final factor = n <= 1
        ? 1
        : n <= 2
            ? 2
            : n <= 2.5
                ? 2.5
                : n <= 5
                    ? 5
                    : 10;
    return (factor * mag).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final maxValue =
        values.fold<double>(0, (a, b) => math.max(a, b).toDouble());
    final step = _niceStep(maxValue);
    final chartMax = step * 4;
    final labels = List.generate(
      6,
      (i) => DateFormat('MMM')
          .format(DateTime(currentMonth.year, currentMonth.month - (5 - i))),
    );
    final lastValue = values.isEmpty ? 0.0 : values.last;

    return SizedBox(
      height: 166,
      child: LayoutBuilder(
        builder: (context, c) {
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // Title with coloured bar
              Positioned(
                left: 0,
                top: 0,
                right: 0,
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 21,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$title Trend',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Chart
              Positioned.fill(
                child: Padding(
                  padding:
                      const EdgeInsets.only(top: _topPad, right: _rightPad),
                  child: LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: 5,
                      minY: 0,
                      maxY: chartMax,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: _bottomReserved,
                            interval: 1,
                            getTitlesWidget: (value, meta) {
                              final i = value.toInt();
                              if (i < 0 || i >= labels.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  labels[i],
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    color: Color(0xFF1F2937),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineTouchData: LineTouchData(
                        enabled: true,
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipItems: (spots) => spots.map((spot) {
                            final label = labels[spot.x.toInt()];
                            return LineTooltipItem(
                              '$label\n${moneyAuto(spot.y)}',
                              const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: values
                              .asMap()
                              .entries
                              .map((e) => FlSpot(e.key.toDouble(), e.value))
                              .toList(),
                          isCurved: true,
                          curveSmoothness: .22,
                          preventCurveOverShooting: true,
                          color: color,
                          barWidth: 2.6,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: true,
                            getDotPainter: (spot, percent, bar, index) =>
                                FlDotCirclePainter(
                              radius: 3.2,
                              color: color,
                              strokeWidth: 0,
                              strokeColor: color,
                            ),
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                color.withValues(alpha: .26),
                                color.withValues(alpha: .02),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class IncomePage extends StatefulWidget {
  final ValueChanged<Widget> onOpen;
  final int refreshKey;
  const IncomePage({super.key, required this.onOpen, required this.refreshKey});
  @override
  State<IncomePage> createState() => _IncomePageState();
}

class _IncomePageState extends State<IncomePage> {
  List<Income> incomes = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant IncomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) load();
  }

  Future<void> load() async {
    final rows = await ExpenseDb.instance.allIncomes();
    if (mounted) setState(() => incomes = rows);
  }

  @override
  Widget build(BuildContext context) {
    final split = _incomeSourceBreakdown(incomes).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      color: const Color(0xFFF1FAF6),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            const Text(
              'Income',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w900,
                color: kInk,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Choose what you want to do.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 22),

            // Income split chart - placed at the top as in the selected design.
            _SplitBarChart(
              title: 'Income Split (By Source)',
              entries: split,
              barColor: const Color(0xFF2585E8),
              emptyMessage: 'Add income records to see your source split.',
            ),
            const SizedBox(height: 14),

            _ExpenseOption(
              icon: Icons.add_rounded,
              color: kGreen,
              title: 'Add Income',
              subtitle: 'Record money you receive',
              tap: () => widget.onOpen(const AddIncomePage()),
            ),
            _ExpenseOption(
              icon: Icons.savings_outlined,
              color: const Color(0xFF2563EB),
              title: 'Income Transactions',
              subtitle: 'View and manage your income records',
              tap: () => widget.onOpen(const IncomeTransactionsPage()),
            ),
          ],
        ),
      ),
    );
  }
}

class IncomeTransactionsPage extends StatefulWidget {
  const IncomeTransactionsPage({super.key});
  @override
  State<IncomeTransactionsPage> createState() => _IncomeTransactionsPageState();
}

class _IncomeTransactionsPageState extends State<IncomeTransactionsPage> {
  List<Income> incomes = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final rows = await ExpenseDb.instance.allIncomes();
    if (mounted) setState(() => incomes = rows);
  }

  @override
  Widget build(BuildContext context) {
    final sorted = [...incomes]..sort((a, b) =>
        DateTime.tryParse(b.date)
            ?.compareTo(DateTime.tryParse(a.date) ?? DateTime(1900)) ??
        0);
    final groups = <String, List<Income>>{};
    for (final item in sorted) {
      groups.putIfAbsent(_monthKey(item.date), () => []).add(item);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        DateTime parse(String v) {
          try {
            return DateFormat('MMMM yyyy').parse(v);
          } catch (_) {
            return DateTime(1900);
          }
        }

        return parse(b).compareTo(parse(a));
      });
    return Scaffold(
        body: _MintPageBackground(
            child: SafeArea(
                child: ListView(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
      children: [
        const _MintPageHeader(
            title: 'Income Transactions',
            subtitle: 'Review and manage your received money.',
            icon: Icons.savings_rounded),
        if (sorted.isEmpty)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No income records yet.')))
        else
          for (final monthName in keys) ...[
            Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                    color: const Color(0xFFEAF5F1),
                    borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Expanded(
                      child: Text(monthName,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: kInk))),
                  Text(
                      moneyAuto(groups[monthName]!
                          .fold<double>(0, (sum, e) => sum + e.amount)),
                      style: const TextStyle(
                          color: kGreenDark, fontWeight: FontWeight.w900))
                ])),
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18)),
                child: Column(children: [
                  for (int i = 0; i < groups[monthName]!.length; i++) ...[
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                            backgroundColor: Color(0xFFE2F5EC),
                            child:
                                Icon(Icons.savings_rounded, color: kGreenDark)),
                        title: Text(groups[monthName]![i].source,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                            '${DateFormat('dd MMM yyyy').format(DateTime.parse(groups[monthName]![i].date))}${groups[monthName]![i].note.isEmpty ? '' : ' • ${groups[monthName]![i].note}'}'),
                        trailing: Text(
                            '+ ${moneyAuto(groups[monthName]![i].amount)}',
                            style: const TextStyle(
                                color: kGreenDark,
                                fontWeight: FontWeight.w800)),
                        onLongPress: () async {
                          final id = groups[monthName]![i].id;
                          if (id != null)
                            await ExpenseDb.instance.deleteIncome(id);
                          await load();
                        }),
                    if (i != groups[monthName]!.length - 1)
                      const Divider(height: 1),
                  ]
                ])),
          ],
      ],
    ))));
  }
}

class AddIncomePage extends StatefulWidget {
  const AddIncomePage({super.key});
  @override
  State<AddIncomePage> createState() => _AddIncomePageState();
}

class _AddIncomePageState extends State<AddIncomePage> {
  static const sources = [
    'Salary',
    'Business',
    'Freelance',
    'FD Interest',
    'Other'
  ];
  DateTime date = DateTime.now();
  String? source;
  final amount = TextEditingController();
  final note = TextEditingController();
  bool saving = false;

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final value = double.tryParse(amount.text.trim().replaceAll(',', ''));
    if (source == null || value == null || value <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Choose an income source and enter a valid amount.')));
      return;
    }
    setState(() => saving = true);
    await ExpenseDb.instance.addIncome(Income(
        date: DateFormat('yyyy-MM-dd').format(date),
        source: source!,
        amount: value,
        note: note.text.trim()));
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: _MintPageBackground(
            child: SafeArea(
                child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
          children: [
            const _MintPageHeader(
                title: 'Add Income',
                subtitle: 'Record money received and track your income.',
                icon: Icons.savings_rounded),
            _fieldLabel('Date', Icons.calendar_month_outlined),
            OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100));
                  if (picked != null) setState(() => date = picked);
                },
                icon: const Icon(Icons.calendar_today_rounded),
                label: Text(DateFormat('dd MMM yyyy').format(date))),
            const SizedBox(height: 14),
            _fieldLabel('Income Source', Icons.category_outlined),
            DropdownButtonFormField<String>(
                initialValue: source,
                hint: const Text('Choose income source'),
                decoration: _decoration('Select source'),
                items: sources
                    .map((x) => DropdownMenuItem(
                          value: x,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_incomeSourceIcon(x),
                                  size: 20, color: kGreenDark),
                              const SizedBox(width: 10),
                              Text(x),
                            ],
                          ),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => source = v)),
            const SizedBox(height: 14),
            _fieldLabel('Amount', Icons.currency_rupee_rounded),
            TextField(
                controller: amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: _decoration('Enter income amount').copyWith(
                    prefixIcon: const Icon(Icons.currency_rupee_rounded))),
            const SizedBox(height: 14),
            _fieldLabel('Description', Icons.edit_note_rounded, optional: true),
            TextField(
                controller: note,
                maxLines: 2,
                decoration: _decoration('Add a note (Optional)')),
            const SizedBox(height: 24),
            _GreenButton(
                label: saving ? 'Saving...' : 'Save Income',
                icon: Icons.check_rounded,
                onTap: saving ? () {} : save),
          ],
        ))),
      );
}

class MorePage extends StatelessWidget {
  final ValueChanged<Widget> onOpen;
  final VoidCallback onChanged;
  final VoidCallback onBack;
  const MorePage(
      {super.key,
      required this.onOpen,
      required this.onChanged,
      required this.onBack});

  @override
  Widget build(BuildContext context) => _MintPageBackground(
          child: SafeArea(
              child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Material(
              color: Colors.white,
              elevation: 1.5,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onBack,
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(Icons.arrow_back_rounded, color: kInk, size: 26),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text('More',
              style: TextStyle(
                  fontSize: 30, fontWeight: FontWeight.w900, color: kInk)),
          const SizedBox(height: 6),
          const Text('Manage your app data and\npreferences.',
              style:
                  TextStyle(color: Color(0xFF4B5563), fontSize: 15, height: 1.3)),
          const SizedBox(height: 20),
          _ExpenseOption(
              icon: Icons.track_changes_rounded,
              color: const Color(0xFF7B3FE4),
              title: 'Set Budgets',
              subtitle:
                  'Set monthly budget for income and\nexpense (${categories.length} categories)',
              tap: () => onOpen(const SetCategoryBudgetsPage())),
          _ExpenseOption(
              icon: Icons.category_rounded,
              color: kGreen,
              title: 'Manage Categories',
              subtitle: 'Add, rename or remove\ncategories and subcategories',
              tap: () => onOpen(const CategoryManagerPage())),
          _ExpenseOption(
              icon: Icons.description_rounded,
              color: const Color(0xFF6D4AE0),
              title: 'Reports',
              subtitle: 'Open the reports section',
              tap: () => onOpen(const ReportPage())),
          _ExpenseOption(
              icon: Icons.notifications_none_rounded,
              color: const Color(0xFFF59E0B),
              title: 'Control Settings',
              subtitle: 'Alerts, limits and budget control',
              tap: () => onOpen(const BudgetNotificationsPage())),
          _ExpenseOption(
              icon: Icons.delete_outline_rounded,
              color: const Color(0xFFE5322D),
              title: 'Delete All Data',
              subtitle: 'Permanently delete all records',
              tap: () async {
                final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                          title: const Text('Delete all data?'),
                          content: const Text(
                              'This permanently deletes all expense records, income records, budgets and budget alerts. This cannot be undone.'),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel')),
                            FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: Colors.red),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Delete')),
                          ],
                        ));
                if (ok == true && context.mounted) {
                  await ExpenseDb.instance.clearAllData();
                  onChanged();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('All financial data deleted.')));
                  }
                }
              }),
        ],
      )));
}

// Dialog-owned controller: Flutter can finish the route's reverse animation
// before this widget is disposed, so the TextField never sees a disposed controller.
class _ExpenseTextInputDialog extends StatefulWidget {
  final String title;
  final String initialValue;
  final String? hintText;
  final String? prefixText;
  final bool numeric;

  const _ExpenseTextInputDialog({
    required this.title,
    this.initialValue = '',
    this.hintText,
    this.prefixText,
    this.numeric = false,
  });

  @override
  State<_ExpenseTextInputDialog> createState() =>
      _ExpenseTextInputDialogState();
}

class _ExpenseTextInputDialogState extends State<_ExpenseTextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          hintText: widget.hintText,
          prefixText: widget.prefixText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final value = _controller.text.trim();
            if (widget.numeric) {
              final parsed = double.tryParse(value.replaceAll(',', ''));
              if (value.isNotEmpty && (parsed == null || parsed < 0)) {
                return;
              }
              Navigator.of(context).pop<double>(
                value.isEmpty ? 0.0 : parsed!,
              );
            } else {
              Navigator.of(context).pop<String>(value);
            }
          },
          child: Text(widget.numeric ? 'OK' : 'Save'),
        ),
      ],
    );
  }
}

class SetCategoryBudgetsPage extends StatefulWidget {
  const SetCategoryBudgetsPage({super.key});
  @override
  State<SetCategoryBudgetsPage> createState() => _SetCategoryBudgetsPageState();
}

class _SetCategoryBudgetsPageState extends State<SetCategoryBudgetsPage> {
  final DateTime month = DateTime.now();
  int tab = 0; // 0 = Expense Budget, 1 = Income Budget
  final Map<String, double> values = {};
  double income = 0;
  bool loading = true, saving = false;

  static const _blue = Color(0xFF1976F2);
  static const _catColors = {
    'Needs': Color(0xFFE5322D),
    'Wants': Color(0xFFF59E0B),
    'Culture': Color(0xFF16A34A),
    'Unexpected': Color(0xFFE5322D),
  };

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final saved = await ExpenseDb.instance.getCategoryBudgets(month);
    final inc = await ExpenseDb.instance.getIncomeBudget(month);
    if (!mounted) return;
    setState(() {
      values
        ..clear()
        ..addAll({for (final c in categories) c: saved[c] ?? 0});
      income = inc;
      loading = false;
    });
  }

  Future<double?> _editDialog(String name, double current) {
    return showDialog<double>(
      context: context,
      useRootNavigator: true,
      builder: (_) => _ExpenseTextInputDialog(
        title: '$name budget',
        initialValue: current > 0 ? current.toStringAsFixed(0) : '',
        numeric: true,
        prefixText: '₹ ',
        hintText: '0',
      ),
    );
  }

  Future<void> save() async {
    if (saving || loading) return;
    setState(() => saving = true);
    try {
      await ExpenseDb.instance.setCategoryBudgets(month, Map<String, double>.from(values));
      await ExpenseDb.instance.setIncomeBudget(month, income);
      final allExpenses = await ExpenseDb.instance.all();
      await _refreshBudgetAlerts(allExpenses, month);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Budgets saved successfully.')),
      );
    } catch (error, stackTrace) {
      debugPrint('Budget save failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save budgets. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _tabButton(String label, int index) {
    final selected = tab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => tab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? _blue : Colors.transparent,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Text(label,
              style: TextStyle(
                  color: selected ? Colors.white : kInk,
                  fontWeight: FontWeight.w700,
                  fontSize: 14)),
        ),
      ),
    );
  }

  Widget _row(IconData icon, Color color, String name, double amount,
      VoidCallback onEdit) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: const Color(0xFFF3F6F8),
          borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(icon, color: color, size: 26),
        const SizedBox(width: 12),
        Expanded(
            child: Text(name,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 16, color: kInk))),
        Text(moneyAuto(amount),
            style: const TextStyle(
                fontWeight: FontWeight.w900, fontSize: 16, color: kInk)),
        const SizedBox(width: 10),
        InkResponse(
            onTap: onEdit,
            child: const Icon(Icons.edit_rounded, color: _blue, size: 20)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: _MintPageBackground(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: Column(children: [
                Row(children: [
                  Material(
                    color: Colors.white,
                    elevation: 1.5,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context),
                      child: const Padding(
                        padding: EdgeInsets.all(9),
                        child: Icon(Icons.arrow_back_rounded,
                            color: kInk, size: 22),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Set Budgets',
                      style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: kInk)),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFDDE6EA)),
                  ),
                  child: Row(children: [
                    _tabButton('Expense Budget', 0),
                    _tabButton('Income Budget', 1),
                  ]),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: loading
                      ? const Center(child: CircularProgressIndicator())
                      : SingleChildScrollView(
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border:
                                  Border.all(color: const Color(0xFFE8EEF0)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    tab == 0
                                        ? 'Expense Budget (Monthly)'
                                        : 'Income Budget (Monthly)',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                        color: kInk)),
                                const SizedBox(height: 12),
                                if (tab == 0)
                                  for (final c in categories)
                                    _row(_catIcon(c),
                                        _catColors[c] ?? kTeal, c,
                                        values[c] ?? 0, () async {
                                      final v = await _editDialog(
                                          c, values[c] ?? 0);
                                      if (v != null) {
                                        setState(() => values[c] = v);
                                      }
                                    })
                                else
                                  _row(Icons.savings_rounded, kGreenDark,
                                      'Total Income', income, () async {
                                    final v = await _editDialog(
                                        'Income', income);
                                    if (v != null) setState(() => income = v);
                                  }),
                              ],
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: saving || loading ? null : save,
                    icon: const Icon(Icons.event_available_rounded, size: 20),
                    label: Text(saving ? 'Saving...' : 'Save Changes',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                    style: FilledButton.styleFrom(
                        backgroundColor: _blue,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28))),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

class ReportPage extends StatelessWidget {
  const ReportPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _MintPageBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
            children: const [
              _MintPageHeader(
                title: 'Reports',
                subtitle: 'Your reports section.',
                icon: Icons.description_rounded,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CategoryManagerPage extends StatefulWidget {
  const CategoryManagerPage({super.key});
  @override
  State<CategoryManagerPage> createState() => _CategoryManagerPageState();
}

class _CategoryManagerPageState extends State<CategoryManagerPage> {
  Future<void> _addCategory() async {
    final c = await _textDialog('Add category', 'Category name');
    if (c == null || c.trim().isEmpty || categories.contains(c.trim())) return;
    if (!mounted) return;
    setState(() {
      categories.add(c.trim());
      subcategories[c.trim()] = ['Other'];
    });
    try {
      await ExpenseDb.instance.saveCategorySettings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Category added successfully.')),
        );
      }
    } catch (error, stackTrace) {
      debugPrint('Add category failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the category.')),
        );
      }
    }
  }

  Future<String?> _textDialog(String title, String hint,
      [String initial = '']) {
    return showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => _ExpenseTextInputDialog(
        title: title,
        initialValue: initial,
        hintText: hint,
      ),
    );
  }

  Future<void> _renameCategory(String oldName) async {
    final value =
        await _textDialog('Rename category', 'Category name', oldName);
    if (!mounted || value == null ||
        value.isEmpty ||
        (value != oldName && categories.contains(value))) return;
    await ExpenseDb.instance.renameExpenseCategory(oldName, value);
    setState(() {
      final index = categories.indexOf(oldName);
      categories[index] = value;
      subcategories[value] = subcategories.remove(oldName) ?? ['Other'];
    });
    await ExpenseDb.instance.saveCategorySettings();
  }

  Future<void> _addSubcategory(String category) async {
    final value = await _textDialog('Add subcategory', 'Subcategory name');
    if (!mounted || value == null ||
        value.isEmpty ||
        subcategories[category]!.contains(value)) return;
    setState(() => subcategories[category]!.add(value));
    await ExpenseDb.instance.saveCategorySettings();
  }

  Future<void> _renameSubcategory(String category, String oldName) async {
    final value =
        await _textDialog('Rename subcategory', 'Subcategory name', oldName);
    if (!mounted || value == null ||
        value.isEmpty ||
        subcategories[category]!.contains(value)) return;
    await ExpenseDb.instance.renameExpenseSubcategory(category, oldName, value);
    setState(() {
      final list = subcategories[category]!;
      list[list.indexOf(oldName)] = value;
    });
    await ExpenseDb.instance.saveCategorySettings();
  }

  Future<void> _deleteSubcategory(String category, String sub) async {
    if (subcategories[category]!.length <= 1) return;
    setState(() => subcategories[category]!.remove(sub));
    await ExpenseDb.instance.saveCategorySettings();
  }

  Future<void> _deleteCategory(String category) async {
    if (categories.length <= 1) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Delete category?'),
                content: Text(
                    'Delete "$category" from the category list? Existing transactions keep their saved category text.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete')),
                ]));
    if (!mounted || ok != true) return;
    setState(() {
      categories.remove(category);
      subcategories.remove(category);
    });
    await ExpenseDb.instance.saveCategorySettings();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: _MintPageBackground(
            child: SafeArea(
                child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          children: [
            const _MintPageHeader(
                title: 'Manage Categories',
                subtitle:
                    'Customize categories and subcategories for your expenses.',
                icon: Icons.category_rounded),
            Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                    onPressed: _addCategory,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Category'))),
            const SizedBox(height: 10),
            ...categories.map((category) => Card(
                color: Colors.white,
                child: ExpansionTile(
                  leading: Icon(_catIcon(category),
                      color: categoryColors[category] ?? kGreen),
                  title: Text(category,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                      '${subcategories[category]?.length ?? 0} subcategories'),
                  children: [
                    Wrap(spacing: 4, children: [
                      TextButton(
                          onPressed: () => _renameCategory(category),
                          child: const Text('Rename')),
                      TextButton(
                          onPressed: () => _deleteCategory(category),
                          child: const Text('Delete category')),
                      TextButton.icon(
                          onPressed: () => _addSubcategory(category),
                          icon: const Icon(Icons.add),
                          label: const Text('Add subcategory')),
                    ]),
                    ...(subcategories[category] ?? []).map((sub) => ListTile(
                          dense: true,
                          title: Text(sub),
                          trailing: Wrap(children: [
                            IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () =>
                                    _renameSubcategory(category, sub)),
                            IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.red),
                                onPressed: () =>
                                    _deleteSubcategory(category, sub)),
                          ]),
                        )),
                  ],
                ))),
          ],
        ))),
      );
}

// ---------------------------------------------------------------------------
// EXPENSE TAB  (4 simple rectangle boxes)
// ---------------------------------------------------------------------------

class ExpensePage extends StatefulWidget {
  final ValueChanged<Widget> onOpen;
  final int refreshKey;

  const ExpensePage({
    super.key,
    required this.onOpen,
    required this.refreshKey,
  });

  @override
  State<ExpensePage> createState() => _ExpensePageState();
}

class _ExpensePageState extends State<ExpensePage> {
  List<Expense> expenses = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant ExpensePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) load();
  }

  Future<void> load() async {
    final rows = await ExpenseDb.instance.all();
    if (mounted) setState(() => expenses = rows);
  }

  @override
  Widget build(BuildContext context) {
    final totals = <String, double>{};
    for (final expense in expenses) {
      totals[expense.category] =
          (totals[expense.category] ?? 0) + expense.amount;
    }
    final split = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      color: const Color(0xFFF1FAF6),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            const Text(
              'Expense',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w900,
                color: kInk,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Choose what you want to do.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 22),

            // Expense split chart - placed at the top as in the selected design.
            _SplitBarChart(
              title: 'Expense Split (By Category)',
              entries: split,
              barColor: const Color(0xFFEF4A3A),
              useCategoryColors: true,
              emptyMessage: 'Add expense records to see your category split.',
            ),
            const SizedBox(height: 14),

            _ExpenseOption(
              icon: Icons.add_rounded,
              color: kGreen,
              title: 'Add Expense',
              subtitle: 'Enter an expense manually',
              tap: () => widget.onOpen(const AddExpensePage()),
            ),
            _ExpenseOption(
              icon: Icons.cloud_upload_outlined,
              color: const Color(0xFFF97316),
              title: 'File Upload',
              subtitle: 'Auto-import PDF, CSV or Excel statement',
              tap: () => widget.onOpen(const ImportPage()),
            ),
            _ExpenseOption(
              icon: Icons.receipt_long_outlined,
              color: const Color(0xFF2563EB),
              title: 'Recent Transactions',
              subtitle: 'View and manage your expenses',
              tap: () => widget.onOpen(const AllTransactionsPage()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact horizontal bar chart used at the top of the Income and Expense tabs.
class _SplitBarChart extends StatelessWidget {
  final String title;
  final List<MapEntry<String, double>> entries;
  final Color barColor;
  final bool useCategoryColors;
  final String emptyMessage;

  const _SplitBarChart({
    required this.title,
    required this.entries,
    required this.barColor,
    required this.emptyMessage,
    this.useCategoryColors = false,
  });

  @override
  Widget build(BuildContext context) {
    final maxValue =
        entries.isEmpty ? 0.0 : entries.map((e) => e.value).reduce(math.max);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.bar_chart_rounded,
                color: useCategoryColors ? const Color(0xFFEF4A3A) : kGreenDark,
                size: 21,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: kInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  emptyMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.black54,
                    fontSize: 12,
                  ),
                ),
              ),
            )
          else
            ...entries.map((entry) {
              final ratio = maxValue <= 0 ? 0.0 : entry.value / maxValue;
              final normalizedKey = entry.key.trim().toLowerCase();

              // Keep each common income source visually distinct.
              // Unknown/custom sources receive a repeatable colour from the palette.
              const incomeSourcePalette = [
                Color(0xFF1677E8),
                Color(0xFF9146D8),
                Color(0xFF35B957),
                Color(0xFF45B8E8),
                Color(0xFFE58A22),
                Color(0xFFE0528B),
              ];
              final sourcePaletteIndex = normalizedKey.isEmpty
                  ? 0
                  : normalizedKey.codeUnits.fold<int>(
                        0,
                        (sum, unit) => sum + unit,
                      ) %
                      incomeSourcePalette.length;

              final color = useCategoryColors
                  ? switch (normalizedKey) {
                      'needs' => const Color(0xFFEF4444),
                      'wants' => const Color(0xFFF59E0B),
                      'culture' => const Color(0xFF22C55E),
                      'unexpected' => const Color(0xFF8B5CF6),
                      _ => barColor,
                    }
                  : switch (normalizedKey) {
                      'salary' => const Color(0xFF1677E8),
                      'freelance' => const Color(0xFF9146D8),
                      'investment' => const Color(0xFF35B957),
                      'other' => const Color(0xFF45B8E8),
                      'business' => const Color(0xFFE58A22),
                      'fd interest' => const Color(0xFF35B957),
                      _ => incomeSourcePalette[sourcePaletteIndex],
                    };

              final sourceIcon = _incomeSourceIcon(entry.key);

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    SizedBox(
                      width: 98,
                      child: useCategoryColors
                          ? Row(
                              children: [
                                Icon(_catIcon(entry.key),
                                    size: 15, color: color),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: kInk,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Icon(sourceIcon, size: 15, color: color),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: kInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          height: 13,
                          color: const Color(0xFFF0F2F4),
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: ratio.clamp(0.0, 1.0),
                            heightFactor: 1.0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 76,
                      child: Text(
                        moneyAuto(entry.value),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: kInk,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ExpenseOption extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback tap;

  const _ExpenseOption({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.tap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: color.withValues(alpha: .12),
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: kInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: kInk,
                  size: 28,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// ADD EXPENSE  (opened from Home quick action or Expense tab)
// ---------------------------------------------------------------------------

class AddExpensePage extends StatefulWidget {
  const AddExpensePage({super.key});

  @override
  State<AddExpensePage> createState() => _AddExpensePageState();
}

class _AddExpensePageState extends State<AddExpensePage> {
  DateTime date = DateTime.now();
  String? category;
  String? subcategory;
  String? paymentMode;
  static const paymentModes = [
    'UPI',
    'Cash',
    'Cheque',
    'Bank Transfer',
    'Others'
  ];

  final amount = TextEditingController();
  final note = TextEditingController();

  bool saving = false;

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (d != null) {
      setState(() => date = d);
    }
  }

  Future<void> save() async {
    final v = double.tryParse(
      amount.text.trim().replaceAll(',', ''),
    );

    if (category == null ||
        subcategory == null ||
        paymentMode == null ||
        v == null ||
        v <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Select category, subcategory, payment mode and enter a valid amount.',
          ),
        ),
      );
      return;
    }

    setState(() => saving = true);

    await ExpenseDb.instance.add(
      Expense(
        date: DateFormat('yyyy-MM-dd').format(date),
        category: category!,
        subcategory: subcategory!,
        amount: v,
        note: note.text.trim(),
        paymentMode: paymentMode!,
      ),
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Expense saved successfully.'),
      ),
    );

    // Go back to the previous screen (Home refreshes automatically).
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFEFFAF5), Color(0xFFF8FCFB), Colors.white],
            ),
          ),
          child: Stack(
            children: [
              // soft green blobs
              Positioned(
                top: -60,
                right: -50,
                child: Container(
                  width: 230,
                  height: 230,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kGreen.withValues(alpha: .10),
                  ),
                ),
              ),
              Positioned(
                bottom: -90,
                left: -70,
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kGreen.withValues(alpha: .08),
                  ),
                ),
              ),
              SafeArea(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Material(
                        color: Colors.white,
                        elevation: 1.5,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.pop(context),
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(
                              Icons.arrow_back_rounded,
                              color: kInk,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Add Expense',
                                style: TextStyle(
                                  fontSize: 29,
                                  fontWeight: FontWeight.w900,
                                  color: kInk,
                                ),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Record a new expense\nto track your spending.',
                                style: TextStyle(
                                  color: Color(0xFF4B5563),
                                  fontSize: 14.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const _ReceiptIllustration(),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _fieldLabel('Date', Icons.calendar_month_outlined),
                    InkWell(
                      onTap: pickDate,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: kBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                DateFormat('dd MMM yyyy').format(date),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  color: kInk,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.calendar_today_outlined,
                              size: 20,
                              color: Color(0xFF24344D),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _fieldLabel('Category', Icons.layers_outlined),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      isExpanded: true,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      decoration: _decoration('Select Category'),
                      items: categories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Row(children: [
                                Icon(_catIcon(c),
                                    color: categoryColors[c] ?? kGreen,
                                    size: 20),
                                const SizedBox(width: 10),
                                Text(c),
                              ]),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        setState(() {
                          category = v;
                          subcategory = null;
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    _fieldLabel(
                      'Sub Category',
                      Icons.bookmark_border_rounded,
                    ),
                    DropdownButtonFormField<String>(
                      // new key when the category changes so the old value is cleared
                      key: ValueKey('sub$category'),
                      initialValue: subcategory,
                      isExpanded: true,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      decoration: _decoration('Select Sub Category'),
                      items: (category == null
                              ? <String>[]
                              : subcategories[category]!)
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        setState(() => subcategory = v);
                      },
                    ),
                    const SizedBox(height: 16),
                    _fieldLabel('Amount', Icons.edit_outlined),
                    TextField(
                      controller: amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9.,]'),
                        ),
                      ],
                      decoration: _decoration('Enter amount').copyWith(
                        prefixIcon: const Icon(
                          Icons.currency_rupee,
                          size: 19,
                          color: kInk,
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 40,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _fieldLabel('Mode of Payment',
                        Icons.account_balance_wallet_outlined),
                    DropdownButtonFormField<String>(
                      initialValue: paymentMode,
                      hint: const Text('Choose Mode of Payment'),
                      isExpanded: true,
                      decoration: _decoration('Select payment mode'),
                      items: paymentModes
                          .map((mode) => DropdownMenuItem(
                                value: mode,
                                child: Text(mode),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => paymentMode = value);
                      },
                    ),
                    const SizedBox(height: 16),
                    _fieldLabel(
                      'Description',
                      Icons.edit_note_rounded,
                      optional: true,
                    ),
                    TextField(
                      controller: note,
                      maxLines: 2,
                      decoration: _decoration(
                        'Add a note (e.g., Rent, Zomato, etc.)',
                      ),
                    ),
                    const SizedBox(height: 26),
                    GestureDetector(
                      onTap: saving ? null : save,
                      child: Container(
                        height: 58,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          gradient: LinearGradient(
                            colors: saving
                                ? [Colors.grey, Colors.grey.shade600]
                                : const [Color(0xFF1DB866), kGreenDark],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: kGreen.withValues(alpha: .30),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                color: kGreenDark,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              saving ? 'Saving...' : 'Save Expense',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _fieldLabel(
  String text,
  IconData icon, {
  bool optional = false,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Icon(icon, color: const Color(0xFF078A50), size: 24),
        const SizedBox(width: 10),
        Text(
          text,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15.5,
            color: kInk,
          ),
        ),
        if (optional)
          const Text(
            ' (Optional)',
            style: TextStyle(
              fontWeight: FontWeight.w400,
              fontSize: 15,
              color: Color(0xFF4B5563),
            ),
          ),
      ],
    ),
  );
}

InputDecoration _decoration(String hint) {
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF4B5563)),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kGreen, width: 1.5),
    ),
    contentPadding: const EdgeInsets.symmetric(
      horizontal: 14,
      vertical: 15,
    ),
  );
}

// ---------------------------------------------------------------------------
// EXPENSE TILE
// ---------------------------------------------------------------------------

class ExpenseTile extends StatelessWidget {
  final Expense expense;

  const ExpenseTile({
    super.key,
    required this.expense,
  });

  String get dateLabel {
    final d = DateTime.tryParse(expense.date);

    if (d == null) return expense.date;

    final sameYear = d.year == DateTime.now().year;

    return DateFormat(sameYear ? 'dd MMM' : 'dd MMM yy').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final color = _subColor(expense.category, expense.subcategory);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(
              _subIcon(expense.category, expense.subcategory),
              color: color,
              size: 27,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.note.isEmpty ? expense.subcategory : expense.note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: kInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${expense.category} • ${expense.subcategory} • ${expense.paymentMode}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF4B5563),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '- ${moneyAuto(expense.amount)}',
                style: const TextStyle(
                  color: Color(0xFFE11D1D),
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                dateLabel,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF4B5563),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// RECENT TRANSACTIONS  (swipe right to delete)
// ---------------------------------------------------------------------------

class AllTransactionsPage extends StatefulWidget {
  const AllTransactionsPage({super.key});

  @override
  State<AllTransactionsPage> createState() => _AllTransactionsPageState();
}

class _AllTransactionsPageState extends State<AllTransactionsPage> {
  List<Expense> items = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final x = await ExpenseDb.instance.all();

    if (mounted) {
      setState(() => items = x);
    }
  }

  List<Widget> _buildMonthlyExpenseGroups() {
    final sorted = [...items]
      ..sort((a, b) => _monthDate(b.date).compareTo(_monthDate(a.date)));
    final groups = <String, List<Expense>>{};
    for (final item in sorted) {
      groups.putIfAbsent(_monthKey(item.date), () => []).add(item);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        DateTime parse(String value) {
          try {
            return DateFormat('MMMM yyyy').parse(value);
          } catch (_) {
            return DateTime(1900);
          }
        }

        return parse(b).compareTo(parse(a));
      });
    return [
      for (final monthName in keys) ...[
        Container(
          margin: const EdgeInsets.only(top: 12, bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
              color: const Color(0xFFEAF5F1),
              borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Expanded(
                child: Text(monthName,
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: kInk))),
            Text(
                moneyAuto(groups[monthName]!
                    .fold<double>(0, (sum, e) => sum + e.amount)),
                style: const TextStyle(
                    color: Color(0xFFE16A55), fontWeight: FontWeight.w900)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .94),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kBorder.withValues(alpha: .7))),
          child: Column(children: [
            for (int i = 0; i < groups[monthName]!.length; i++) ...[
              Dismissible(
                key: ValueKey(groups[monthName]![i].id),
                direction: DismissDirection.startToEnd,
                background: Container(
                    margin: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.only(left: 20),
                    alignment: Alignment.centerLeft,
                    child: const Icon(Icons.delete, color: Colors.white)),
                onDismissed: (_) async {
                  final item = groups[monthName]![i];
                  if (item.id != null)
                    await ExpenseDb.instance.delete(item.id!);
                  if (mounted)
                    setState(() => items.removeWhere((e) => e.id == item.id));
                },
                child: ExpenseTile(expense: groups[monthName]![i]),
              ),
              if (i != groups[monthName]!.length - 1)
                const Divider(height: 1, color: Color(0xFFE9EDF2)),
            ],
          ]),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _MintPageBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
            children: [
              const _MintPageHeader(
                title: 'Recent Transactions',
                subtitle: 'Review and manage all your spending.',
                icon: Icons.receipt_long_rounded,
              ),
              if (items.isEmpty)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: kBorder.withValues(alpha: .7)),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.receipt_long_outlined,
                          size: 42, color: kGreenDark),
                      SizedBox(height: 10),
                      Text('No transactions yet.',
                          style: TextStyle(
                              color: kInk, fontWeight: FontWeight.w700)),
                    ],
                  ),
                )
              else
                ..._buildMonthlyExpenseGroups(),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// INSIGHTS
//   1. Financial health + monthly spending (budget, projection)
//   2. Category analysis (tap a category for its bar chart)
//   3. Top 3 spending items
//   4. Biggest changes vs last month
//   5. Ways to save (automatic tips + "what if" slider)
// ---------------------------------------------------------------------------

class InsightsPage extends StatefulWidget {
  final VoidCallback onBack;
  const InsightsPage({super.key, required this.onBack});

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  List<Expense> expenses = [];
  DateTime month = DateTime.now();
  double monthlyBudget = 0;
  double savePercent = 10;
  final budgetController = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    budgetController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final all = await ExpenseDb.instance.all();
    final budget = await ExpenseDb.instance.getMonthlyBudget();

    if (!mounted) return;

    setState(() {
      expenses = all;
      monthlyBudget = budget;
    });
  }

  Future<void> pickMonth() async {
    final d = await showMonthYearPicker(context, month);

    if (d != null) setState(() => month = DateTime(d.year, d.month));
  }

  Future<void> editBudget() async {
    budgetController.text =
        monthlyBudget > 0 ? monthlyBudget.toStringAsFixed(0) : '';

    final result = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set monthly budget'),
        content: TextField(
          controller: budgetController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration:
              _decoration('Enter budget amount').copyWith(prefixText: '₹ '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(
                budgetController.text.replaceAll(',', '').trim(),
              );

              if (v != null && v > 0) Navigator.pop(context, v);
            },
            child: const Text('Save budget'),
          ),
        ],
      ),
    );

    if (result != null) {
      await ExpenseDb.instance.setMonthlyBudget(result);
      await load();
    }
  }

  @override
  Widget build(BuildContext context) {
    // ----------------------------------------------------------- numbers
    final monthItems = expenses.where((e) => _inMonth(e.date, month)).toList();

    final previousMonth = DateTime(month.year, month.month - 1);

    final previousItems =
        expenses.where((e) => _inMonth(e.date, previousMonth)).toList();

    double sum(Iterable<Expense> list) =>
        list.fold<double>(0, (a, e) => a + e.amount);

    Map<String, double> bySub(List<Expense> list) {
      final m = <String, double>{};

      for (final e in list) {
        m[e.subcategory] = (m[e.subcategory] ?? 0) + e.amount;
      }

      return m;
    }

    double totalOf(String c) => sum(monthItems.where((e) => e.category == c));

    final total = sum(monthItems);
    final previousTotal = sum(previousItems);
    final wants = totalOf('Wants');
    final unexpected = totalOf('Unexpected');

    final change = previousTotal <= 0
        ? 0.0
        : ((total - previousTotal) / previousTotal) * 100;

    final budgetUsed = monthlyBudget <= 0 ? 0.0 : total / monthlyBudget;

    // No budget -> no score (instead of a made-up default).
    final int? healthScore = monthlyBudget <= 0
        ? null
        : (100 -
                (budgetUsed > 1 ? 50 + (budgetUsed - 1) * 30 : budgetUsed * 35))
            .round()
            .clamp(0, 100)
            .toInt();

    // Month-end projection (current month only, after a few days of data).
    final now = DateTime.now();
    final isCurrentMonth = month.year == now.year && month.month == now.month;

    final double? projected = (isCurrentMonth && total > 0 && now.day >= 3)
        ? total / now.day * DateTime(month.year, month.month + 1, 0).day
        : null;

    // Top 3 spending items (by subcategory).
    final currentBySub = bySub(monthItems);

    final topItems = (currentBySub.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .take(3)
        .toList();

    // Biggest changes vs last month (by subcategory).
    final previousBySub = bySub(previousItems);

    final names = {...currentBySub.keys, ...previousBySub.keys};

    final changes = names
        .map((n) => MapEntry(
              n,
              (currentBySub[n] ?? 0) - (previousBySub[n] ?? 0),
            ))
        .where((e) => e.value.abs() >= 1)
        .toList()
      ..sort((a, b) => b.value.abs().compareTo(a.value.abs()));

    final topChanges = changes.take(3).toList();

    // Automatic saving tips (max 3, simple rules).
    final tips = <String>[];

    if (total > 0) {
      final wantsShare = wants / total;

      if (wantsShare > 0.30) {
        tips.add(
          'Wants are ${(wantsShare * 100).round()}% of your spending. '
          'Bringing them down to 30% would save about '
          '${moneyAuto(wants - total * 0.30)} a month.',
        );
      }

      final food =
          (currentBySub['Swiggy'] ?? 0) + (currentBySub['Zomato'] ?? 0);

      if (food >= 2000) {
        final orders = monthItems
            .where(
                (e) => e.subcategory == 'Swiggy' || e.subcategory == 'Zomato')
            .length;

        tips.add(
          'You spent ${moneyAuto(food)} on Swiggy and Zomato '
          '($orders orders). Ordering a quarter less would save about '
          '${moneyAuto(food * 0.25)}.',
        );
      }

      final subs = currentBySub['Subscriptions'] ?? 0;

      if (subs > 0) {
        tips.add(
          'You pay ${moneyAuto(subs)} for subscriptions. '
          'Cancel any you do not use.',
        );
      }

      if (unexpected / total > 0.15) {
        tips.add(
          'Unexpected costs are ${(unexpected / total * 100).round()}% of '
          'your spending. An emergency fund can cover surprises like these.',
        );
      }

      MapEntry<String, double>? rise;

      for (final e in changes) {
        final prev = previousBySub[e.key] ?? 0;

        if (prev > 0 &&
            e.value >= 500 &&
            e.value / prev > 0.20 &&
            (rise == null || e.value > rise.value)) {
          rise = e;
        }
      }

      if (rise != null) {
        final prev = previousBySub[rise.key]!;

        tips.add(
          '${rise.key} is up ${(rise.value / prev * 100).round()}% from '
          'last month (${moneyAuto(rise.value)} more). '
          'Check if you can cut back.',
        );
      }

      if (budgetUsed > 1) {
        tips.insert(0, 'You are over budget. Start by reviewing Wants.');
      }
    }

    final visibleTips = tips.take(3).toList();
    final potentialSavings = wants * savePercent / 100;

    // ------------------------------------------------------------ screen
    return Scaffold(
      body: _MintPageBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
            children: [
              _MintPageHeader(
                title: 'Insights',
                subtitle:
                    'Understand your spending and build better money habits.',
                icon: Icons.bar_chart_rounded,
                onBack: widget.onBack,
              ),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Your spending overview',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF4B5563),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: pickMonth,
                    icon: const Icon(Icons.calendar_month, size: 18),
                    label: Text(DateFormat('MMM yyyy').format(month)),
                  ),
                ],
              ),

              // ---------------------------------- 1. financial health
              _InsightPanel(
                title: 'Financial health',
                icon: Icons.health_and_safety_outlined,
                child: Row(
                  children: [
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: (healthScore ?? 0) / 100,
                            strokeWidth: 8,
                            backgroundColor: const Color(0xFFE1EEE8),
                            color: (healthScore ?? 0) >= 70
                                ? kGreen
                                : Colors.orange,
                          ),
                          Text(
                            healthScore == null ? '–' : '$healthScore',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: kInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            healthScore == null
                                ? 'No score yet'
                                : healthScore >= 80
                                    ? 'Healthy spending'
                                    : healthScore >= 60
                                        ? 'Room to improve'
                                        : 'Review your spending',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: kInk,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            healthScore == null
                                ? 'Set a monthly budget below to see your score.'
                                : '${(budgetUsed * 100).toStringAsFixed(0)}% of your monthly budget used.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF596579),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ---------------------------------- monthly spending
              _InsightPanel(
                title: 'Monthly spending',
                icon: Icons.account_balance_wallet_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      moneyAuto(total),
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                        color: kInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      previousTotal <= 0
                          ? 'No previous-month data for comparison.'
                          : '${change >= 0 ? '↑' : '↓'} ${change.abs().toStringAsFixed(1)}% '
                              'compared with ${DateFormat('MMM').format(previousMonth)} '
                              '(${moneyAuto(previousTotal)})',
                      style: TextStyle(
                        fontSize: 12,
                        color: change > 0 ? Colors.red : kGreenDark,
                      ),
                    ),
                    if (projected != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        monthlyBudget > 0
                            ? 'At this pace you will spend ${moneyAuto(projected)} this month'
                                '${projected > monthlyBudget ? ', ${moneyAuto(projected - monthlyBudget)} over budget.' : ', within your budget.'}'
                            : 'At this pace you will spend ${moneyAuto(projected)} this month.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: monthlyBudget > 0 && projected > monthlyBudget
                              ? Colors.red
                              : const Color(0xFF596579),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            monthlyBudget <= 0
                                ? 'No monthly budget set'
                                : 'Budget: ${moneyAuto(monthlyBudget)}',
                            style: const TextStyle(fontSize: 12, color: kInk),
                          ),
                        ),
                        TextButton(
                          onPressed: editBudget,
                          child: Text(
                            monthlyBudget <= 0 ? 'Set budget' : 'Edit budget',
                          ),
                        ),
                      ],
                    ),
                    if (monthlyBudget > 0) ...[
                      LinearProgressIndicator(
                        value: budgetUsed.clamp(0, 1).toDouble(),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(8),
                        color: budgetUsed > 1 ? Colors.red : kGreen,
                        backgroundColor: const Color(0xFFE1EEE8),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          budgetUsed > 1
                              ? 'Over budget by ${moneyAuto(total - monthlyBudget)}'
                              : '${moneyAuto(monthlyBudget - total)} remaining',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF596579),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // ---------------------------------- 2. category analysis
              const SizedBox(height: 4),
              const Text(
                'Category analysis',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 8),
              for (final c in categories)
                _InsightCategoryCard(
                  category: c,
                  amount: totalOf(c),
                  share: total <= 0 ? 0 : totalOf(c) / total,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CategoryPage(category: c, month: month),
                    ),
                  ),
                ),

              // ---------------------------------- 3. top 3 items
              _InsightPanel(
                title: 'Top Call Generator (TCG)',
                icon: Icons.emoji_events_outlined,
                child: topItems.isEmpty
                    ? const Text(
                        'No expenses recorded for this month yet.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF596579),
                        ),
                      )
                    : Column(
                        children: [
                          for (final item in topItems)
                            _InsightRow(
                              icon: _subIcon(
                                _categoryOfSub(item.key),
                                item.key,
                              ),
                              color: _subColor(
                                _categoryOfSub(item.key),
                                item.key,
                              ),
                              title: item.key,
                              subtitle:
                                  '${(item.value / total * 100).toStringAsFixed(0)}% of total',
                              trailing: moneyAuto(item.value),
                              trailingColor: kInk,
                            ),
                        ],
                      ),
              ),

              // ---------------------------------- 4. changes vs last month
              _InsightPanel(
                title: 'Delta',
                icon: Icons.compare_arrows_rounded,
                child: previousTotal <= 0 || topChanges.isEmpty
                    ? const Text(
                        'Not enough data from last month to compare yet.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF596579),
                        ),
                      )
                    : Column(
                        children: [
                          for (final item in topChanges)
                            _InsightRow(
                              icon: _subIcon(
                                _categoryOfSub(item.key),
                                item.key,
                              ),
                              color: _subColor(
                                _categoryOfSub(item.key),
                                item.key,
                              ),
                              title: item.key,
                              subtitle:
                                  'Last month ${moneyAuto(previousBySub[item.key] ?? 0)}'
                                  ' → now ${moneyAuto(currentBySub[item.key] ?? 0)}',
                              trailing: () {
                                final prev = previousBySub[item.key] ?? 0;
                                final arrow = item.value > 0 ? '↑' : '↓';
                                final pct = prev > 0
                                    ? ' (${item.value > 0 ? '+' : '-'}${(item.value.abs() / prev * 100).round()}%)'
                                    : ' (new)';

                                return '$arrow ${moneyAuto(item.value.abs())}$pct';
                              }(),
                              // Spending up = red, spending down = green.
                              trailingColor:
                                  item.value > 0 ? Colors.red : kGreenDark,
                            ),
                        ],
                      ),
              ),

              // ---------------------------------- 5. ways to save
              _InsightPanel(
                title: 'Advisor Tips',
                icon: Icons.lightbulb_outline,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (visibleTips.isEmpty)
                      Text(
                        total <= 0
                            ? 'Add some expenses to get saving tips.'
                            : 'Nothing stands out this month. Keep it up!',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF596579),
                        ),
                      )
                    else
                      for (final tip in visibleTips)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(
                                  Icons.check_circle_outline,
                                  size: 17,
                                  color: kGreenDark,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  tip,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    color: kInk,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    const Divider(height: 22, color: Color(0xFFE9EDF2)),
                    Text(
                      'What if I cut Wants by ${savePercent.toStringAsFixed(0)}%?',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: kInk,
                      ),
                    ),
                    Slider(
                      value: savePercent,
                      min: 0,
                      max: 50,
                      divisions: 10,
                      label: '${savePercent.toStringAsFixed(0)}%',
                      activeColor: kGreen,
                      onChanged: (v) => setState(() => savePercent = v),
                    ),
                    Text(
                      'You could save ${moneyAuto(potentialSavings)} a month',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: kGreenDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'In 3 / 6 / 12 months: ${moneyAuto(potentialSavings * 3)} / '
                      '${moneyAuto(potentialSavings * 6)} / '
                      '${moneyAuto(potentialSavings * 12)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF596579),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Estimate only. Assumes the same spending each month and excludes interest.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InsightPanel extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _InsightPanel({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .045),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: kGreenDark, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// One line in the "Top 3" and "Changes" lists.
class _InsightRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String trailing;
  final Color trailingColor;

  const _InsightRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.trailingColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: kInk,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF596579),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            trailing,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: trailingColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _InsightCategoryCard extends StatelessWidget {
  final String category;
  final double amount;
  final double share;
  final VoidCallback onTap;

  const _InsightCategoryCard({
    required this.category,
    required this.amount,
    required this.share,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = categoryColors[category] ?? kGreen;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        _catIcon(category),
                        color: color,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            category,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: kInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${(share * 100).toStringAsFixed(0)}% of total',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      moneyAuto(amount),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: kInk,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: kInk,
                      size: 26,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: share,
                    minHeight: 7,
                    backgroundColor: color.withValues(alpha: .12),
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// CATEGORY PAGE  (subcategory bar chart, opened from Insights)
// ---------------------------------------------------------------------------

class CategoryPage extends StatefulWidget {
  final String category;

  /// When set, only this month's expenses are shown.
  final DateTime? month;

  const CategoryPage({
    super.key,
    required this.category,
    this.month,
  });

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  List<Expense> items = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final allExpenses = await ExpenseDb.instance.all();

    if (!mounted) return;

    setState(() {
      items = allExpenses.where((e) {
        if (e.category != widget.category) return false;

        final m = widget.month;

        return m == null || _inMonth(e.date, m);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = categoryColors[widget.category] ?? kGreen;

    final total = items.fold<double>(
      0,
      (sum, expense) => sum + expense.amount,
    );

    final Map<String, double> bySubcategory = {};

    for (final expense in items) {
      bySubcategory[expense.subcategory] =
          (bySubcategory[expense.subcategory] ?? 0) + expense.amount;
    }

    final entries = bySubcategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final maxV = entries.isEmpty ? 0.0 : entries.first.value;
    final chartMax = maxV <= 0 ? 1.0 : maxV * 1.25;
    final interval = chartMax / 4;

    final monthLabel = widget.month == null
        ? ''
        : ' • ${DateFormat('MMM yyyy').format(widget.month!)}';

    return Scaffold(
      backgroundColor: const Color(0xFFF1FAF6),
      appBar: AppBar(
        title: Text(
          widget.category,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: .20),
                  color.withValues(alpha: .08),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border(
                left: BorderSide(color: color, width: 5),
              ),
            ),
            child: Row(
              children: [
                Icon(_catIcon(widget.category), color: color, size: 40),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total expenses$monthLabel',
                        style: const TextStyle(color: Color(0xFF4B5563)),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          moneyAuto(total),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: kInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Subcategory breakdown',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: kInk,
            ),
          ),
          const SizedBox(height: 12),
          if (entries.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(6, 18, 12, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final chartWidth = math.max(
                    constraints.maxWidth,
                    entries.length * 74.0 + 52,
                  );

                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: chartWidth,
                      height: 270,
                      child: BarChart(
                        BarChartData(
                          maxY: chartMax,
                          alignment: BarChartAlignment.spaceAround,
                          borderData: FlBorderData(show: false),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: interval,
                            getDrawingHorizontalLine: (_) => const FlLine(
                              color: Color(0xFFE5EAF0),
                              strokeWidth: 1,
                            ),
                          ),
                          barTouchData: BarTouchData(
                            enabled: true,
                            touchTooltipData: BarTouchTooltipData(
                              getTooltipItem:
                                  (group, groupIndex, rod, rodIndex) {
                                return BarTooltipItem(
                                  '${entries[groupIndex].key}\n${money(rod.toY)}',
                                  const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                );
                              },
                            ),
                          ),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 46,
                                interval: interval,
                                getTitlesWidget: (value, meta) {
                                  return Text(
                                    shortMoney(value),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: Color(0xFF6B7280),
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 46,
                                getTitlesWidget: (value, meta) {
                                  final i = value.toInt();

                                  if (i < 0 || i >= entries.length) {
                                    return const SizedBox.shrink();
                                  }

                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: SizedBox(
                                      width: 68,
                                      child: Text(
                                        entries[i].key,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: kInk,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          barGroups: [
                            for (int i = 0; i < entries.length; i++)
                              BarChartGroupData(
                                x: i,
                                barRods: [
                                  BarChartRodData(
                                    toY: entries[i].value,
                                    width: 28,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(8),
                                    ),
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        color.withValues(alpha: .65),
                                        color,
                                      ],
                                    ),
                                    backDrawRodData: BackgroundBarChartRodData(
                                      show: true,
                                      toY: chartMax,
                                      color: color.withValues(alpha: .07),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            // legend / share of each subcategory
            ...entries.map((entry) {
              final share = total <= 0 ? 0.0 : entry.value / total;

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.key,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: kInk,
                            ),
                          ),
                        ),
                        Text(
                          '${moneyAuto(entry.value)}  •  ${(share * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: kInk,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: share,
                        minHeight: 6,
                        backgroundColor: color.withValues(alpha: .12),
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ] else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No expenses in this category yet.',
                style: TextStyle(color: Colors.black54),
              ),
            ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text(
              'Transactions',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: kInk,
              ),
            ),
            const SizedBox(height: 4),
            for (int i = 0; i < items.length; i++) ...[
              ExpenseTile(expense: items[i]),
              if (i != items.length - 1)
                const Divider(height: 1, color: Color(0xFFE9EDF2)),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// FILE UPLOAD - OFFLINE BANK STATEMENT IMPORT
// Supports text-based PDF, CSV, XLSX and XLS files.
// No statement content is sent to a server or external AI service.
// ---------------------------------------------------------------------------

class ImportedRow {
  String date;
  String description;
  String category;
  String subcategory;
  double amount;
  bool isIncome;
  bool selected;
  bool needsReview;
  String incomeSource;

  ImportedRow({
    required this.date,
    required this.description,
    required this.category,
    required this.subcategory,
    required this.amount,
    this.isIncome = false,
    this.selected = true,
    this.needsReview = false,
    this.incomeSource = 'Other',
  });
}

class _ImportColumnMap {
  int date = -1;
  int description = -1;
  int debit = -1;
  int credit = -1;
  int amount = -1;
  int type = -1;

  bool get hasDate => date >= 0;
  bool get hasDescription => description >= 0;
  bool get hasDebitCredit => debit >= 0 || credit >= 0;
}

String _normaliseHeader(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

String _cellText(dynamic value) {
  if (value == null) return '';
  if (value is DateTime) return DateFormat('dd/MM/yyyy').format(value);
  return value.toString().trim();
}

double? _parseStatementAmount(dynamic value) {
  if (value == null) return null;
  var text = value.toString().trim();
  if (text.isEmpty || text == '-' || text == '—') return null;
  final negative = text.contains('(') && text.contains(')');
  text = text
      .replaceAll(',', '')
      .replaceAll('₹', '')
      .replaceAll('INR', '')
      .replaceAll(RegExp(r'\b(Dr|Cr)\b', caseSensitive: false), '')
      .replaceAll(RegExp(r'[^0-9.\-]'), '');
  final parsed = double.tryParse(text);
  if (parsed == null) return null;
  return negative ? -parsed.abs() : parsed;
}

String? _parseStatementDate(dynamic value) {
  if (value is DateTime) {
    return DateFormat('yyyy-MM-dd').format(value);
  }

  final text = _cellText(value);
  if (text.isEmpty) return null;

  // Excel date serials are commonly returned as numbers.
  final serial = double.tryParse(text);
  if (serial != null && serial > 20000 && serial < 80000) {
    final date = DateTime(1899, 12, 30).add(Duration(days: serial.floor()));
    return DateFormat('yyyy-MM-dd').format(date);
  }

  final dateMatch = RegExp(
    r'(\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{2,4}|\d{1,2}[ -][A-Za-z]{3,9}[ -]\d{2,4})',
  ).firstMatch(text);
  if (dateMatch == null) return null;

  final raw = dateMatch.group(1)!;
  for (final format in [
    'dd/MM/yyyy',
    'dd-MM-yyyy',
    'dd/MM/yy',
    'dd-MM-yy',
    'MM/dd/yyyy',
    'MM-dd-yyyy',
    'yyyy-MM-dd',
    'yyyy/MM/dd',
    'dd MMM yyyy',
    'dd-MMM-yyyy',
    'dd MMM yy',
    'dd-MMM-yy',
  ]) {
    try {
      return DateFormat('yyyy-MM-dd')
          .format(DateFormat(format).parseStrict(raw));
    } catch (_) {}
  }
  return null;
}

String _guessIncomeSource(String description) {
  final t = description.toLowerCase();
  if (RegExp(r'salary|payroll|wages').hasMatch(t)) return 'Salary';
  if (RegExp(r'fd interest|fixed deposit interest|interest credit')
      .hasMatch(t)) {
    return 'FD Interest';
  }
  if (RegExp(r'freelance|consult|project payment').hasMatch(t))
    return 'Freelance';
  if (RegExp(r'business|merchant settlement|sales settlement').hasMatch(t)) {
    return 'Business';
  }
  return 'Other';
}

String suggestCategory(String text) {
  final t = text.toLowerCase();

  if (RegExp(
          r'swiggy|zomato|restaurant|food|cafe|movie|shopping|amazon|flipkart|netflix|spotify|hotstar|prime video|mall')
      .hasMatch(t)) {
    return 'Wants';
  }
  if (RegExp(
          r'udemy|coursera|course|book|training|seminar|certification|workshop|skillshare')
      .hasMatch(t)) {
    return 'Culture';
  }
  if (RegExp(
          r'hospital|clinic|pharmacy|medical|emergency|repair|garage|service centre|service center|accident|plumb|electrician|function|apollo|medplus')
      .hasMatch(t)) {
    return 'Unexpected';
  }
  return 'Needs';
}

String suggestSub(String cat, String text) {
  final t = text.toLowerCase();
  final options = subcategories[cat] ?? const <String>[];

  if (cat == 'Wants') {
    if (t.contains('swiggy') && options.contains('Swiggy')) {
      return 'Swiggy';
    }
    if (t.contains('zomato') && options.contains('Zomato')) {
      return 'Zomato';
    }
    if (RegExp(r'amazon|flipkart|shopping|myntra').hasMatch(t) &&
        options.contains('Shopping')) {
      return 'Shopping';
    }
    if (RegExp(r'netflix|spotify|hotstar|prime video').hasMatch(t) &&
        options.contains('Subscriptions')) {
      return 'Subscriptions';
    }
    if (RegExp(r'movie|cinema|bookmyshow').hasMatch(t) &&
        options.contains('Movies')) {
      return 'Movies';
    }
    if (RegExp(r'cafe|coffee').hasMatch(t) && options.contains('Cafes')) {
      return 'Cafes';
    }
    if (options.contains('Restaurants')) {
      return 'Restaurants';
    }
  } else if (cat == 'Culture') {
    if (RegExp(r'udemy|coursera|course|skillshare').hasMatch(t) &&
        options.contains('Online Course')) {
      return 'Online Course';
    }
    if (t.contains('book') && options.contains('Books')) {
      return 'Books';
    }
    if (t.contains('certif') && options.contains('Certifications')) {
      return 'Certifications';
    }
    if (options.contains('Skill Development')) {
      return 'Skill Development';
    }
  } else if (cat == 'Unexpected') {
    if (RegExp(r'hospital|clinic|pharmacy|medical|apollo|medplus')
        .hasMatch(t)) {
      if (options.contains('Medical Emergency')) {
        return 'Medical Emergency';
      }
      if (options.contains('Hospital Emergency')) {
        return 'Hospital Emergency';
      }
    }
    if (RegExp(r'bike|two wheeler').hasMatch(t) &&
        options.contains('Bike Repair')) {
      return 'Bike Repair';
    }
    if (RegExp(r'car|automobile|garage').hasMatch(t) &&
        options.contains('Car Repair')) {
      return 'Car Repair';
    }
    if (options.contains('Household Repairs')) {
      return 'Household Repairs';
    }
  } else if (cat == 'Needs') {
    if (t.contains('rent') && options.contains('Rent')) {
      return 'Rent';
    }
    if (RegExp(r'tneb|bescom|electricity|electric bill').hasMatch(t) &&
        options.contains('Electricity')) {
      return 'Electricity';
    }
    if (t.contains('water') && options.contains('Water')) {
      return 'Water';
    }
    if (RegExp(r'airtel|jio|vi recharge|vodafone|broadband|internet|mobile recharge')
            .hasMatch(t) &&
        options.contains('Internet & Mobile')) {
      return 'Internet & Mobile';
    }
    if (RegExp(r'grocery|supermarket|bigbasket|dmart|more supermarket')
            .hasMatch(t) &&
        options.contains('Groceries')) {
      return 'Groceries';
    }
    if (RegExp(r'petrol|fuel|diesel|indian oil|bharat petroleum|hpcl')
            .hasMatch(t) &&
        options.contains('Fuel')) {
      return 'Fuel';
    }
    if (RegExp(r'bus|metro|railway|train|uber|ola|rapido').hasMatch(t) &&
        options.contains('Transportation')) {
      return 'Transportation';
    }
    if (options.contains('Household Supplies')) {
      return 'Household Supplies';
    }
  }

  return options.isNotEmpty ? options.first : 'Other';
}

bool _looksLikeHeader(List<dynamic> row) {
  final text = row.map(_cellText).join(' ').toLowerCase();
  final hasDate =
      RegExp(r'\b(date|txn date|transaction date|value date)\b').hasMatch(text);
  final hasMoney =
      RegExp(r'\b(debit|withdrawal|credit|deposit|amount)\b').hasMatch(text);
  return hasDate && hasMoney;
}

_ImportColumnMap _mapImportColumns(List<dynamic> row) {
  final map = _ImportColumnMap();
  for (var i = 0; i < row.length; i++) {
    final h = _normaliseHeader(_cellText(row[i]));
    if (h.isEmpty) continue;
    if (map.date < 0 &&
        (h == 'date' ||
            h.contains('txndate') ||
            h.contains('transactiondate') ||
            h == 'valuedate' ||
            h == 'postingdate')) {
      map.date = i;
    } else if (map.description < 0 &&
        (h.contains('description') ||
            h.contains('narration') ||
            h.contains('particular') ||
            h.contains('remarks') ||
            h.contains('transactiondetails') ||
            h.contains('merchant'))) {
      map.description = i;
    } else if (map.debit < 0 &&
        (h.contains('debit') ||
            h.contains('withdrawal') ||
            h == 'dr' ||
            h.contains('paidout'))) {
      map.debit = i;
    } else if (map.credit < 0 &&
        (h.contains('credit') ||
            h.contains('deposit') ||
            h == 'cr' ||
            h.contains('paidin'))) {
      map.credit = i;
    } else if (map.amount < 0 && (h == 'amount' || h == 'transactionamount')) {
      map.amount = i;
    } else if (map.type < 0 &&
        (h.contains('type') ||
            h.contains('drcr') ||
            h.contains('transactiontype'))) {
      map.type = i;
    }
  }
  return map;
}

class ImportPage extends StatefulWidget {
  const ImportPage({super.key});

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  List<ImportedRow> rows = [];
  String filename = '';
  bool loading = false;
  String error = '';
  String importNote = '';

  Future<void> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'csv', 'xlsx', 'xls'],
      withData: true,
    );
    if (result == null || !mounted) return;

    setState(() {
      loading = true;
      error = '';
      importNote = '';
      rows = [];
      filename = result.files.single.name;
    });

    try {
      final file = result.files.single;
      final extension = (file.extension ?? '').toLowerCase();
      final bytes = file.bytes ?? await File(file.path!).readAsBytes();
      List<List<dynamic>> table = [];

      if (extension == 'csv') {
        final content =
            utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '');
        table = const CsvToListConverter(
          shouldParseNumbers: false,
          eol: '\n',
        ).convert(content);
      } else if (extension == 'xlsx' || extension == 'xls') {
        final workbook = xls.Excel.decodeBytes(bytes);
        final sheets =
            workbook.tables.values.where((item) => item.maxRows > 0).toList();
        if (sheets.isEmpty) {
          throw const FormatException(
              'The spreadsheet contains no readable worksheet.');
        }
        final sheet = sheets.first;
        table = sheet.rows
            .map(
              (r) => r.map((cell) => cell?.value ?? '').toList(),
            )
            .toList();
      } else if (extension == 'pdf') {
        final extracted = await _extractPdfText(bytes);
        if (extracted == null) {
          if (mounted) {
            setState(
                () => error = 'PDF import cancelled. No data was imported.');
          }
          return;
        }
        if (extracted.trim().isEmpty) {
          throw const FormatException(
            'This PDF appears to be scanned or image-based. Offline OCR is not enabled yet. Please export it as CSV or Excel from your bank.',
          );
        }
        table = extracted
            .split(RegExp(r'\r?\n'))
            .where((line) => line.trim().isNotEmpty)
            .map((line) => <dynamic>[line])
            .toList();
      } else {
        throw const FormatException('Unsupported file type.');
      }

      final parsed = _parseStatementTable(table, isPdf: extension == 'pdf');
      if (!mounted) return;
      setState(() {
        rows = parsed;
        if (parsed.isEmpty) {
          error =
              'No reliable transaction rows were found. Check that the statement includes transaction dates, descriptions and debit/credit amounts. No data has been imported.';
        } else {
          final reviewCount = parsed.where((row) => row.needsReview).length;
          importNote =
              '$reviewCount transaction(s) need category or transaction-type review. Please verify the preview before importing.';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'Could not read this file: ${e.toString().replaceFirst('FormatException: ', '')}');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  // --------------------------------------------------
  // READ NORMAL PDF LOCALLY (NO PASSWORD PROMPT)
  // --------------------------------------------------

  Future<String?> _extractPdfText(List<int> bytes) async {
    final document = PdfDocument(inputBytes: bytes);

    try {
      return PdfTextExtractor(document).extractText();
    } finally {
      document.dispose();
    }
  }

  List<ImportedRow> _parseStatementTable(
    List<List<dynamic>> table, {
    required bool isPdf,
  }) {
    final output = <ImportedRow>[];
    var headerIndex = -1;
    _ImportColumnMap? columns;

    for (var i = 0; i < table.length && i < 40; i++) {
      if (_looksLikeHeader(table[i])) {
        headerIndex = i;
        columns = _mapImportColumns(table[i]);
        break;
      }
    }

    if (!isPdf &&
        headerIndex >= 0 &&
        table[headerIndex].length > 1 &&
        columns != null &&
        columns.hasDate &&
        columns.hasDescription &&
        (columns.hasDebitCredit || columns.amount >= 0)) {
      for (var i = headerIndex + 1; i < table.length; i++) {
        final cells = table[i];
        if (cells.isEmpty) continue;
        final date = columns.date < cells.length
            ? _parseStatementDate(cells[columns.date])
            : null;
        if (date == null) continue;

        final description = columns.description < cells.length
            ? _cellText(cells[columns.description])
            : '';
        if (description.isEmpty) continue;

        final debit = columns.debit >= 0 && columns.debit < cells.length
            ? _parseStatementAmount(cells[columns.debit])
            : null;
        final credit = columns.credit >= 0 && columns.credit < cells.length
            ? _parseStatementAmount(cells[columns.credit])
            : null;

        var amount = 0.0;
        var isIncome = false;
        var review = false;

        if ((debit ?? 0).abs() > 0 && (credit ?? 0).abs() > 0) {
          // A row containing both debit and credit is unusual; do not guess.
          review = true;
          amount = (debit!.abs() > credit!.abs() ? debit : credit).abs();
        } else if ((debit ?? 0).abs() > 0) {
          amount = debit!.abs();
        } else if ((credit ?? 0).abs() > 0) {
          amount = credit!.abs();
          isIncome = true;
        } else if (columns.amount >= 0 && columns.amount < cells.length) {
          final rawAmount = _parseStatementAmount(cells[columns.amount]);
          if (rawAmount == null || rawAmount == 0) continue;
          amount = rawAmount.abs();
          final type = columns.type >= 0 && columns.type < cells.length
              ? _cellText(cells[columns.type]).toLowerCase()
              : '';
          final combined =
              '$description $type ${cells.join(' ')}'.toLowerCase();
          if (RegExp(r'\b(cr|credit|deposit|received)\b').hasMatch(combined)) {
            isIncome = true;
          } else if (RegExp(r'\b(dr|debit|withdrawal|paid)\b')
              .hasMatch(combined)) {
            isIncome = false;
          } else {
            review = true;
          }
        } else {
          continue;
        }

        if (amount <= 0) continue;
        output.add(_buildImportedRow(
          date: date,
          description: description,
          amount: amount,
          isIncome: isIncome,
          needsReview: review,
        ));
      }
      return _removeDuplicatePreviewRows(output);
    }

    // Text-based PDF statements: parse common bank statement row patterns.
    // If a line has a date and one amount, transaction direction is inferred
    // only when the row explicitly contains DR/CR or debit/credit wording.
    final datePattern = RegExp(
      r'(\d{1,2}[-/]\d{1,2}[-/]\d{2,4}|\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[ -][A-Za-z]{3,9}[ -]\d{2,4})',
    );
    final amountPattern = RegExp(
      r'(?:₹|INR\s*)?(\(?-?[\d,]+\.\d{2}\)?|\(?-?[\d,]+\)?)',
    );

    for (final row in table) {
      final line = row.map(_cellText).join(' ').trim();
      final dateMatch = datePattern.firstMatch(line);
      if (dateMatch == null) continue;
      final date = _parseStatementDate(dateMatch.group(1));
      if (date == null) continue;

      final afterDate = line.substring(dateMatch.end).trim();
      final amountMatches = amountPattern.allMatches(afterDate).toList();
      if (amountMatches.isEmpty) continue;

      // Exclude likely reference numbers and balances by requiring a clear
      // debit/credit marker when a PDF line cannot be column-mapped.
      final marker = RegExp(
              r'\b(CR|CREDIT|DEPOSIT|RECEIVED|DR|DEBIT|WITHDRAWAL|PAID)\b',
              caseSensitive: false)
          .firstMatch(afterDate);
      final numericMatches = amountMatches.where((m) {
        final raw = m.group(1) ?? '';
        final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
        return digits.isNotEmpty && digits.length <= 12;
      }).toList();
      if (numericMatches.isEmpty) continue;

      // Most text PDF bank layouts end with debit, credit, balance. Use the
      // first non-zero amount from the debit/credit pair, never the balance.
      double? amount;
      bool isIncome = false;
      bool review = false;
      if (numericMatches.length >= 3) {
        final first = _parseStatementAmount(
            numericMatches[numericMatches.length - 3].group(0));
        final second = _parseStatementAmount(
            numericMatches[numericMatches.length - 2].group(0));
        if ((first ?? 0).abs() > 0 && (second ?? 0).abs() == 0) {
          amount = first!.abs();
        } else if ((second ?? 0).abs() > 0 && (first ?? 0).abs() == 0) {
          amount = second!.abs();
          isIncome = true;
        } else {
          amount = (first ?? second)?.abs();
          review = true;
        }
      } else {
        amount = _parseStatementAmount(numericMatches.last.group(0))?.abs();
        if (marker != null) {
          final markerText = marker.group(0)!.toLowerCase();
          isIncome = RegExp(r'cr|credit|deposit|received').hasMatch(markerText);
        } else {
          review = true;
        }
      }

      if (amount == null || amount <= 0) continue;
      var description = afterDate;
      for (final match in numericMatches.reversed) {
        description = description.replaceRange(match.start, match.end, ' ');
      }
      description = description
          .replaceAll(
              RegExp(
                  r'\b(CR|CREDIT|DEPOSIT|RECEIVED|DR|DEBIT|WITHDRAWAL|PAID)\b',
                  caseSensitive: false),
              ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (description.isEmpty) continue;

      output.add(_buildImportedRow(
        date: date,
        description: description,
        amount: amount,
        isIncome: isIncome,
        needsReview: review || !isPdf,
      ));
    }
    return _removeDuplicatePreviewRows(output);
  }

  ImportedRow _buildImportedRow({
    required String date,
    required String description,
    required double amount,
    required bool isIncome,
    required bool needsReview,
  }) {
    final category = suggestCategory(description);
    final available = subcategories[category] ?? const <String>[];
    final subcategory = suggestSub(category, description);
    final knownMerchant = RegExp(
      r'swiggy|zomato|restaurant|amazon|flipkart|myntra|netflix|spotify|hotstar|'
      r'udemy|coursera|salary|payroll|rent|tneb|bescom|electricity|airtel|jio|'
      r'petrol|fuel|indian oil|hospital|apollo|medplus|pharmacy|grocery|dmart|'
      r'bigbasket|uber|ola|rapido|railway|metro|water|broadband|insurance|'
      r'loan|emi|interest',
      caseSensitive: false,
    ).hasMatch(description);

    return ImportedRow(
      date: date,
      description: description,
      category: category,
      subcategory: available.contains(subcategory)
          ? subcategory
          : (available.isNotEmpty ? available.first : 'Other'),
      amount: amount,
      isIncome: isIncome,
      needsReview: needsReview || (!isIncome && !knownMerchant),
      incomeSource: _guessIncomeSource(description),
    );
  }

  List<ImportedRow> _removeDuplicatePreviewRows(List<ImportedRow> input) {
    final seen = <String>{};
    return input.where((row) {
      final key = '${row.date}|${row.description.toLowerCase()}|'
          '${row.amount.toStringAsFixed(2)}|${row.isIncome}';
      return seen.add(key);
    }).toList();
  }

  Future<void> importSelected() async {
    final selected = rows.where((row) => row.selected).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Select at least one transaction to import.')),
      );
      return;
    }

    var expenseCount = 0;
    var incomeCount = 0;
    var duplicateCount = 0;

    final existingIncomes = await ExpenseDb.instance.allIncomes();
    final incomeFingerprints = existingIncomes
        .map((income) =>
            '${income.date}|${income.note.toLowerCase()}|${income.amount.toStringAsFixed(2)}')
        .toSet();

    for (final row in selected) {
      if (row.isIncome) {
        final fingerprint =
            '${row.date}|${row.description.toLowerCase()}|${row.amount.toStringAsFixed(2)}';
        if (!incomeFingerprints.add(fingerprint)) {
          duplicateCount++;
          continue;
        }
        await ExpenseDb.instance.addIncome(Income(
          date: row.date,
          source: row.incomeSource,
          amount: row.amount,
          note: row.description,
        ));
        incomeCount++;
      } else {
        final fingerprint =
            '${row.date}|${row.description.toLowerCase()}|${row.amount.toStringAsFixed(2)}';
        final before = await ExpenseDb.instance.all();
        final alreadyExists = before.any((expense) =>
            expense.fingerprint == fingerprint ||
            (expense.date == row.date &&
                expense.note.toLowerCase() == row.description.toLowerCase() &&
                expense.amount.toStringAsFixed(2) ==
                    row.amount.toStringAsFixed(2)));
        if (alreadyExists) {
          duplicateCount++;
          continue;
        }
        await ExpenseDb.instance.add(Expense(
          date: row.date,
          category: row.category,
          subcategory: row.subcategory,
          amount: row.amount,
          note: row.description,
          source: 'Bank statement',
          fingerprint: fingerprint,
        ));
        expenseCount++;
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$expenseCount expense(s) and $incomeCount income record(s) imported. '
          '$duplicateCount duplicate(s) skipped.',
        ),
      ),
    );
    Navigator.pop(context);
  }

  Widget _transactionTypeChip(ImportedRow row) {
    final color = row.isIncome ? kGreenDark : const Color(0xFFE16A59);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        row.isIncome ? 'INCOME' : 'EXPENSE',
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _MintPageBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
            children: [
              const _MintPageHeader(
                title: 'File Upload',
                subtitle: 'Import bank statements privately on this device.',
                icon: Icons.cloud_upload_rounded,
              ),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFE4F5F1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.cloud_upload_rounded,
                        size: 48, color: Color(0xFF008C83)),
                    const SizedBox(height: 8),
                    const Text('Upload your bank statement',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                    const Text(
                        'PDF, CSV or Excel files • Processed on this device',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54)),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: loading ? null : pick,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Choose File'),
                    ),
                  ],
                ),
              ),
              if (loading)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (filename.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text('File: $filename',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(error, style: const TextStyle(color: Colors.red)),
                ),
              if (importNote.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(importNote,
                      style:
                          const TextStyle(color: Colors.black54, fontSize: 12)),
                ),
              if (rows.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  '${rows.length} transaction(s) detected – review before importing',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                ...rows.asMap().entries.map((entry) {
                  final index = entry.key;
                  final row = entry.value;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          CheckboxListTile(
                            value: row.selected,
                            onChanged: (value) =>
                                setState(() => row.selected = value ?? false),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(row.description,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                ),
                                const SizedBox(width: 6),
                                _transactionTypeChip(row),
                              ],
                            ),
                            subtitle: Text(
                              '${row.date} • ${money(row.amount)}'
                              '${row.needsReview ? ' • Needs Review' : ''}',
                            ),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                          ),
                          if (row.needsReview)
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: EdgeInsets.only(bottom: 8, left: 4),
                                child: Text(
                                    'Please verify transaction type and category.',
                                    style: TextStyle(
                                        color: Color(0xFFB45309),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ),
                          if (row.isIncome)
                            DropdownButtonFormField<String>(
                              key:
                                  ValueKey('income-$index-${row.incomeSource}'),
                              initialValue: row.incomeSource,
                              isExpanded: true,
                              decoration: _decoration('Income source'),
                              items: const [
                                'Salary',
                                'Business',
                                'Freelance',
                                'FD Interest',
                                'Other'
                              ]
                                  .map((value) => DropdownMenuItem(
                                      value: value, child: Text(value)))
                                  .toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => row.incomeSource = value);
                                }
                              },
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    key: ValueKey(
                                        'category-$index-${row.category}'),
                                    initialValue:
                                        categories.contains(row.category)
                                            ? row.category
                                            : categories.first,
                                    isExpanded: true,
                                    decoration: _decoration('Category'),
                                    items: categories
                                        .map((value) => DropdownMenuItem(
                                            value: value, child: Text(value)))
                                        .toList(),
                                    onChanged: (value) {
                                      if (value == null) return;
                                      setState(() {
                                        row.category = value;
                                        final options =
                                            subcategories[value] ?? [];
                                        row.subcategory = options.isNotEmpty
                                            ? suggestSub(value, row.description)
                                            : '';
                                        if (!options
                                                .contains(row.subcategory) &&
                                            options.isNotEmpty) {
                                          row.subcategory = options.first;
                                        }
                                      });
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    key: ValueKey(
                                        'subcategory-$index-${row.category}-${row.subcategory}'),
                                    initialValue: (subcategories[
                                                    row.category] ??
                                                [])
                                            .contains(row.subcategory)
                                        ? row.subcategory
                                        : ((subcategories[row.category] ?? [])
                                                .isNotEmpty
                                            ? (subcategories[row.category] ??
                                                    [])
                                                .first
                                            : null),
                                    isExpanded: true,
                                    decoration: _decoration('Subcategory'),
                                    items: (subcategories[row.category] ?? [])
                                        .map((value) => DropdownMenuItem(
                                            value: value,
                                            child: Text(value,
                                                overflow:
                                                    TextOverflow.ellipsis)))
                                        .toList(),
                                    onChanged: (value) {
                                      if (value != null) {
                                        setState(() => row.subcategory = value);
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: loading ? null : importSelected,
                  child: const Text('Import Selected Transactions'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
