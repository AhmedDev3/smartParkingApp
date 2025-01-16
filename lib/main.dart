import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:permission_handler/permission_handler.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(); // Initialize Firebase
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: GasSensorApp(),
    );
  }
}

class GasSensorApp extends StatefulWidget {
  @override
  _GasSensorAppState createState() => _GasSensorAppState();
}

class _GasSensorAppState extends State<GasSensorApp> {
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
  FlutterLocalNotificationsPlugin();
  int gasValue = 0; // To display gas value
  late DatabaseReference gasRef; // Reference to Firebase Realtime Database

  @override
  void initState() {
    super.initState();
    _initializeNotifications();
    _requestNotificationPermission();
    _listenToGasSensorData();
  }

  // Initialize notifications
  void _initializeNotifications() {
    const androidInitialize = AndroidInitializationSettings('app_icon'); // Ensure app_icon exists
    const initializationSettings =
    InitializationSettings(android: androidInitialize);
    flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      // Replace onSelectNotification with this:
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        // Handle notification click
        debugPrint("Notification clicked with payload: ${response.payload}");
      },
    );
  }


  // Request notification permissions for Android 13+
  Future<void> _requestNotificationPermission() async {
    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }
  }

  // Show notification
  Future<void> _showNotification(String title, String body) async {
    const androidDetails = AndroidNotificationDetails(
      'channel_id',
      'Gas Notifications',
      channelDescription: 'Notifications for gas levels',
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'ticker',
    );
    const generalNotificationDetails =
    NotificationDetails(android: androidDetails);

    await flutterLocalNotificationsPlugin.show(
      0, // Notification ID
      title,
      body,
      generalNotificationDetails,
    );
  }

  // Listen to gas sensor data in Firebase Realtime Database
  void _listenToGasSensorData() {
    // Correct relative path to the gas value
    gasRef = FirebaseDatabase.instance.ref('sensor/gasValue');

    gasRef.onValue.listen((event) {
      final data = event.snapshot.value;
      if (data != null) {
        setState(() {
          gasValue = int.parse(data.toString());
        });

        // Show notification if gas value exceeds 600
        if (gasValue >= 600) {
          _showNotification("Gas Leak Alert!", "Gas level is $gasValue.");
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Gas Sensor App")),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              "Gas Sensor Reading:",
              style: TextStyle(fontSize: 20),
            ),
            Text(
              "$gasValue",
              style: const TextStyle(
                fontSize: 50,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    gasRef.onDisconnect(); // Cleanup Firebase listeners
    super.dispose();
  }
}
