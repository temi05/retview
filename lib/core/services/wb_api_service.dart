import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Сервис для работы с Wildberries API
class WbApiService {
  static const String _analyticsUrl =
      'https://seller-analytics-api.wildberries.ru';
  static const String _buyerReturnsUrl = 'https://returns-api.wildberries.ru';

  final String apiKey;

  WbApiService({required this.apiKey});

  /// Заголовки для всех запросов
  Map<String, String> get _headers => {
    'Authorization': 'Bearer $apiKey',
    'Content-Type': 'application/json',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
  };

  /// Проверка подключения к API
  Future<bool> testConnection() async {
    try {
      // Проверяем доступ через простой запрос
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));

      final response = await http
          .get(
            Uri.parse(
              '$_analyticsUrl/api/v1/analytics/goods-return'
              '?dateFrom=${_formatDate(yesterday)}'
              '&dateTo=${_formatDate(now)}',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 15));

      // 200 - успех, 401 - неверный ключ, другое - тоже ошибка
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('WB API test connection error: $e');
      return false;
    }
  }

  /// Получение отчёта о возвратах (по чанкам 30 дней, т.к. лимит API 31 день)
  Future<List<Map<String, dynamic>>> getReturns({
    required DateTime dateFrom,
    required DateTime dateTo,
  }) async {
    final List<Map<String, dynamic>> allReturns = [];
    try {
      // WB API ограничен 31 днём, делаем запросы по 30 дней
      DateTime chunkStart = dateFrom;

      while (chunkStart.isBefore(dateTo)) {
        DateTime chunkEnd = chunkStart.add(const Duration(days: 30));
        if (chunkEnd.isAfter(dateTo)) {
          chunkEnd = dateTo;
        }

        debugPrint(
          'WB: Fetching returns from ${_formatDate(chunkStart)} to ${_formatDate(chunkEnd)}',
        );

        final response = await http
            .get(
              Uri.parse(
                '$_analyticsUrl/api/v1/analytics/goods-return'
                '?dateFrom=${_formatDate(chunkStart)}'
                '&dateTo=${_formatDate(chunkEnd)}',
              ),
              headers: _headers,
            )
            .timeout(const Duration(seconds: 60));

        debugPrint('WB API response: ${response.statusCode}');

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final returns = data is List ? data : (data['data'] as List? ?? []);
          debugPrint('WB chunk returns: ${returns.length}');
          allReturns.addAll(_mapReturns(returns));
        } else {
          debugPrint('WB chunk error: ${response.statusCode} ${response.body}');
        }

        // Задержка между запросами для предотвращения 429 Too Many Requests
        await Future.delayed(const Duration(seconds: 2));

        // Следующий чанк
        chunkStart = chunkEnd.add(const Duration(days: 1));
      }

      debugPrint('Total WB returns loaded: ${allReturns.length}');
      return allReturns;
    } catch (e) {
      debugPrint('WB returns exception: $e');
      return allReturns;
    }
  }

  /// Получение заявок на возврат от покупателей (активные + архивные)
  Future<List<Map<String, dynamic>>> getBuyerClaims() async {
    final List<Map<String, dynamic>> allClaims = [];

    try {
      // Загружаем активные заявки
      debugPrint('WB: Fetching active buyer claims...');
      final activeResponse = await http
          .get(
            Uri.parse('$_buyerReturnsUrl/api/v1/claims?is_archive=false'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 60));

      debugPrint('WB Active Claims API response: ${activeResponse.statusCode}');

      if (activeResponse.statusCode == 200) {
        final data = jsonDecode(activeResponse.body);
        final claims = data is List
            ? data
            : (data['claims'] as List? ?? data['data'] as List? ?? []);
        debugPrint('WB active claims count: ${claims.length}');
        allClaims.addAll(_mapClaims(claims));
      }

      // Задержка для предотвращения 429
      await Future.delayed(const Duration(seconds: 1));

      // Загружаем архивные заявки
      debugPrint('WB: Fetching archive buyer claims...');
      final archiveResponse = await http
          .get(
            Uri.parse('$_buyerReturnsUrl/api/v1/claims?is_archive=true'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 60));

      debugPrint(
        'WB Archive Claims API response: ${archiveResponse.statusCode}',
      );

      if (archiveResponse.statusCode == 200) {
        final data = jsonDecode(archiveResponse.body);
        final claims = data is List
            ? data
            : (data['claims'] as List? ?? data['data'] as List? ?? []);
        debugPrint('WB archive claims count: ${claims.length}');
        allClaims.addAll(_mapClaims(claims));
      }

      debugPrint('Total WB claims: ${allClaims.length}');
      return allClaims;
    } catch (e) {
      debugPrint('WB claims exception: $e');
      return allClaims;
    }
  }

  /// Форматирование даты для API (YYYY-MM-DD)
  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  /// Получение первой непустой строки из возможных полей
  String _getValidString(
    Map<String, dynamic> item,
    List<String> fields,
    String defaultValue,
  ) {
    for (final field in fields) {
      final value = item[field]?.toString().trim();
      if (value != null && value.isNotEmpty && value != 'null') {
        return value;
      }
    }
    return defaultValue;
  }

  /// Преобразование возвратов WB в формат приложения
  List<Map<String, dynamic>> _mapReturns(List<dynamic> returns) {
    debugPrint('Mapping ${returns.length} WB returns');
    return returns.map((item) {
      // Парсим дату завершения
      String returnDate = _formatDate(DateTime.now());
      try {
        final completedAt =
            item['dt']?.toString() ?? item['completedDt']?.toString() ?? '';
        if (completedAt.isNotEmpty) {
          final date = DateTime.parse(completedAt);
          returnDate = _formatDate(date);
        }
      } catch (e) {
        debugPrint('WB date parse error: $e');
      }

      return {
        'sku': item['nmId']?.toString() ?? item['barcode']?.toString() ?? '',
        'product_name': _getValidString(item as Map<String, dynamic>, [
          'subject',
          'productName',
          'imtName',
          'brandName',
          'brand_name',
          'sa_name',
          'supplierArticle',
          'brand',
          'nmId',
          'barcode',
        ], 'Товар WB'),
        'return_reason':
            item['returnReason']?.toString() ??
            item['status']?.toString() ??
            'Возврат WB',
        'order_id': item['orderId']?.toString() ?? '',
        'return_date': returnDate,
        'amount': 0.0, // WB не всегда возвращает цену в отчёте
        'marketplace': 'wb',
        'status': 'new',
      };
    }).toList();
  }

  /// Преобразование claims (заявок покупателей) в формат приложения
  List<Map<String, dynamic>> _mapClaims(List<dynamic> claims) {
    debugPrint('Mapping ${claims.length} WB claims');
    return claims.map((item) {
      final itemMap = item as Map<String, dynamic>;
      String returnDate = _formatDate(DateTime.now());
      try {
        final createdAt =
            itemMap['createdAt']?.toString() ?? itemMap['dt']?.toString() ?? '';
        if (createdAt.isNotEmpty) {
          final date = DateTime.parse(createdAt);
          returnDate = _formatDate(date);
        }
      } catch (e) {
        debugPrint('WB claim date parse error: $e');
      }

      return {
        'sku':
            itemMap['nmId']?.toString() ??
            itemMap['nm_id']?.toString() ??
            itemMap['barcode']?.toString() ??
            '',
        'product_name': _getValidString(itemMap, [
          'imt_name',
          'subject',
          'productName',
          'imtName',
          'brandName',
          'brand_name',
          'sa_name',
          'supplierArticle',
          'brand',
          'nm_id',
          'nmId',
          'barcode',
        ], 'Товар WB'),
        'return_reason': _getValidString(itemMap, [
          'user_comment',
          'reason',
          'claim_type',
          'claimType',
        ], 'Заявка на возврат'),
        'order_id':
            itemMap['orderId']?.toString() ??
            itemMap['claimId']?.toString() ??
            '',
        'return_date': returnDate,
        'amount': (itemMap['price'] as num?)?.toDouble() ?? 0.0,
        'marketplace': 'wb',
        'status': 'new',
      };
    }).toList();
  }
}
