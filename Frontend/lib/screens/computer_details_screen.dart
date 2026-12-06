import 'package:flutter/material.dart';

import '../models/computer.dart';
import '../models/computer_stats.dart';
import '../services/websocket_service.dart';
import 'computer_form_screen.dart';
import 'widgets/stat_gauge.dart';

class ComputerDetailsScreen extends StatelessWidget {
  const ComputerDetailsScreen({
    super.key,
    required this.computer,
    required this.service,
  });

  final Computer computer;
  final WebSocketService service;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final stats = service.stats;
        final online = service.isOnline && stats != null;

        return Scaffold(

          appBar: AppBar(
            leading: BackButton(onPressed: () => Navigator.of(context).pop()),
            title: Text(computer.name),
            actions: [
              PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value != 'edit') return;
                  final updated = await Navigator.of(context).push<Computer>(
                    MaterialPageRoute(builder: (_) => ComputerFormScreen(computer: computer)),
                  );
                  if (context.mounted && updated != null) {
                    Navigator.of(context).pop(updated);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar computador')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
            children: [
              _ComputerHeader(
                computer: computer,
                online: online,
                onEdit: () async {
                  final updated = await Navigator.of(context).push<Computer>(
                    MaterialPageRoute(builder: (_) => ComputerFormScreen(computer: computer)),
                  );
                  if (context.mounted && updated != null) {
                    Navigator.of(context).pop(updated);
                  }
                },
              ),
              const SizedBox(height: 10),
              if (online)
                ..._onlineModules(context, stats)
              else
                _OfflinePanel(service: service),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _onlineModules(BuildContext context, ComputerStats stats) {
    return [
      _ModuleCard(
        icon: Icons.memory_outlined,
        title: 'CPU',
        gauge: StatGauge(value: stats.cpuUsage, label: 'CPU', size: 82),
        metrics: [
          _Metric('Temperatura', _temperature(stats.cpuTemperature)),
          _Metric('Uso atual', '${(stats.cpuUsage * 100).round()}%'),
        ],
      ),
      const SizedBox(height: 10),
      _ModuleCard(
        icon: Icons.memory,
        title: 'Memória RAM',
        gauge: StatGauge(value: stats.ramFraction, label: 'RAM', size: 82),
        metrics: [
          _Metric('Em uso', '${stats.ramUsed.toStringAsFixed(1)} GiB'),
          _Metric('Total', '${stats.ramTotal.toStringAsFixed(1)} GiB'),
        ],
      ),
      const SizedBox(height: 10),
      _ModuleCard(
        icon: Icons.monitor_outlined,
        title: 'GPU',
        gauge: StatGauge(value: stats.gpuUsage, label: 'VRAM', size: 82),
        metrics: [
          _Metric('Temperatura', '${stats.gpuTemperature.toStringAsFixed(1)}°C'),
          _Metric('Power', stats.gpuPower == null ? '--' : '${stats.gpuPower!.toStringAsFixed(1)} W'),
        ],
      ),
    ];
  }

  static String _temperature(double? value) =>
      value == null ? '--' : '${value.toStringAsFixed(1)}°C';
}

class _ComputerHeader extends StatelessWidget {
  const _ComputerHeader({required this.computer, required this.online, required this.onEdit});
  final Computer computer;
  final bool online;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final color = online ? const Color(0xFF4A896C) : const Color(0xFFD85C5C);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        child: Row(
          children: [
            Icon(Icons.desktop_windows_outlined, size: 42, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(computer.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  Text(computer.endpoint, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                      const SizedBox(width: 7),
                      Text(online ? 'Online' : 'Offline', style: TextStyle(fontSize: 12, color: color)),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onEdit,
              icon: Icon(Icons.edit_outlined, color: Theme.of(context).colorScheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.icon, required this.title, required this.gauge, required this.metrics});
  final IconData icon;
  final String title;
  final Widget gauge;
  final List<_Metric> metrics;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, size: 22, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                const Icon(Icons.keyboard_arrow_down, size: 20),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                gauge,
                const SizedBox(width: 28),
                Expanded(
                  child: Column(
                    children: [
                      for (final metric in metrics)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(child: Text(metric.label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant))),
                              const SizedBox(width: 12),
                              Text(metric.value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric {
  const _Metric(this.label, this.value);
  final String label;
  final String value;
}

class _OfflinePanel extends StatelessWidget {
  const _OfflinePanel({required this.service});
  final WebSocketService service;

  @override
  Widget build(BuildContext context) {
    final connecting = service.status == ComputerConnectionStatus.connecting;
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 30, 20, 20),
        child: Column(
          children: [
            Icon(Icons.desktop_access_disabled_outlined, size: 72, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 14),
            const Text('Computador offline', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(
              connecting ? 'Verificando a conexão...' : 'O computador não respondeu à última tentativa.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 22),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Possíveis causas', style: TextStyle(fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary)),
            ),
            const SizedBox(height: 7),
            const Align(
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• O computador está desligado'),
                  Text('• A rede está indisponível'),
                  Text('• Endereço IP ou porta incorretos'),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: connecting ? null : service.retry,
                icon: const Icon(Icons.refresh),
                label: Text(connecting ? 'Verificando...' : 'Tentar novamente'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
