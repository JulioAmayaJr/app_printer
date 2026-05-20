import 'dart:convert';

enum PrinterType { network, bluetooth }

class PrinterConfig {
  final String id;
  final String name;
  final PrinterType type;
  final String? host;
  final int port;
  final String? bluetoothAddress;
  final bool isDefault;

  const PrinterConfig({
    required this.id,
    required this.name,
    required this.type,
    this.host,
    this.port = 9100,
    this.bluetoothAddress,
    this.isDefault = false,
  });

  PrinterConfig copyWith({
    String? id,
    String? name,
    PrinterType? type,
    String? host,
    int? port,
    String? bluetoothAddress,
    bool? isDefault,
  }) {
    return PrinterConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      host: host ?? this.host,
      port: port ?? this.port,
      bluetoothAddress: bluetoothAddress ?? this.bluetoothAddress,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'host': host,
        'port': port,
        'bluetoothAddress': bluetoothAddress,
        'isDefault': isDefault,
      };

  factory PrinterConfig.fromJson(Map<String, dynamic> json) => PrinterConfig(
        id: json['id'] as String,
        name: json['name'] as String,
        type: PrinterType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => PrinterType.network,
        ),
        host: json['host'] as String?,
        port: json['port'] as int? ?? 9100,
        bluetoothAddress: json['bluetoothAddress'] as String?,
        isDefault: json['isDefault'] as bool? ?? false,
      );

  String toJsonString() => jsonEncode(toJson());

  factory PrinterConfig.fromJsonString(String s) =>
      PrinterConfig.fromJson(jsonDecode(s) as Map<String, dynamic>);

  @override
  String toString() => 'PrinterConfig($name, $type, ${host ?? bluetoothAddress})';
}
