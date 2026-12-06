class Computer {
  final String id;
  final String name;
  final String ip;
  final int port;
  final bool monitoringEnabled;

  const Computer({
    required this.id,
    required this.name,
    required this.ip,
    required this.port,
    this.monitoringEnabled = true,
  });

  String get endpoint => '$ip:$port';

  Computer copyWith({
    String? name,
    String? ip,
    int? port,
    bool? monitoringEnabled,
  }) {
    return Computer(
      id: id,
      name: name ?? this.name,
      ip: ip ?? this.ip,
      port: port ?? this.port,
      monitoringEnabled: monitoringEnabled ?? this.monitoringEnabled,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'ip': ip,
      'port': port,
      'monitoringEnabled': monitoringEnabled,
    };
  }

  factory Computer.fromJson(Map<String, dynamic> json) {
    return Computer(
      id: json['id'] as String,
      name: json['name'] as String,
      ip: json['ip'] as String,
      port: (json['port'] as num).toInt(),
      monitoringEnabled: json['monitoringEnabled'] as bool? ?? true,
    );
  }
}
