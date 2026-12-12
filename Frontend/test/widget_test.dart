import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaiman_observer/main.dart';
import 'package:kaiman_observer/models/computer.dart';
import 'package:kaiman_observer/models/computer_stats.dart';
import 'package:kaiman_observer/screens/widgets/stat_gauge.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ComputerStats.fromJson', () {
    test('parses valid CPU, RAM and GPU metrics', () {
      final stats = ComputerStats.fromJson({
        'CPU_INFO': {'CpuTotal': 45.0, 'TempCurrent': 62.5},
        'RAM_INFO': {'RamUsed': 8.0, 'RamTotal': 16.0},
        'GPU_INFO': {
          'GpuVramUsed': 4.0,
          'GpuVramTotal': 8.0,
          'GpuTemp': 58.0,
          'GpuWatts': 115.5,
        },
      });

      expect(stats.cpuUsage, closeTo(0.45, 0.001));
      expect(stats.cpuTemperature, closeTo(62.5, 0.001));
      expect(stats.ramFraction, closeTo(0.5, 0.001));
      expect(stats.gpuUsage, closeTo(0.5, 0.001));
      expect(stats.gpuTemperature, closeTo(58.0, 0.001));
      expect(stats.gpuPower, closeTo(115.5, 0.001));
    });

    test('handles zero GPU VRAM total without producing NaN', () {
      final stats = ComputerStats.fromJson({
        'CPU_INFO': {'CpuTotal': 10.0},
        'RAM_INFO': {'RamUsed': 2.0, 'RamTotal': 8.0},
        'GPU_INFO': {'GpuVramUsed': 0.0, 'GpuVramTotal': 0.0, 'GpuTemp': 0.0},
      });

      expect(stats.gpuUsage.isNaN, isFalse);
      expect(stats.gpuUsage, 0.0);
    });

    test('handles empty payload safely', () {
      final stats = ComputerStats.fromJson(const {});

      expect(stats.cpuUsage, 0.0);
      expect(stats.cpuTemperature, isNull);
      expect(stats.ramFraction, 0.0);
      expect(stats.gpuUsage, 0.0);
    });
  });

  test('Computer serializes and deserializes cleanly', () {
    const original = Computer(
      id: 'pc-1',
      name: 'Desktop',
      ip: '192.168.1.20',
      port: 8080,
      monitoringEnabled: false,
    );

    final restored = Computer.fromJson(original.toJson());
    expect(restored.id, original.id);
    expect(restored.name, original.name);
    expect(restored.endpoint, '192.168.1.20:8080');
    expect(restored.monitoringEnabled, isFalse);
  });

  testWidgets('StatGauge safely renders NaN as 0%', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StatGauge(value: double.nan, label: 'VRAM'),
        ),
      ),
    );

    expect(find.text('0%'), findsOneWidget);
    expect(find.text('VRAM'), findsOneWidget);
  });

  testWidgets('KaimanObserverApp renders empty state and opens add form', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    await tester.pumpWidget(const KaimanObserverApp());
    await tester.pumpAndSettle();

    expect(find.text('Kaiman Observer'), findsOneWidget);
    expect(find.text('Nenhum computador cadastrado'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(find.text('Adicionar computador'), findsOneWidget);
  });
}
