import 'package:flutter/material.dart';

import '../models/computer.dart';
import '../services/websocket_service.dart';

class ComputerFormScreen extends StatefulWidget {
  const ComputerFormScreen({super.key, this.computer});
  final Computer? computer;

  @override
  State<ComputerFormScreen> createState() => _ComputerFormScreenState();
}

class _ComputerFormScreenState extends State<ComputerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _ip;
  late final TextEditingController _port;
  bool _monitoring = true;
  bool _testing = false;
  String? _testMessage;
  bool _testSuccess = false;

  @override
  void initState() {
    super.initState();
    final computer = widget.computer;
    _name = TextEditingController(text: computer?.name ?? '');
    _ip = TextEditingController(text: computer?.ip ?? '');
    _port = TextEditingController(text: computer?.port.toString() ?? '8080');
    _monitoring = computer?.monitoringEnabled ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _ip.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    if (!_formKey.currentState!.validate()) return;

    final computer = Computer(
      id: widget.computer?.id ?? 'test',
      name: _name.text.trim(),
      ip: _ip.text.trim(),
      port: int.parse(_port.text.trim()),
    );

    setState(() {
      _testing = true;
      _testMessage = null;
    });

    final service = WebSocketService(computer);
    await service.connect();

    var elapsed = 0;
    while (service.status == ComputerConnectionStatus.connecting && elapsed < 20) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      elapsed++;
    }

    final success = service.isOnline;
    service.dispose();

    if (!mounted) return;
    setState(() {
      _testing = false;
      _testSuccess = success;
      _testMessage = success ? 'Conexão estabelecida.' : 'Não foi possível conectar ao computador.';
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      Computer(
        id: widget.computer?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: _name.text.trim(),
        ip: _ip.text.trim(),
        port: int.parse(_port.text.trim()),
        monitoringEnabled: _monitoring,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.computer != null;

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(editing ? 'Configurar computador' : 'Adicionar computador'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            _field('Nome', _name, 'Ex.: Desktop', _required),
            const SizedBox(height: 18),
            _field('Endereço IP', _ip, 'Ex.: 192.168.1.20', _required),
            const SizedBox(height: 18),
            _field('Porta', _port, 'Ex.: 8080', (value) {
              final port = int.tryParse(value ?? '');
              if (port == null || port < 1 || port > 65535) return 'Informe uma porta entre 1 e 65535';
              return null;
            }, keyboardType: TextInputType.number),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Monitoramento habilitado', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text('O computador será verificado periodicamente para coletar os dados.', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                Switch(value: _monitoring, onChanged: (value) => setState(() => _monitoring = value)),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _testing ? null : _testConnection,
                icon: _testing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.wifi_find),
                label: Text(_testing ? 'Testando...' : 'Testar conexão'),
              ),
            ),
            if (_testMessage != null) ...[
              const SizedBox(height: 10),
              Text(_testMessage!, textAlign: TextAlign.center, style: TextStyle(color: _testSuccess ? Colors.green : Colors.red)),
            ],
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: OutlinedButton(onPressed: _save, child: Text(editing ? 'Salvar alterações' : 'Salvar')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller,
    String hint,
    String? Function(String?) validator, {
    TextInputType? keyboardType,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
  }

  String? _required(String? value) => value == null || value.trim().isEmpty ? 'Campo obrigatório' : null;
}
