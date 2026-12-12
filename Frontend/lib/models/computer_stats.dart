class ComputerStats {
  final double cpuUsage;
  final double? cpuTemperature;
  final double ramUsed;
  final double ramTotal;
  final double gpuUsage;
  final double gpuTemperature;
  final double? gpuPower;

  const ComputerStats({
    required this.cpuUsage,
    required this.cpuTemperature,
    required this.ramUsed,
    required this.ramTotal,
    required this.gpuUsage,
    required this.gpuTemperature,
    required this.gpuPower
  });

  double get ramFraction => _fraction(ramUsed, ramTotal);

  static double _fraction(double used, double total) {
    if (!used.isFinite || !total.isFinite || total <= 0) return 0;
    return (used / total).clamp(0.0, 1.0);
  }

  factory ComputerStats.fromJson(Map<String, dynamic> json) {
    final cpu = _map(json['CPU_INFO']);
    final ram = _map(json['RAM_INFO']);
    final gpu = _map(json['GPU_INFO']);

    final rawCpu = _number(cpu['CpuTotal']);
    final safeCpuUsage = rawCpu.isFinite ? (rawCpu / 100).clamp(0.0, 1.0) : 0.0;
    final gpuUsageValue = _fraction(
      _number(gpu['GpuVramUsed']),
      _number(gpu['GpuVramTotal']),
    );

    return ComputerStats(
      cpuUsage: safeCpuUsage,
      cpuTemperature: _nullableNumber(cpu['TempCurrent']),
      ramUsed: _number(ram['RamUsed']),
      ramTotal: _number(ram['RamTotal']),
      gpuUsage: gpuUsageValue,
      gpuTemperature: _number(gpu['GpuTemp']),
      gpuPower: _nullableNumber(gpu['GpuWatts']),
    );
  }

  static Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return const {};
  }

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static double? _nullableNumber(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }
}
