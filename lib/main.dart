import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:permission_handler/permission_handler.dart';

import 'firebase_options.dart';
import 'parking_slots_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SmartParkingApp(),
    );
  }
}

class SmartParkingApp extends StatefulWidget {
  const SmartParkingApp({super.key});

  @override
  State<SmartParkingApp> createState() => _SmartParkingAppState();
}

class _SmartParkingAppState extends State<SmartParkingApp> {
  final FlutterLocalNotificationsPlugin notifications =
  FlutterLocalNotificationsPlugin();

  int freeSlots = 0;
  int usedSlots = 0;

  late DatabaseReference freeRef;
  late DatabaseReference usedRef;

  @override
  void initState() {
    super.initState();
    _initNotifications();
    _requestPermission();
    _listenToParkingData();
  }

  void _initNotifications() {
    const androidInit = AndroidInitializationSettings('app_icon');
    const settings = InitializationSettings(android: androidInit);
    notifications.initialize(settings);
  }

  Future<void> _requestPermission() async {
    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }
  }

  Future<void> _showNotification(String title, String body) async {
    const androidDetails = AndroidNotificationDetails(
      'parking_channel',
      'Parking Notifications',
      channelDescription: 'Smart Parking Alerts',
      importance: Importance.max,
      priority: Priority.high,
    );
    const details = NotificationDetails(android: androidDetails);
    await notifications.show(0, title, body, details);
  }

  void _listenToParkingData() {
    freeRef = FirebaseDatabase.instance.ref("parking/free");
    usedRef = FirebaseDatabase.instance.ref("parking/used");

    freeRef.onValue.listen((event) {
      final data = event.snapshot.value;
      if (data != null) {
        setState(() {
          freeSlots = int.parse(data.toString());
        });
        if (freeSlots == 0) {
          _showNotification("Parking Full", "No free slots available!");
        }
      }
    });

    usedRef.onValue.listen((event) {
      final data = event.snapshot.value;
      if (data != null) {
        setState(() {
          usedSlots = int.parse(data.toString());
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Smart Parking System"),
        centerTitle: true,
        backgroundColor: Colors.blueGrey,
      ),
      backgroundColor: Colors.grey[200],
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text("Available Slots", style: TextStyle(fontSize: 22)),
            const SizedBox(height: 10),
            Text(
              "$freeSlots",
              style: TextStyle(
                fontSize: 60,
                fontWeight: FontWeight.bold,
                color: freeSlots == 0 ? Colors.red : Colors.green,
              ),
            ),
            const SizedBox(height: 25),
            const Text("Used Slots", style: TextStyle(fontSize: 22)),
            const SizedBox(height: 10),
            Text(
              "$usedSlots",
              style: const TextStyle(
                fontSize: 45,
                fontWeight: FontWeight.bold,
                color: Colors.orange,
              ),
            ),
            // زر جديد: الانتقال لصفحة إدارة المواقف
            const SizedBox(height: 40),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ParkingSlotsPage(),
                  ),
                );
              },
              icon: const Icon(Icons.garage_outlined),
              label: const Text(
                'إدارة الكراجات',
                style: TextStyle(fontSize: 16, fontFamily: 'Cairo'),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1A2A4A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}