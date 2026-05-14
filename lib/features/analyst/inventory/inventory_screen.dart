import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _products = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _fetchProducts();
  }

  Future<void> _fetchProducts() async {
    try {
      var query = Supabase.instance.client
          .from('products')
          .select()
          .order('name', ascending: true);

      final response = await query;

      if (mounted) {
        setState(() {
          _products = List<Map<String, dynamic>>.from(response);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching products: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        // Don't show error if table is just empty/missing, but 'products' should exist
      }
    }
  }

  List<Map<String, dynamic>> get _filteredProducts {
    if (_searchQuery.isEmpty) return _products;
    return _products.where((p) {
      final name = (p['name'] ?? '').toString().toLowerCase();
      final sku = (p['sku'] ?? '').toString().toLowerCase();
      final q = _searchQuery.toLowerCase();
      return name.contains(q) || sku.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Остатки товаров',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              SizedBox(
                width: 300,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Введите название или SKU для поиска...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) {
                    setState(() {
                      _searchQuery = value;
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: Card(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _products.isEmpty
                  ? const Center(
                      child: Text('В данный момент список товаров пуст.'),
                    )
                  : SizedBox(
                      width: double.infinity,
                      child: SingleChildScrollView(
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('SKU')),
                            DataColumn(label: Text('Название')),
                            DataColumn(label: Text('Количество')),
                            DataColumn(label: Text('Обновлено')),
                          ],
                          rows: _filteredProducts.map((product) {
                            return DataRow(
                              cells: [
                                DataCell(Text(product['sku'] ?? '')),
                                DataCell(
                                  Text(
                                    product['name'] ?? 'Название не указано',
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    (product['stock_quantity'] ?? 0).toString(),
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    product['updated_at'] != null
                                        ? DateTime.parse(
                                            product['updated_at'],
                                          ).toLocal().toString().split('.')[0]
                                        : '',
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
