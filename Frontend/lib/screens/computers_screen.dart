import 'package:flutter/material.dart';

import '../models/computer.dart';
import '../services/computer_storage.dart';
import '../services/websocket_service.dart';
import 'computer_details_screen.dart';
import 'computer_form_screen.dart';
import 'widgets/computer_card.dart';

class ComputersScreen extends StatefulWidget {
  const ComputersScreen({super.key});

  @override
  State<ComputersScreen> createState() => _ComputersScreenState();
}

class _ComputersScreenState extends State<ComputersScreen> {
  List<Computer> _computers = [];
  final Map<String, WebSocketService> _services = {};
  final ComputerStorage _storage = ComputerStorage();
  bool _loading = true;


  @override
  void initState() {
    super.initState();
    _loadComputers();
  }

  Future<void> _loadComputers() async {
    final computers = await _storage.load();

    if (!mounted) return;

    setState(() {
      _computers = computers;
      _loading = false;
    });

    for (final computer in _computers) {
      _createService(computer);
    }
  }
  void _createService(Computer computer) {
    final service = WebSocketService(computer);
    _services[computer.id] = service;
    service.connect();
  }

  Future<void> _addComputer() async {
    final computer = await Navigator.of(context).push<Computer>(
      MaterialPageRoute(builder: (_) => const ComputerFormScreen()),
    );
    if (computer == null || !mounted) return;

    setState(() {
      _computers.add(computer);
    });

    await _storage.save(_computers);

    _createService(computer);
  }

  Future<void> _openComputer(Computer computer) async {
    final service = _services[computer.id];
    if (service == null) return;

    final updated = await Navigator.of(context).push<Computer>(
      MaterialPageRoute(
        builder: (_) => ComputerDetailsScreen(
          computer: computer,
          service: service,
        ),
      ),
    );

    if (updated == null || !mounted) return;

    final oldService = _services.remove(computer.id);
    oldService?.dispose();

    setState(() {
      final index = _computers.indexWhere(
            (item) => item.id == computer.id,
      );

      if (index != -1) {
        _computers[index] = updated;
      }
    });

    await _storage.save(_computers);

    _createService(updated);
  }

  @override
  void dispose() {
    for (final service in _services.values) {
      service.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kaiman Observer'),
        actions: [
          PopupMenuButton<String>(
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'refresh', child: Text('Atualizar conexões')),
            ],
            onSelected: (value) {
              if (value == 'refresh') {
                for (final service in _services.values) {
                  service.retry();
                }
              }
            },
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 100),
        itemCount: _computers.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, index) {
          final computer = _computers[index];
          return ComputerCard(
            computer: computer,
            service: _services[computer.id]!,
            onTap: () => _openComputer(computer),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addComputer,
        child: const Icon(Icons.add),
      ),
    );
  }
}
