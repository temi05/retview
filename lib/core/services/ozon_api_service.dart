import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Сервис для работы с Ozon Seller API
/// Использует актуальный endpoint POST /v1/returns/list
class OzonApiService {
  static const String _baseUrl = 'https://api-seller.ozon.ru';

  final String clientId;
  final String apiKey;

  OzonApiService({required this.clientId, required this.apiKey});

  /// Заголовки для всех запросов
  Map<String, String> get _headers => {
    'Client-Id': clientId,
    'Api-Key': apiKey,
    'Content-Type': 'application/json',
  };

  /// Проверка подключения к API
  Future<bool> testConnection() async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/v1/warehouse/list'),
        headers: _headers,
        body: jsonEncode({}),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('Ozon API test connection error: $e');
      return false;
    }
  }

  /// Получение всех возвратов через актуальный endpoint POST /v1/returns/list
  Future<List<Map<String, dynamic>>> getAllReturns({
    required DateTime dateFrom,
    required DateTime dateTo,
  }) async {
    final List<Map<String, dynamic>> allReturns = [];
    try {
      int lastId = 0;
      bool hasMore = true;

      while (hasMore) {
        final requestBody = {
          'filter': {
            'logistic_return_date': {
              'time_from': _formatDateTime(dateFrom),
              'time_to': _formatDateTime(dateTo),
            },
          },
          'limit': 500,
        };

        if (lastId > 0) {
          requestBody['last_id'] = lastId;
        }

        final response = await http
            .post(
              Uri.parse('$_baseUrl/v1/returns/list'),
              headers: _headers,
              body: jsonEncode(requestBody),
            )
            .timeout(const Duration(seconds: 60));

        debugPrint('Ozon API response: ${response.statusCode}');

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final returns = data['returns'] as List? ?? [];

          debugPrint('Ozon returns count: ${returns.length}');

          // Debug: показать первый возврат для понимания структуры
          if (returns.isNotEmpty) {
            debugPrint('First return sample: ${jsonEncode(returns.first)}');
          }

          if (returns.isEmpty) {
            hasMore = false;
          } else {
            allReturns.addAll(_mapReturns(returns));

            final nextLastId = data['last_id'];
            if (nextLastId is int && nextLastId > 0 && returns.length >= 500) {
              if (lastId == nextLastId) {
                hasMore = false; // Защита от вечного цикла
              } else {
                lastId = nextLastId;
              }
            } else {
              hasMore = false;
            }
          }
        } else {
          debugPrint(
            'Ozon returns error: ${response.statusCode} ${response.body}',
          );
          hasMore = false;
        }
      }

      debugPrint('Total Ozon returns loaded: ${allReturns.length}');
      return allReturns;
    } catch (e, stack) {
      debugPrint('Ozon returns exception: $e');
      debugPrint('Stack trace: $stack');
      return allReturns;
    }
  }

  /// Форматирование даты для API (ISO 8601 с Z - UTC)
  String _formatDateTime(DateTime date) {
    return '${date.toUtc().toIso8601String().split('.').first}Z';
  }

  /// Форматирование даты для БД (тип DATE: YYYY-MM-DD)
  String _formatDateForDb(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  /// Преобразование возвратов в формат приложения
  List<Map<String, dynamic>> _mapReturns(List<dynamic> returns) {
    return returns.map((item) {
      final itemMap = item as Map<String, dynamic>;

      // Парсим дату - проверяем несколько возможных полей
      String returnDate = _formatDateForDb(DateTime.now());

      // Варианты полей для даты (в порядке приоритета)
      final dateFields = [
        (itemMap['logistic']
            as Map<String, dynamic>?)?['return_date'], // Реальная дата возврата
        itemMap['created_at'],
        (itemMap['storage'] as Map<String, dynamic>?)?['arrived_moment'],
        (itemMap['storage']
            as Map<String, dynamic>?)?['tariffication_start_date'],
        itemMap['accepted_from_customer_moment'],
      ];

      for (final dateValue in dateFields) {
        if (dateValue != null && dateValue.toString().isNotEmpty) {
          try {
            final parsedDate = DateTime.parse(dateValue.toString());
            returnDate = _formatDateForDb(parsedDate);
            debugPrint('Parsed date: $dateValue -> $returnDate');
            break;
          } catch (e) {
            debugPrint('Failed to parse date: $dateValue');
          }
        }
      }

      // Получаем информацию о товаре
      final productData = itemMap['product'];
      final product = productData is Map<String, dynamic>
          ? productData
          : <String, dynamic>{};

      // Получаем причину возврата
      String returnReason = 'Возврат Ozon';
      if (itemMap['return_reason_name'] != null) {
        returnReason = itemMap['return_reason_name'].toString();
      } else {
        final returnReasonData = itemMap['return_reason'];
        if (returnReasonData is Map<String, dynamic>) {
          returnReason = returnReasonData['name']?.toString() ?? 'Возврат Ozon';
        } else if (returnReasonData is String) {
          returnReason = returnReasonData;
        }
      }

      // Получаем цену безопасно
      double amount = 0.0;
      final priceData = product['price'] ?? itemMap['price'];
      if (priceData is num) {
        amount = priceData.toDouble();
      } else if (priceData is String) {
        amount = double.tryParse(priceData) ?? 0.0;
      } else if (priceData is Map) {
        // Иногда цена может быть объектом с полем price
        final innerPrice = priceData['price'];
        if (innerPrice is num) {
          amount = innerPrice.toDouble();
        } else if (innerPrice is String) {
          amount = double.tryParse(innerPrice) ?? 0.0;
        }
      }

      return {
        'sku':
            product['offer_id']?.toString() ??
            itemMap['sku']?.toString() ??
            product['sku']?.toString() ??
            '',
        'product_name':
            product['name']?.toString() ??
            itemMap['product_name']?.toString() ??
            'Товар Ozon',
        'return_reason': returnReason,
        'order_id':
            itemMap['posting_number']?.toString() ??
            itemMap['order_number']?.toString() ??
            '',
        'return_date': returnDate,
        'amount': amount,
        'marketplace': 'ozon',
        'status': 'new',
      };
    }).toList();
  }

  /// Получение отменённых заказов через POST /v3/posting/fbs/list
  Future<List<Map<String, dynamic>>> getCancelledPostings({
    required DateTime dateFrom,
    required DateTime dateTo,
  }) async {
    final List<Map<String, dynamic>> allCancelled = [];
    try {
      int offset = 0;
      bool hasMore = true;

      while (hasMore) {
        final response = await http
            .post(
              Uri.parse('$_baseUrl/v3/posting/fbs/list'),
              headers: _headers,
              body: jsonEncode({
                'dir': 'DESC',
                'filter': {
                  'since': _formatDateTime(dateFrom),
                  'to': _formatDateTime(dateTo),
                  'status': 'cancelled',
                },
                'limit': 100,
                'offset': offset,
              }),
            )
            .timeout(const Duration(seconds: 60));

        debugPrint('Ozon Cancelled API response: ${response.statusCode}');

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final result = data['result'] as Map<String, dynamic>? ?? {};
          final postings = result['postings'] as List? ?? [];

          debugPrint('Ozon cancelled count: ${postings.length}');

          if (postings.isEmpty) {
            hasMore = false;
          } else {
            allCancelled.addAll(_mapCancelledPostings(postings));
            offset += postings.length;
            if (postings.length < 100) {
              hasMore = false;
            }
          }
        } else {
          debugPrint(
            'Ozon cancelled error: ${response.statusCode} ${response.body}',
          );
          hasMore = false;
        }
      }

      debugPrint('Total Ozon cancelled loaded: ${allCancelled.length}');
      return allCancelled;
    } catch (e, stack) {
      debugPrint('Ozon cancelled exception: $e');
      debugPrint('Stack trace: $stack');
      return allCancelled;
    }
  }

  /// Преобразование отменённых заказов в формат приложения
  List<Map<String, dynamic>> _mapCancelledPostings(List<dynamic> postings) {
    return postings.map((item) {
      final itemMap = item as Map<String, dynamic>;

      // Получаем дату отмены
      String cancelDate = _formatDateForDb(DateTime.now());
      final inProcessAt = itemMap['in_process_at']?.toString();
      final cancelledAt = itemMap['shipment_date']?.toString();

      final dateValue = cancelledAt ?? inProcessAt;
      if (dateValue != null && dateValue.isNotEmpty) {
        try {
          cancelDate = _formatDateForDb(DateTime.parse(dateValue));
        } catch (_) {}
      }

      // Получаем первый товар из заказа
      final products = itemMap['products'] as List? ?? [];
      String productName = 'Отменённый заказ';
      String sku = '';
      double amount = 0.0;

      if (products.isNotEmpty) {
        final firstProduct = products.first as Map<String, dynamic>;
        productName = firstProduct['name']?.toString() ?? 'Отменённый заказ';
        sku = firstProduct['offer_id']?.toString() ?? '';
        final price = firstProduct['price'];
        if (price is String) {
          amount = double.tryParse(price) ?? 0.0;
        } else if (price is num) {
          amount = price.toDouble();
        }
      }

      // Получаем причину отмены
      String cancelReason = 'Отмена заказа';
      final cancelData = itemMap['cancellation'] as Map<String, dynamic>?;
      if (cancelData != null) {
        cancelReason =
            cancelData['cancel_reason']?.toString() ??
            cancelData['cancellation_reason']?.toString() ??
            'Отмена заказа';
      }

      return {
        'sku': sku,
        'product_name': productName,
        'return_reason': cancelReason,
        'order_id': itemMap['posting_number']?.toString() ?? '',
        'return_date': cancelDate,
        'amount': amount,
        'marketplace': 'ozon',
        'status': 'cancelled',
      };
    }).toList();
  }
}
