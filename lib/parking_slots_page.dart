import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

// =====================
// DATABASE HELPER
// =====================

class DBHelper {
  static Database? _db;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDB();
    return _db!;
  }

  static Future<Database> _initDB() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'parking.db');

    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE records (
            id       INTEGER PRIMARY KEY AUTOINCREMENT,
            slot     INTEGER NOT NULL,
            imgPath  TEXT NOT NULL,
            entry    TEXT NOT NULL,
            exit     TEXT,
            note     TEXT,
            archived INTEGER NOT NULL DEFAULT 0
          )
        ''');
      },
    );
  }

  static Future<int> insertRecord(ParkingRecord r) async {
    final db = await database;
    return db.insert('records', {
      'slot': r.slotNumber,
      'imgPath': r.imagePath,
      'entry': r.entryTime.toIso8601String(),
      'exit': r.exitTime?.toIso8601String(),
      'note': r.plateNote ?? '',
      'archived': 0,
    });
  }

  static Future<List<ParkingRecord>> getActiveRecords() async {
    final db = await database;
    final rows =
    await db.query('records', where: 'archived = ?', whereArgs: [0]);
    return rows.map((r) => ParkingRecord.fromRow(r)).toList();
  }

  static Future<List<ParkingRecord>> getArchivedRecords() async {
    final db = await database;
    final rows = await db.query('records',
        where: 'archived = ?', whereArgs: [1], orderBy: 'exit DESC');
    return rows.map((r) => ParkingRecord.fromRow(r)).toList();
  }

  static Future<void> archiveRecord(int id) async {
    final db = await database;
    await db.update(
      'records',
      {'archived': 1, 'exit': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Future<void> deleteRecord(int id, String imgPath) async {
    final db = await database;
    await db.delete('records', where: 'id = ?', whereArgs: [id]);
    final file = File(imgPath);
    if (await file.exists()) await file.delete();
  }
}

// =====================
// MODEL
// =====================

class ParkingRecord {
  final int? id;
  final int slotNumber;
  final String imagePath;
  final DateTime entryTime;
  final String? plateNote;
  final bool isArchived;
  final DateTime? exitTime;

  ParkingRecord({
    this.id,
    required this.slotNumber,
    required this.imagePath,
    required this.entryTime,
    this.plateNote,
    this.isArchived = false,
    this.exitTime,
  });

  factory ParkingRecord.fromRow(Map<String, dynamic> row) {
    return ParkingRecord(
      id: row['id'] as int?,
      slotNumber: row['slot'] as int,
      imagePath: row['imgPath'] as String,
      entryTime: DateTime.parse(row['entry'] as String),
      plateNote: row['note'] as String?,
      isArchived: (row['archived'] as int) == 1,
      exitTime:
      row['exit'] != null ? DateTime.parse(row['exit'] as String) : null,
    );
  }
}

// =====================
// SLOTS PAGE
// =====================

class ParkingSlotsPage extends StatefulWidget {
  const ParkingSlotsPage({super.key});

  @override
  State<ParkingSlotsPage> createState() => _ParkingSlotsPageState();
}

class _ParkingSlotsPageState extends State<ParkingSlotsPage> {
  final ImagePicker _picker = ImagePicker();
  Map<int, ParkingRecord> _activeRecords = {};

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final list = await DBHelper.getActiveRecords();
    final Map<int, ParkingRecord> map = {};
    for (final r in list) {
      map[r.slotNumber] = r;
    }
    setState(() => _activeRecords = map);
  }

  Future<void> _addCarToSlot(int slotNumber) async {
    final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera, imageQuality: 75);
    if (photo == null) return;

    // حفظ الصورة محلياً بشكل دائم
    final appDir = await getApplicationDocumentsDirectory();
    final fileName =
        'slot${slotNumber}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final savedPath = p.join(appDir.path, fileName);
    await File(photo.path).copy(savedPath);

    String plateNote = '';
    if (mounted) {
      final note = await _showNoteDialog();
      if (note != null) plateNote = note;
    }

    final record = ParkingRecord(
      slotNumber: slotNumber,
      imagePath: savedPath,
      entryTime: DateTime.now(),
      plateNote: plateNote,
    );
    await DBHelper.insertRecord(record);
    await _loadRecords();
  }

  Future<String?> _showNoteDialog() async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('ملاحظة (اختياري)',
            style: TextStyle(fontFamily: 'Cairo')),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'رقم اللوحة أو ملاحظة...',
            hintStyle: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('تخطي', style: TextStyle(fontFamily: 'Cairo')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('حفظ', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
  }

  Future<void> _archiveCar(ParkingRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('تأكيد الخروج',
            style: TextStyle(fontFamily: 'Cairo')),
        content: Text(
          'هل تريد نقل سيارة الموقف ${record.slotNumber} إلى الأرشيف؟',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
            const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          ElevatedButton(
            style:
            ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('نعم، أرشف',
                style: TextStyle(color: Colors.white, fontFamily: 'Cairo')),
          ),
        ],
      ),
    );

    if (confirmed == true && record.id != null) {
      await DBHelper.archiveRecord(record.id!);
      await _loadRecords();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('مواقف الكراجات',
            style: TextStyle(fontFamily: 'Cairo')),
        centerTitle: true,
        backgroundColor: const Color(0xFF1A2A4A),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            tooltip: 'الأرشيف',
            onPressed: () async {
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const ArchivePage()));
              await _loadRecords();
            },
          )
        ],
      ),
      backgroundColor: const Color(0xFFF0F4F8),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: GridView.builder(
          itemCount: 4,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 0.78,
          ),
          itemBuilder: (ctx, index) {
            final slotNum = index + 1;
            final record = _activeRecords[slotNum];
            final bool occupied = record != null;
            return _SlotCard(
              slotNumber: slotNum,
              record: record,
              occupied: occupied,
              onAddCar: () => _addCarToSlot(slotNum),
              onArchive: occupied ? () => _archiveCar(record!) : null,
            );
          },
        ),
      ),
    );
  }
}

// =====================
// SLOT CARD
// =====================

class _SlotCard extends StatelessWidget {
  final int slotNumber;
  final ParkingRecord? record;
  final bool occupied;
  final VoidCallback onAddCar;
  final VoidCallback? onArchive;

  const _SlotCard({
    required this.slotNumber,
    required this.record,
    required this.occupied,
    required this.onAddCar,
    this.onArchive,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: occupied ? const Color(0xFFE53935) : const Color(0xFF43A047),
          width: 2.5,
        ),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.07),
              blurRadius: 12,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: occupied
                  ? const Color(0xFFE53935)
                  : const Color(0xFF43A047),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(17),
                topRight: Radius.circular(17),
              ),
            ),
            padding:
            const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('موقف $slotNumber',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        fontFamily: 'Cairo')),
                Icon(
                    occupied ? Icons.directions_car : Icons.local_parking,
                    color: Colors.white,
                    size: 20),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: occupied
                  ? _OccupiedBody(record: record!, onArchive: onArchive!)
                  : _FreeBody(onAddCar: onAddCar),
            ),
          ),
        ],
      ),
    );
  }
}

// =====================
// OCCUPIED BODY
// =====================

class _OccupiedBody extends StatelessWidget {
  final ParkingRecord record;
  final VoidCallback onArchive;

  const _OccupiedBody({required this.record, required this.onArchive});

  String _formatTime(DateTime dt) =>
      DateFormat('yyyy/MM/dd\nhh:mm a').format(dt);

  String _duration(DateTime from) {
    final diff = DateTime.now().difference(from);
    return '${diff.inHours}س ${diff.inMinutes % 60}د';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(record.imagePath),
              fit: BoxFit.cover,
              width: double.infinity,
              errorBuilder: (_, __, ___) => Container(
                color: const Color(0xFFECEFF1),
                child: const Center(
                    child: Icon(Icons.directions_car,
                        size: 40, color: Color(0xFFB0BEC5))),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        _row(Icons.access_time, _formatTime(record.entryTime)),
        _row(Icons.timer_outlined, 'المدة: ${_duration(record.entryTime)}'),
        if (record.plateNote != null && record.plateNote!.isNotEmpty)
          _row(Icons.note_outlined, record.plateNote!),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          height: 32,
          child: ElevatedButton.icon(
            onPressed: onArchive,
            icon: const Icon(Icons.logout, size: 14),
            label: const Text('خروج → أرشف',
                style: TextStyle(fontSize: 11, fontFamily: 'Cairo')),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53935),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Row(children: [
      Icon(icon, size: 13, color: const Color(0xFF607D8B)),
      const SizedBox(width: 4),
      Expanded(
          child: Text(text,
              style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF455A64),
                  fontFamily: 'Cairo'),
              overflow: TextOverflow.ellipsis)),
    ]),
  );
}

// =====================
// FREE BODY
// =====================

class _FreeBody extends StatelessWidget {
  final VoidCallback onAddCar;
  const _FreeBody({required this.onAddCar});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.local_parking, size: 48, color: Color(0xFF43A047)),
        const SizedBox(height: 8),
        const Text('فارغ',
            style: TextStyle(
                fontSize: 14,
                color: Color(0xFF43A047),
                fontWeight: FontWeight.bold,
                fontFamily: 'Cairo')),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 36,
          child: ElevatedButton.icon(
            onPressed: onAddCar,
            icon: const Icon(Icons.camera_alt, size: 16),
            label: const Text('تصوير سيارة',
                style: TextStyle(fontSize: 12, fontFamily: 'Cairo')),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1A2A4A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
      ],
    );
  }
}

// =====================
// ARCHIVE PAGE
// =====================

class ArchivePage extends StatefulWidget {
  const ArchivePage({super.key});

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  List<ParkingRecord> _archivedRecords = [];

  @override
  void initState() {
    super.initState();
    _loadArchive();
  }

  Future<void> _loadArchive() async {
    final list = await DBHelper.getArchivedRecords();
    setState(() => _archivedRecords = list);
  }

  Future<void> _deleteRecord(ParkingRecord r) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('حذف السجل', style: TextStyle(fontFamily: 'Cairo')),
        content: const Text('هل تريد حذف هذا السجل نهائياً؟',
            style: TextStyle(fontFamily: 'Cairo')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child:
              const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo'))),
          ElevatedButton(
            style:
            ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف',
                style: TextStyle(color: Colors.white, fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
    if (confirmed == true && r.id != null) {
      await DBHelper.deleteRecord(r.id!, r.imagePath);
      await _loadArchive();
    }
  }

  String _duration(ParkingRecord r) {
    if (r.exitTime == null) return '-';
    final diff = r.exitTime!.difference(r.entryTime);
    return '${diff.inHours}س ${diff.inMinutes % 60}د';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('أرشيف المواقف',
            style: TextStyle(fontFamily: 'Cairo')),
        centerTitle: true,
        backgroundColor: const Color(0xFF1A2A4A),
        foregroundColor: Colors.white,
      ),
      backgroundColor: const Color(0xFFF0F4F8),
      body: _archivedRecords.isEmpty
          ? const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.archive_outlined,
                size: 60, color: Color(0xFFB0BEC5)),
            SizedBox(height: 12),
            Text('لا يوجد سجلات في الأرشيف',
                style: TextStyle(
                    fontSize: 16,
                    color: Color(0xFF90A4AE),
                    fontFamily: 'Cairo')),
          ],
        ),
      )
          : ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _archivedRecords.length,
        itemBuilder: (ctx, i) {
          final r = _archivedRecords[i];
          return _ArchiveCard(
              record: r,
              duration: _duration(r),
              onDelete: () => _deleteRecord(r));
        },
      ),
    );
  }
}

// =====================
// ARCHIVE CARD
// =====================

class _ArchiveCard extends StatelessWidget {
  final ParkingRecord record;
  final String duration;
  final VoidCallback onDelete;

  const _ArchiveCard(
      {required this.record,
        required this.duration,
        required this.onDelete});

  String _fmt(DateTime? dt) =>
      dt == null ? '-' : DateFormat('yyyy/MM/dd – hh:mm a').format(dt);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, 3))
        ],
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                bottomLeft: Radius.circular(16)),
            child: Image.file(File(record.imagePath),
                width: 90,
                height: 110,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                    width: 90,
                    height: 110,
                    color: const Color(0xFFECEFF1),
                    child: const Icon(Icons.directions_car,
                        size: 36, color: Color(0xFFB0BEC5)))),
          ),
          Expanded(
            child: Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                            color: const Color(0xFF1A2A4A),
                            borderRadius: BorderRadius.circular(20)),
                        child: Text('موقف ${record.slotNumber}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'Cairo')),
                      ),
                      GestureDetector(
                        onTap: onDelete,
                        child: const Icon(Icons.delete_outline,
                            size: 20, color: Color(0xFFE53935)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _row(Icons.login, 'دخول: ${_fmt(record.entryTime)}'),
                  _row(Icons.logout, 'خروج: ${_fmt(record.exitTime)}'),
                  _row(Icons.timer_outlined, 'المدة: $duration'),
                  if (record.plateNote != null &&
                      record.plateNote!.isNotEmpty)
                    _row(Icons.note_outlined, record.plateNote!),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 3),
    child: Row(children: [
      Icon(icon, size: 13, color: const Color(0xFF607D8B)),
      const SizedBox(width: 5),
      Expanded(
          child: Text(text,
              style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF455A64),
                  fontFamily: 'Cairo'),
              overflow: TextOverflow.ellipsis)),
    ]),
  );
}