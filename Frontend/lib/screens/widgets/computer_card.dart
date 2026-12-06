import 'package:flutter/material.dart';

import '../../models/computer.dart';
import '../../models/computer_stats.dart';
import '../../services/websocket_service.dart';
import 'stat_gauge.dart';

class ComputerCard extends StatelessWidget {
  const ComputerCard({
    super.key,
    required this.computer,
    required this.service,
    required this.onTap,
  });

  final Computer computer;
  final WebSocketService service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final stats = service.stats;
        final online = service.isOnline && stats != null;

        return Material(
          color: Theme.of(context).cardTheme.color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .55),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              child: online
                  ? _OnlineContent(computer: computer, stats: stats)
                  : _OfflineContent(computer: computer, service: service),
            ),
          ),
        );
      },
    );
  }
}

class _OnlineContent extends StatelessWidget {
  const _OnlineContent({required this.computer, required this.stats});
  final Computer computer;
  final ComputerStats stats;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Header(computer: computer, online: true),
        const SizedBox(height: 14),
        Row(
          children: [
            StatGauge(value: stats.cpuUsage, label: 'CPU'),
            const SizedBox(width: 18),
            StatGauge(value: stats.ramFraction, label: 'RAM'),
            const SizedBox(width: 14),
            Container(
              width: 1,
              height: 58,
              color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .7),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Row(
                children: [
                  Icon(
                    Icons.thermostat_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _temperature(stats.cpuTemperature),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'CPU Temp',
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 22),
          ],
        ),
      ],
    );
  }

  static String _temperature(double? value) =>
      value == null ? '--' : '${value.toStringAsFixed(1)}°C';
}

class _OfflineContent extends StatelessWidget {
  const _OfflineContent({required this.computer, required this.service});
  final Computer computer;
  final WebSocketService service;

  @override
  Widget build(BuildContext context) {
    final connecting = service.status == ComputerConnectionStatus.connecting;

    return Row(
      children: [
        Icon(
          Icons.desktop_access_disabled_outlined,
          size: 40,
          color: Theme.of(context).colorScheme.outline,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _Header(computer: computer, online: false, connecting: connecting),
        ),
        IconButton(
          tooltip: 'Tentar novamente',
          onPressed: connecting ? null : service.retry,
          icon: const Icon(Icons.refresh),
        ),
        const Icon(Icons.chevron_right, size: 22),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.computer, required this.online, this.connecting = false});
  final Computer computer;
  final bool online;
  final bool connecting;

  @override
  Widget build(BuildContext context) {
    final color = online
        ? const Color(0xFF3E8061)
        : connecting
            ? const Color(0xFF9A6A16)
            : Theme.of(context).colorScheme.outline;
    final status = online ? 'Online' : connecting ? 'Conectando...' : 'Offline';

    return Row(
      children: [
        Icon(Icons.desktop_windows_outlined, size: 38, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  const SizedBox(width: 7),
                  Text(status, style: TextStyle(fontSize: 12, color: color)),
                ],
              ),
              const SizedBox(height: 3),
              Text(computer.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(computer.endpoint, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
        if (online) const Icon(Icons.chevron_right, size: 22),
      ],
    );
  }
}
