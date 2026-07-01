import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'services/gps_service.dart';
import 'providers/gps_tracker_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GPSService().requestPermissions();
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GPS Tracker',
      theme: ThemeData(useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Inicializar
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(gpsTrackerProvider.notifier).initialize();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      ref.read(gpsTrackerProvider.notifier).saveOnAppClose();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _showStartRouteDialog(WidgetRef ref) {
    final notifier = ref.read(gpsTrackerProvider.notifier);
    notifier.startRoute();

    showDialog(
      context: context,
      builder: (_) => Consumer(
        builder: (context, ref, child) {
          final state = ref.watch(gpsTrackerProvider);

          return AlertDialog(
            title: const Text("Nueva ruta"),
            content: SizedBox(
              height: 250,
              child: Column(
                children: [
                  Text(state.routeName),
                  const SizedBox(height: 10),
                  DropdownButton<ActivityType>(
                    value: state.selectedActivity,
                    isExpanded: true,
                    items: state.activityTypes.map((e) {
                      return DropdownMenuItem(value: e, child: Text(e.name));
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        ref
                            .read(gpsTrackerProvider.notifier)
                            .setSelectedActivity(value);
                      }
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Cancelar"),
              ),
              ElevatedButton(
                onPressed: () {
                  ref
                      .read(gpsTrackerProvider.notifier)
                      .beginRecording(state.selectedActivity!);
                  Navigator.pop(context);
                },
                child: const Text("Empezar"),
              ),
            ],
          );
        },
      ),
    );
  }

  void _pauseResumeRoute(WidgetRef ref) {
    ref.read(gpsTrackerProvider.notifier).togglePause();
  }

  void _stopRoute(WidgetRef ref) async {
    final success = await ref.read(gpsTrackerProvider.notifier).stopRecording();

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Ruta guardada correctamente")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // ✅ Escuchar cambios de estado automáticamente
    final state = ref.watch(gpsTrackerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text("GPS Tracker")),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Ubicación
            Text(
              state.currentLocation,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 20),

            // Error si existe
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    state.error!,
                    style: TextStyle(color: Colors.red.shade900),
                  ),
                ),
              ),

            const SizedBox(height: 20),

            // Estado de grabación
            if (state.isRecording)
              Text(
                "Grabando: ${state.selectedActivity?.name}",
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),

            const SizedBox(height: 20),

            // Botones
            Wrap(
              spacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: !state.isRecording
                      ? () => _showStartRouteDialog(ref)
                      : null,
                  child: const Text("Grabar"),
                ),
                ElevatedButton(
                  onPressed: state.isRecording
                      ? () => _pauseResumeRoute(ref)
                      : null,
                  child: Text(state.isPaused ? "Reanudar" : "Pausar"),
                ),
                ElevatedButton(
                  onPressed: state.isRecording ? () => _stopRoute(ref) : null,
                  child: const Text("Parar"),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
