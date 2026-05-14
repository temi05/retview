/// Модель для хранения API ключей маркетплейсов
class ApiKeyModel {
  final String? id;
  final String userId;
  final String marketplace; // 'ozon' | 'wb'
  final String apiKey;
  final String? clientId; // Только для Ozon (Client-Id)
  final bool isActive;
  final DateTime? lastSyncAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const ApiKeyModel({
    this.id,
    required this.userId,
    required this.marketplace,
    required this.apiKey,
    this.clientId,
    this.isActive = true,
    this.lastSyncAt,
    this.createdAt,
    this.updatedAt,
  });

  /// Создание из JSON (Supabase)
  factory ApiKeyModel.fromJson(Map<String, dynamic> json) {
    return ApiKeyModel(
      id: json['id'] as String?,
      userId: json['user_id'] as String,
      marketplace: json['marketplace'] as String,
      apiKey: json['api_key'] as String,
      clientId: json['client_id'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      lastSyncAt: json['last_sync_at'] != null
          ? DateTime.parse(json['last_sync_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
    );
  }

  /// Преобразование в JSON для Supabase
  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'marketplace': marketplace,
      'api_key': apiKey,
      if (clientId != null) 'client_id': clientId,
      'is_active': isActive,
      if (lastSyncAt != null) 'last_sync_at': lastSyncAt!.toIso8601String(),
    };
  }

  /// Копирование с изменениями
  ApiKeyModel copyWith({
    String? id,
    String? userId,
    String? marketplace,
    String? apiKey,
    String? clientId,
    bool? isActive,
    DateTime? lastSyncAt,
  }) {
    return ApiKeyModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      marketplace: marketplace ?? this.marketplace,
      apiKey: apiKey ?? this.apiKey,
      clientId: clientId ?? this.clientId,
      isActive: isActive ?? this.isActive,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Проверка: это Ozon ключ?
  bool get isOzon => marketplace == 'ozon';

  /// Проверка: это Wildberries ключ?
  bool get isWildberries => marketplace == 'wb';

  /// Маскированный ключ для отображения
  String get maskedApiKey {
    if (apiKey.length <= 8) return '****';
    return '${apiKey.substring(0, 4)}****${apiKey.substring(apiKey.length - 4)}';
  }

  @override
  String toString() {
    return 'ApiKeyModel(marketplace: $marketplace, isActive: $isActive)';
  }
}
