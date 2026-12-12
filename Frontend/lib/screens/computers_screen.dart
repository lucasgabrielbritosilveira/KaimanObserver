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

    for (final computer in computers) {
      _createService(computer);
    }

    setState(() {
      _computers = computers;
      _loading = false;
    });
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

    _createService(computer);

    setState(() {
      _computers.add(computer);
    });

    await _storage.save(_computers);
  }

  Future<void> _openComputer(Computer computer) async {
    final service = _services[computer.id];
    if (service == null) return;

    final result = await Navigator.of(context).push<ComputerDetailsResult>(
      MaterialPageRoute(
        builder: (_) => ComputerDetailsScreen(
          computer: computer,
          service: service,
        ),
      ),
    );

    if (result == null || !mounted) return;

    final oldService = _services.remove(computer.id);
    oldService?.dispose();

    if (result.deleted) {
      setState(() {
        _computers.removeWhere((item) => item.id == computer.id);
      });
      await _storage.save(_computers);
      return;
    }

    final updated = result.computer;
    if (updated == null) return;

    _createService(updated);

    setState(() {
      final index = _computers.indexWhere((item) => item.id == computer.id);
      if (index != -1) {
        _computers[index] = updated;
      }
    });

    await _storage.save(_computers);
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
      body: _buildBody(context),
      floatingActionButton: FloatingActionButton(
        onPressed: _addComputer,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_computers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.desktop_windows_outlined,
                size: 64,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 16),
              const Text(
                'Nenhum computador cadastrado',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                'Toque no botão + para adicionar um PC Linux rodando o backend na rede local.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 100),
      itemCount: _computers.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final computer = _computers[index];
        return ComputerCard(
          computer: computer,
          service: _services[computer.id]!,
          onTap: () => _openComputer(computer),
        );
      },
    );
  }
}
