import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/utils/app_snackbars.dart';

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  bool _isLoading = false;
  String? _fileName;
  List<Map<String, dynamic>> _parsedData = [];
  int _successCount = 0;

  Future<void> _pickFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls', 'csv'],
        withData: true,
      );

      if (result != null) {
        setState(() {
          _fileName = result.files.single.name;
          _isLoading = true;
          _parsedData = [];
          _successCount = 0;
        });

        await Future.delayed(const Duration(milliseconds: 100));

        try {
          final file = result.files.single;
          List<int> fileBytes;

          if (file.bytes != null) {
            fileBytes = file.bytes!;
          } else if (file.path != null) {
            fileBytes = File(file.path!).readAsBytesSync();
          } else {
            throw Exception('Файл пуст или данные не найдены.');
          }

          if (_fileName!.toLowerCase().endsWith('.csv')) {
            _parseCsv(fileBytes);
          } else {
            _parseExcel(fileBytes);
          }
        } catch (e) {
          debugPrint('Error parsing: $e');
          if (mounted) {
            AppSnackbars.showError(
              context,
              'Не удалось прочитать файл: $e. Попробуйте сохранить его в формате CSV (UTF-8).',
            );
          }
        } finally {
          if (mounted) {
            setState(() {
              _isLoading = false;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error picking: $e');
    }
  }

  void _parseCsv(List<int> bytes) {
    String csvContent;
    try {
      csvContent = utf8.decode(bytes);
    } catch (e) {
      debugPrint('UTF-8 decode failed, trying latin1');
      csvContent = latin1.decode(bytes);
    }

    List<List<dynamic>> rows = const CsvToListConverter(
      fieldDelimiter: ';',
      eol: '\n',
    ).convert(csvContent);

    if (rows.isEmpty || (rows.length == 1 && rows.first.length <= 1)) {
      rows = const CsvToListConverter(
        fieldDelimiter: ',',
        eol: '\n',
      ).convert(csvContent);
    }

    _processRows(rows);
  }

  void _parseExcel(List<int> bytes) {
    try {
      var excel = Excel.decodeBytes(bytes);
      List<List<dynamic>> allRows = [];

      for (var table in excel.tables.keys) {
        var sheet = excel.tables[table];
        if (sheet == null) continue;

        for (var row in sheet.rows) {
          allRows.add(
            row.map((cell) => cell?.value?.toString() ?? '').toList(),
          );
        }
        if (allRows.isNotEmpty) break;
      }

      if (allRows.isNotEmpty) {
        // Конвертируем строки обратно в CSV формат
        String csvData = const ListToCsvConverter(
          fieldDelimiter: ';',
          eol: '\n',
        ).convert(allRows);

        // Передаем байты CSV в _parseCsv
        _parseCsv(utf8.encode(csvData));
      }
    } catch (e) {
      debugPrint('Error parsing Excel: $e');
      if (mounted) {
        AppSnackbars.showError(context, 'Возникла ошибка при чтении Excel файла: $e');
      }
    }
  }

  void _processRows(List<List<dynamic>> rows) {
    if (rows.isEmpty) return;

    int headerRowIndex = -1;
    String detectedMarketplace = 'ozon'; // Default

    for (var i = 0; i < rows.length; i++) {
      final rowStr = rows[i].join(' ').toLowerCase();

      if (rowStr.contains('артикул wb') || rowStr.contains('srid')) {
        headerRowIndex = i;
        detectedMarketplace = 'wb';
        debugPrint('Detected Wildberries header at $i');
        break;
      }

      if (rowStr.contains('артикул') ||
          rowStr.contains('sku') ||
          rowStr.contains('id товара')) {
        headerRowIndex = i;
        detectedMarketplace = 'ozon';
        debugPrint('Detected Ozon header at $i');
        break;
      }
    }

    if (headerRowIndex == -1) {
      if (mounted) {
        AppSnackbars.showWarning(
          context,
          'Формат файла не распознан. Убедитесь, что это корректный отчет Ozon или WB.',
        );
      }
      return;
    }

    var headerRow = rows[headerRowIndex];
    int? skuIndex;
    int? nameIndex;
    int? reasonIndex;
    int? orderIdIndex;
    int? dateIndex;
    int? priceIndex;

    for (var i = 0; i < headerRow.length; i++) {
      var cell = headerRow[i].toString().toLowerCase();

      if (detectedMarketplace == 'wb') {
        if (cell.contains('артикул wb') || cell.contains('баркод')) {
          skuIndex ??= i;
        }
        if (cell.contains('предмет') || cell.contains('название')) {
          nameIndex = i;
        }

        if (cell.contains('тип')) {
          reasonIndex = i;
        } else if (reasonIndex == null && cell.contains('причина')) {
          reasonIndex = i;
        }

        if (cell.contains('srid') || cell.contains('номер сборочного')) {
          orderIdIndex ??= i;
        }
        if (cell.contains('дата заказа') || cell.contains('дата')) {
          dateIndex ??= i;
        }
      } else {
        if (cell.contains('артикул') || cell.contains('sku')) skuIndex = i;

        bool isName =
            cell.contains('название') ||
            cell.contains('наименование') ||
            cell.contains('предмет');
        bool isGenericProduct = cell.contains('товар');
        bool isPrice =
            (cell.contains('стоимость') ||
                cell.contains('цена') ||
                cell.contains('сумма')) &&
            (cell.contains('товар') || cell.contains('реализации')) &&
            !cell.contains('хранения') &&
            !cell.contains('утилизации');

        if (!isPrice && (isName || (nameIndex == null && isGenericProduct))) {
          nameIndex = i;
        }
        if (isPrice && priceIndex == null) priceIndex = i;
        if (cell.contains('причина') ||
            cell.contains('брак') ||
            (reasonIndex == null && cell.contains('комментарий'))) {
          reasonIndex = i;
        }
        if (cell.contains('номер') ||
            cell.contains('отправления') ||
            cell.contains('заказ')) {
          orderIdIndex = i;
        }
        if ((cell.contains('дата возврата') && !cell.contains('продавцу')) ||
            (dateIndex == null &&
                (cell.contains('дата') || cell.contains('принят')))) {
          dateIndex = i;
        }
      }
    }

    for (var i = headerRowIndex + 1; i < rows.length; i++) {
      var row = rows[i];
      if (row.isEmpty) continue;

      String getVal(int? index) {
        if (index == null || index >= row.length) return '';
        return row[index].toString().trim();
      }

      var sku = getVal(skuIndex);
      if (sku.isEmpty) continue;

      double amount = 0;
      if (priceIndex != null) {
        String rawPrice = getVal(priceIndex);
        rawPrice = rawPrice.replaceAll(RegExp(r'\s+'), '').replaceAll(',', '.');
        amount = double.tryParse(rawPrice) ?? 0;
      }

      final currentUserId = Supabase.instance.client.auth.currentUser?.id;

      _parsedData.add({
        'sku': sku,
        'product_name': getVal(nameIndex),
        'return_reason': reasonIndex != null
            ? getVal(reasonIndex)
            : 'Не указана',
        'order_id': getVal(orderIdIndex),
        'return_date': _parseDate(dateIndex != null ? getVal(dateIndex) : ''),
        'amount': amount,
        'marketplace': detectedMarketplace,
        'status': 'new',
        if (currentUserId != null) 'user_id': currentUserId,
      });
    }

    if (_parsedData.isEmpty && mounted) {
      AppSnackbars.showInfo(context, 'В файле не найдено данных о возвратах.');
    }
  }

  String _parseDate(String raw) {
    if (raw.isEmpty) return DateTime.now().toIso8601String();
    try {
      return DateTime.parse(raw).toIso8601String();
    } catch (_) {
      try {
        final parts = raw.split(' ');
        final dateParts = parts[0].split('.');
        if (dateParts.length == 3) {
          return DateTime(
            int.parse(dateParts[2]),
            int.parse(dateParts[1]),
            int.parse(dateParts[0]),
          ).toIso8601String();
        }
        final dashParts = parts[0].split('-');
        if (dashParts.length == 3) {
          return DateTime(
            int.parse(dashParts[0]),
            int.parse(dashParts[1]),
            int.parse(dashParts[2]),
          ).toIso8601String();
        }
      } catch (e) {
        debugPrint('Date parse error: $e');
      }
    }
    return DateTime.now().toIso8601String();
  }

  Future<void> _syncProducts() async {
    final Map<String, String> products = {};
    for (var item in _parsedData) {
      final sku = item['sku'] as String;
      final name = item['product_name'] as String;
      if (sku.isNotEmpty && name.isNotEmpty) {
        products[sku] = name;
      }
    }

    if (products.isEmpty) return;

    try {

      final List<Map<String, dynamic>> productsToUpsert = products.entries.map((
        e,
      ) {
        return {
          'sku': e.key,
          'name': e.value,
        };
      }).toList();

      await Supabase.instance.client
          .from('products')
          .upsert(
            productsToUpsert,
            onConflict: 'sku',
          );

      debugPrint('Synced ${productsToUpsert.length} products');
    } catch (e) {
      debugPrint('Error syncing products: $e');
    }
  }

  Future<void> _deleteAllReturns() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Удалить все возвраты?'),
          content: const Text(
            'Это действие нельзя отменить. Все ранее загруженные данные будут стерты. Вы уверены?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Очистить'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      if (currentUserId == null) throw Exception('Пользователь не авторизован');

      await Supabase.instance.client
          .from('returns')
          .delete()
          .eq('user_id', currentUserId);

      if (mounted) {
        AppSnackbars.showSuccess(context, 'Все данные о возвратах успешно удалены!');
      }
    } catch (e) {
      if (mounted) {
        AppSnackbars.showError(context, 'Не удалось удалить данные: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _uploadData() async {
    if (_parsedData.isEmpty) return;

    setState(() {
      _isLoading = true;
    });

    try {
      // 1. Sync Products first (so we have them in inventory)
      await _syncProducts();

      // 2. Upload Returns
      final response = await Supabase.instance.client
          .from('returns')
          .insert(_parsedData)
          .select();

      setState(() {
        _successCount = response.length;
        _parsedData = [];
      });

      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Успех! Загружено $_successCount записей. База товаров обновлена.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbars.showError(context, 'Возникла ошибка при загрузке данных: $e');
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Импорт возвратов',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                children: [
                  const Icon(Icons.upload_file, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text(
                    _fileName ?? 'Загрузите отчет от Ozon или Wildberries',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _isLoading ? null : _pickFile,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Выбрать файл'),
                      ),
                      if (_parsedData.isNotEmpty) ...[
                        const SizedBox(width: 16),
                        FilledButton.icon(
                          onPressed: _isLoading ? null : _uploadData,
                          icon: const Icon(Icons.cloud_upload),
                          label: Text('Загрузить (${_parsedData.length})'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.green,
                          ),
                        ),
                      ],
                      const SizedBox(width: 16),
                      OutlinedButton.icon(
                        onPressed: _isLoading ? null : _deleteAllReturns,
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        label: const Text(
                          'Очистить все',
                          style: TextStyle(color: Colors.red),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          if (_parsedData.isNotEmpty)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Предпросмотр (${_parsedData.first['marketplace'].toString().toUpperCase()}):',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Card(
                      child: ListView.separated(
                        itemCount: _parsedData.length,
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (context, index) {
                          final item = _parsedData[index];
                          return ListTile(
                            title: Text(
                              item['product_name'] ?? 'Название не указано',
                            ),
                            subtitle: Text(
                              '${item['sku']} | ${item['return_reason']}',
                            ),
                            trailing: Text('${item['amount']} ₽'),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

extension StringExtension on String {
  String take(int n) {
    if (length <= n) return this;
    return substring(0, n);
  }
}
