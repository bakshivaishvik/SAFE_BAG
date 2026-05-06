import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Bag Monitor',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const BeaconMonitorPage(),
    );
  }
}

class BeaconMonitorPage extends StatefulWidget {
  const BeaconMonitorPage({super.key});

  @override
  State<BeaconMonitorPage> createState() => _BeaconMonitorPageState();
}

class _BeaconMonitorPageState extends State<BeaconMonitorPage> {
  final flutterReactiveBle = FlutterReactiveBle();

  // Replace this with your beacon's actual Service UUID if needed
  final String targetUUID = "12345678-1234-5678-1234-567812345678";

  List<DiscoveredDevice> _devices = [];
  String? _trackedDeviceId; // Changed from connected to tracked
  bool _isScanning = false;
  int? _currentRSSI;
  String _alertStatus = "Monitoring...";
  Color _alertColor = Colors.grey;
  DateTime? _lastSeen;

  StreamSubscription<DiscoveredDevice>? _scanSubscription;
  Timer? _signalCheckTimer;

  @override
  void initState() {
    super.initState();
    _requestPermissions();
    _startSignalLossChecker();
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
    _signalCheckTimer?.cancel();
    super.dispose();
  }

  Future<void> _requestPermissions() async {
    await Permission.bluetooth.request();
    await Permission.bluetoothScan.request();
    await Permission.bluetoothConnect.request();
    await Permission.location.request();
  }

  void _startScanning() {
    if (_isScanning) return;

    setState(() {
      _isScanning = true;
      _devices.clear();
      _alertStatus = "Scanning for beacon...";
      _alertColor = Colors.blue;
    });

    _scanSubscription = flutterReactiveBle.scanForDevices(
      withServices: [], // Add Uuid.parse(targetUUID) here if you ONLY want to see your specific beacon
      scanMode: ScanMode.lowLatency,
    ).listen((device) {
      setState(() {
        // Update or add device in our UI list
        int index = _devices.indexWhere((d) => d.id == device.id);
        if (index != -1) {
          _devices[index] = device;
        } else {
          _devices.add(device);
        }

        // If this is the device we are actively tracking, update its RSSI
        if (_trackedDeviceId != null && device.id == _trackedDeviceId) {
          _updateRSSI(device.rssi);
        }
      });
    }, onError: (error) {
      setState(() {
        _alertStatus = "Scan error: $error";
        _alertColor = Colors.red;
        _isScanning = false;
      });
    });
  }

  void _stopScanning() {
    _scanSubscription?.cancel();
    setState(() {
      _isScanning = false;
    });
  }

  void _updateRSSI(int rssi) {
    setState(() {
      _currentRSSI = rssi;
      _lastSeen = DateTime.now();

      // Trigger logic based on RSSI proximity
      if (rssi < -90) {
        _alertStatus = "⚠️ WARNING: Bag is far away! (RSSI: $rssi dBm)";
        _alertColor = Colors.orange;
        _showNotification(
            "Distance Alert", "Bag is approximately 10+ meters away");
      } else if (rssi < -70) {
        _alertStatus = "👀 Getting far (RSSI: $rssi dBm)";
        _alertColor = Colors.yellow[700]!;
      } else if (rssi < -50) {
        _alertStatus = "✅ Bag is close (RSSI: $rssi dBm)";
        _alertColor = Colors.green;
      } else {
        _alertStatus = "🟢 Bag is very close (RSSI: $rssi dBm)";
        _alertColor = Colors.green;
      }
    });
  }

  // Runs continuously in the background to check if the tracked bag stopped broadcasting
  void _startSignalLossChecker() {
    _signalCheckTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (_lastSeen != null && _trackedDeviceId != null) {
        Duration timeSinceLastSeen = DateTime.now().difference(_lastSeen!);
        if (timeSinceLastSeen.inSeconds > 5) {
          setState(() {
            _alertStatus =
                "🔴 CRITICAL: Signal lost for ${timeSinceLastSeen.inSeconds} seconds!";
            _alertColor = Colors.red;
          });
          _showNotification("CRITICAL ALERT",
              "Bag signal lost! Bag may be stolen or out of range.");
        }
      }
    });
  }

  void _showNotification(String title, String body) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(body),
        backgroundColor:
            title.contains("CRITICAL") ? Colors.red : Colors.orange,
        duration: Duration(seconds: title.contains("CRITICAL") ? 10 : 3),
        action: SnackBarAction(
          label: "OK",
          textColor: Colors.white,
          onPressed: () {},
        ),
      ),
    );
  }

  void _trackDevice(DiscoveredDevice device) {
    setState(() {
      _trackedDeviceId = device.id;
      _lastSeen = DateTime.now();
      _currentRSSI = device.rssi;
      _alertStatus = "Tracking Bag...";
      _alertColor = Colors.green;
    });

    // Ensure we are scanning so we keep getting RSSI updates
    if (!_isScanning) {
      _startScanning();
    }
  }

  void _stopTracking() {
    setState(() {
      _trackedDeviceId = null;
      _currentRSSI = null;
      _alertStatus = "Tracking stopped. Tap device to monitor.";
      _alertColor = Colors.grey;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Bag Monitor'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          if (_isScanning)
            IconButton(
              icon: const Icon(Icons.stop),
              onPressed: _stopScanning,
            )
          else
            IconButton(
              icon: const Icon(Icons.bluetooth_searching),
              onPressed: _startScanning,
            ),
        ],
      ),
      body: Column(
        children: [
          // Alert Status Card
          Card(
            margin: const EdgeInsets.all(16),
            color: _alertColor.withOpacity(0.1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Icon(
                    _alertColor == Colors.red
                        ? Icons.warning
                        : _alertColor == Colors.orange
                            ? Icons.info_outline
                            : _alertColor == Colors.green
                                ? Icons.check_circle
                                : Icons.bluetooth,
                    color: _alertColor,
                    size: 48,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _alertStatus,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: _alertColor,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (_currentRSSI != null && _trackedDeviceId != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      "Signal Strength: $_currentRSSI dBm",
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: ((_currentRSSI! + 100) / 50)
                          .clamp(0.0, 1.0), // Clamp prevents visual errors
                      backgroundColor: Colors.grey[300],
                      color: _alertColor,
                    ),
                  ],
                  if (_lastSeen != null && _trackedDeviceId != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      "Last seen: ${_lastSeen!.difference(DateTime.now()).inSeconds.abs()} seconds ago",
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Device List
          Expanded(
            child: _devices.isEmpty && !_isScanning
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.bluetooth_searching,
                            size: 64, color: Colors.grey),
                        const SizedBox(height: 16),
                        const Text(
                          "No devices found",
                          style: TextStyle(fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton(
                          onPressed: _startScanning,
                          child: const Text("Start Scanning"),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: _devices.length,
                    itemBuilder: (context, index) {
                      final device = _devices[index];
                      final isTracked = _trackedDeviceId == device.id;

                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        shape: isTracked
                            ? RoundedRectangleBorder(
                                side: const BorderSide(
                                    color: Colors.blue, width: 2),
                                borderRadius: BorderRadius.circular(8))
                            : null,
                        child: ListTile(
                          leading: Icon(
                            isTracked ? Icons.radar : Icons.bluetooth,
                            color: isTracked ? Colors.blue : Colors.grey,
                          ),
                          title: Text(
                            device.name.isNotEmpty
                                ? device.name
                                : "Unknown Device",
                            style: TextStyle(
                              fontWeight: isTracked
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          subtitle: Text(
                            "ID: ${device.id.substring(0, 8)}...\nRSSI: ${device.rssi} dBm",
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: isTracked
                              ? ElevatedButton(
                                  onPressed: _stopTracking,
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.grey[200]),
                                  child: const Text("Stop",
                                      style: TextStyle(color: Colors.black)),
                                )
                              : ElevatedButton(
                                  onPressed: () => _trackDevice(device),
                                  child: const Text("Track"),
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
