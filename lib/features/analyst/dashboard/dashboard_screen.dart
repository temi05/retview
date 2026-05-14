import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../auth/login_screen.dart';
import '../import/import_screen.dart';
import '../../admin/settings/settings_screen.dart';
import '../../../core/models/api_key_model.dart';
import '../../../core/services/ozon_api_service.dart';
import 'package:calendar_date_picker2/calendar_date_picker2.dart';
import '../../../core/services/wb_api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../../../core/utils/app_snackbars.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (int index) {
              setState(() {
                _selectedIndex = index;
              });
            },
            labelType: NavigationRailLabelType.all,
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: Text('Общий'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.store_outlined),
                selectedIcon: Icon(Icons.store),
                label: Text('Ozon'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.storefront_outlined),
                selectedIcon: Icon(Icons.storefront),
                label: Text('WB'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.upload_file),
                selectedIcon: Icon(Icons.upload_file),
                label: Text('Импорт'),
              ),

              NavigationRailDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: Text('Настройки'),
              ),
            ],
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24.0),
                  child: IconButton(
                    icon: const Icon(Icons.logout),
                    onPressed: () async {
                      await Supabase.instance.client.auth.signOut();
                      if (context.mounted) {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const LoginScreen(),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(child: _buildContent(_selectedIndex)),
        ],
      ),
    );
  }

  Widget _buildContent(int index) {
    switch (index) {
      case 0:
        return const _MarketplaceDashboard(
          key: ValueKey('all'),
          marketplace: null,
        );
      case 1:
        return const _MarketplaceDashboard(
          key: ValueKey('ozon'),
          marketplace: 'ozon',
        );
      case 2:
        return const _MarketplaceDashboard(
          key: ValueKey('wb'),
          marketplace: 'wb',
        );
      case 3:
        return const ImportScreen();
      case 4:
        return const SettingsScreen();
      default:
        return const SizedBox.shrink();
    }
  }
}

class _MarketplaceDashboard extends StatefulWidget {
  final String? marketplace; 

  const _MarketplaceDashboard({super.key, this.marketplace});

  @override
  State<_MarketplaceDashboard> createState() => _MarketplaceDashboardState();
}

class _MarketplaceDashboardState extends State<_MarketplaceDashboard> {
  late Future<List<Map<String, dynamic>>> _dataFuture;
  String _selectedPeriod = '30d'; // Changed default to '30d' (Month)
  DateTimeRange? _customDateRange;
  bool _showBySum = true;
  bool _isSyncing = false;
  ApiKeyModel? _apiKey;

  static const List<Color> _brightPieColors = [
    Colors.cyanAccent,
    Colors.pinkAccent,
    Colors.yellowAccent,
    Colors.lightGreenAccent,
    Colors.orangeAccent,
    Colors.lightBlueAccent,
    Colors.purpleAccent,
  ];

  @override
  void initState() {
    super.initState();
    _dataFuture = Future.value([]);
    _loadSavedPeriod();
    if (widget.marketplace != null) {
      _fetchApiKey();
    }
  }

  Future<void> _loadSavedPeriod() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPeriod = prefs.getString('dashboard_selected_period');

      if (savedPeriod == 'custom') {
        final startStr = prefs.getString('dashboard_custom_start');
        final endStr = prefs.getString('dashboard_custom_end');
        if (startStr != null && endStr != null) {
          _customDateRange = DateTimeRange(
            start: DateTime.parse(startStr),
            end: DateTime.parse(endStr),
          );
          _selectedPeriod = 'custom';
        } else {
          _selectedPeriod = '30d';
        }
      } else if (savedPeriod != null) {
        _selectedPeriod = savedPeriod;
      }
    } catch (e) {
      debugPrint('Error loading saved period: $e');
    }

    if (mounted) {
      setState(() {
        _dataFuture = _fetchData();
      });
    }
  }

  Future<void> _saveSelectedPeriod(String period) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('dashboard_selected_period', period);

      if (period == 'custom' && _customDateRange != null) {
        await prefs.setString(
          'dashboard_custom_start',
          _customDateRange!.start.toIso8601String(),
        );
        await prefs.setString(
          'dashboard_custom_end',
          _customDateRange!.end.toIso8601String(),
        );
      }
    } catch (e) {
      debugPrint('Error saving period: $e');
    }
  }

  Future<void> _fetchApiKey() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      final data = await Supabase.instance.client
          .from('api_keys')
          .select()
          .eq('user_id', user.id)
          .eq('marketplace', widget.marketplace!)
          .maybeSingle();

      if (data != null && mounted) {
        setState(() {
          _apiKey = ApiKeyModel.fromJson(data);
        });
      }
    } catch (e) {
      debugPrint('Error fetching API key: $e');
    }
  }

  Future<List<Map<String, dynamic>>> _fetchData() async {
    try {
      debugPrint('=== Fetching dashboard data ===');
      debugPrint('Marketplace filter: ${widget.marketplace}');

      var query = Supabase.instance.client.from('returns').select();

      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      if (currentUserId != null) {
        query = query.eq('user_id', currentUserId);
      }

      if (widget.marketplace != null) {
        debugPrint('Applying filter: marketplace = ${widget.marketplace}');
        query = query.eq('marketplace', widget.marketplace!);
      } else {
        debugPrint('No filter - fetching all data');
      }

      final response = await query.order('return_date', ascending: false);
      debugPrint('Fetched ${response.length} items');

      if (response.isNotEmpty) {
        for (int i = 0; i < (response.length > 3 ? 3 : response.length); i++) {
          debugPrint(
            'Item $i: marketplace=${response[i]['marketplace']}, product=${response[i]['product_name']}',
          );
        }
      }

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error fetching dashboard data: $e');
      return [];
    }
  }

  Future<void> _syncFromApi() async {
    if (_apiKey == null) return;

    setState(() => _isSyncing = true);

    try {
      List<Map<String, dynamic>> returns = [];
      final now = DateTime.now();
      final periodStart = now.subtract(const Duration(days: 365));

      if (_apiKey!.isOzon) {
        final service = OzonApiService(
          clientId: _apiKey!.clientId ?? '',
          apiKey: _apiKey!.apiKey,
        );
        final returnsData = await service.getAllReturns(
          dateFrom: periodStart,
          dateTo: now,
        );
        returns.addAll(returnsData);

        try {
          final cancelledData = await service.getCancelledPostings(
            dateFrom: periodStart,
            dateTo: now,
          );
          returns.addAll(cancelledData);
          debugPrint('Loaded ${cancelledData.length} cancelled orders');
        } catch (e) {
          debugPrint('Cancelled orders skipped (no permission): $e');
        }
      } else if (_apiKey!.isWildberries) {
        final service = WbApiService(apiKey: _apiKey!.apiKey);

        final goodsReturns = await service.getReturns(
          dateFrom: periodStart,
          dateTo: now,
        );
        returns.addAll(goodsReturns);

        final claims = await service.getBuyerClaims();
        returns.addAll(claims);

        debugPrint(
          'Total WB data: ${returns.length} (returns: ${goodsReturns.length}, claims: ${claims.length})',
        );
      }

      if (returns.isNotEmpty) {
        final currentUserId = Supabase.instance.client.auth.currentUser?.id;

        final returnsWithAuth = returns.map((item) {
          final newItem = Map<String, dynamic>.from(item);
          if (currentUserId != null) {
            newItem['user_id'] = currentUserId;
          }
          return newItem;
        }).toList();

        final marketplace = _apiKey!.isOzon ? 'ozon' : 'wb';

        var deleteQuery = Supabase.instance.client
            .from('returns')
            .delete()
            .eq('marketplace', marketplace);

        if (currentUserId != null) {
          deleteQuery = deleteQuery.eq('user_id', currentUserId);
        }

        await deleteQuery;

        for (var i = 0; i < returnsWithAuth.length; i += 500) {
          final end = (i + 500 < returnsWithAuth.length)
              ? i + 500
              : returnsWithAuth.length;
          final chunk = returnsWithAuth.sublist(i, end);
          await Supabase.instance.client.from('returns').insert(chunk);
        }

        await Supabase.instance.client
            .from('api_keys')
            .update({'last_sync_at': DateTime.now().toIso8601String()})
            .eq('id', _apiKey!.id!);

        if (mounted) {
          AppSnackbars.showSuccess(
            context,
            'Загружено ${returns.length} записей!',
          );
          setState(() {
            _dataFuture = _fetchData();
          });
        }
      } else {
        debugPrint('No returns fetched from API, keeping old data.');
        if (mounted) {
          AppSnackbars.showInfo(context, 'Новых возвратов не найдено');
        }
      }
    } catch (e) {
      debugPrint('Sync error: $e');
      if (mounted) {
        AppSnackbars.showError(context, 'Ошибка синхронизации: $e');
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  String get _title {
    switch (widget.marketplace) {
      case 'ozon':
        return 'Ozon';
      case 'wb':
        return 'Wildberries';
      default:
        return 'Обзор';
    }
  }

  Color get _accentColor {
    switch (widget.marketplace) {
      case 'ozon':
        return Colors.cyanAccent.shade400;
      case 'wb':
        return Colors.purpleAccent.shade100;
      default:
        return Colors.tealAccent.shade400;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _dataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('Ошибка загрузки: ${snapshot.error}'));
        }

        var data = snapshot.data ?? [];

        if (_selectedPeriod != 'all') {
          final now = DateTime.now();
          DateTime? periodStart;
          DateTime? periodEnd;

          if (_selectedPeriod == '7d') {
            periodStart = now.subtract(const Duration(days: 7));
          } else if (_selectedPeriod == '30d') {
            periodStart = now.subtract(const Duration(days: 30));
          } else if (_selectedPeriod == 'year') {
            periodStart = now.subtract(const Duration(days: 365));
          } else if (_selectedPeriod == 'custom' && _customDateRange != null) {
            periodStart = _customDateRange!.start;
            periodEnd = _customDateRange!.end.add(const Duration(days: 1));
          }

          if (periodStart != null) {
            data = data.where((item) {
              final dateStr = item['return_date'] as String?;
              if (dateStr == null) return false;
              try {
                final date = DateTime.parse(dateStr);
                final isAfterStart = date.isAfter(periodStart!);
                final isBeforeEnd =
                    periodEnd == null || date.isBefore(periodEnd);
                return isAfterStart && isBeforeEnd;
              } catch (_) {
                return false;
              }
            }).toList();
          }
        }

        final totalReturns = data.length;
        final totalValue = data.fold<double>(0, (sum, item) {
          final amount = (item['amount'] as num?)?.toDouble() ?? 0;
          return sum + amount;
        });

        String formattedValue;
        if (totalValue >= 1000000) {
          formattedValue = '${(totalValue / 1000000).toStringAsFixed(1)} млн ₽';
        } else if (totalValue >= 1000) {
          formattedValue = '${(totalValue / 1000).toStringAsFixed(1)} тыс. ₽';
        } else {
          formattedValue = '${totalValue.toStringAsFixed(0)} ₽';
        }

        final reasonCounts = <String, int>{};
        for (var item in data) {
          final reason = item['return_reason']?.toString() ?? 'Не указана';
          reasonCounts[reason] = (reasonCounts[reason] ?? 0) + 1;
        }

        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.marketplace != null) ...[
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _accentColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              widget.marketplace == 'ozon'
                                  ? Icons.store
                                  : Icons.storefront,
                              color: _accentColor,
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Flexible(
                          child: Text(
                            _title,
                            style: Theme.of(context).textTheme.headlineMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildFilterChip('7 дн', '7d'),
                            _buildFilterChip('Месяц', '30d'),
                            _buildFilterChip('Год', 'year'),
                            _buildFilterChip('Все', 'all'),
                            _buildFilterChip('Свой период', 'custom'),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      if (widget.marketplace != null && _apiKey != null)
                        FilledButton.icon(
                          onPressed: _isSyncing ? null : _syncFromApi,
                          icon: _isSyncing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.cloud_download),
                          label: const Text('Загрузить из API'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _accentColor,
                          ),
                        ),
                      if (widget.marketplace != null && _apiKey == null)
                        OutlinedButton.icon(
                          onPressed: () {
                            AppSnackbars.showInfo(
                              context,
                              'Для автозагрузки добавьте API ключ в "Настройках"',
                            );
                          },
                          icon: const Icon(Icons.link_off),
                          label: const Text('API не настроен'),
                        ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.refresh),
                        onPressed: () {
                          setState(() {
                            _dataFuture = _fetchData();
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  _buildStatCard(
                    context,
                    'Всего возвратов',
                    totalReturns.toString(),
                    Icons.assignment_return,
                    _accentColor,
                  ),
                  const SizedBox(width: 16),
                  _buildStatCard(
                    context,
                    'Примерная сумма',
                    formattedValue,
                    Icons.currency_ruble,
                    Colors.red,
                  ),
                ],
              ),
              const SizedBox(height: 32),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          Expanded(
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Причины возвратов',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 16),
                                    Expanded(
                                      child: data.isEmpty
                                          ? const Center(
                                              child: Text('Нет данных'),
                                            )
                                          : ListView.builder(
                                              itemCount: reasonCounts.length,
                                              itemBuilder: (context, index) {
                                                final sortedEntries =
                                                    reasonCounts.entries
                                                        .toList()
                                                      ..sort(
                                                        (a, b) => b.value
                                                            .compareTo(a.value),
                                                      );
                                                final item =
                                                    sortedEntries[index];
                                                final percentage =
                                                    item.value / totalReturns;

                                                return Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        bottom: 16.0,
                                                      ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Row(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .spaceBetween,
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              item.key,
                                                              style: Theme.of(context)
                                                                  .textTheme
                                                                  .bodyMedium
                                                                  ?.copyWith(
                                                                    fontWeight:
                                                                        index ==
                                                                            0
                                                                        ? FontWeight
                                                                              .bold
                                                                        : FontWeight
                                                                              .w500,
                                                                  ),
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                            ),
                                                          ),
                                                          Text(
                                                            '${item.value} шт. (${(percentage * 100).toStringAsFixed(1)}%)',
                                                            style: Theme.of(context)
                                                                .textTheme
                                                                .bodySmall
                                                                ?.copyWith(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .bold,
                                                                ),
                                                          ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 8),
                                                      Stack(
                                                        children: [
                                                          Container(
                                                            height: 8,
                                                            decoration: BoxDecoration(
                                                              color: Colors
                                                                  .white
                                                                  .withValues(
                                                                    alpha: 0.05,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    4,
                                                                  ),
                                                            ),
                                                          ),
                                                          FractionallySizedBox(
                                                            widthFactor:
                                                                percentage,
                                                            child: Container(
                                                              height: 8,
                                                              decoration: BoxDecoration(
                                                                gradient: LinearGradient(
                                                                  colors: [
                                                                    _brightPieColors[index %
                                                                            _brightPieColors.length]
                                                                        .withValues(
                                                                          alpha:
                                                                              0.5,
                                                                        ),
                                                                    _brightPieColors[index %
                                                                        _brightPieColors
                                                                            .length],
                                                                  ],
                                                                ),
                                                                borderRadius:
                                                                    BorderRadius.circular(
                                                                      4,
                                                                    ),
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              },
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Expanded(
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Динамика возвратов',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleMedium,
                                        ),
                                        SegmentedButton<bool>(
                                          segments: const [
                                            ButtonSegment(
                                              value: true,
                                              label: Text('По сумме'),
                                            ),
                                            ButtonSegment(
                                              value: false,
                                              label: Text('По кол-ву'),
                                            ),
                                          ],
                                          selected: <bool>{_showBySum},
                                          showSelectedIcon: false,
                                          style: SegmentedButton.styleFrom(
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                          ),
                                          onSelectionChanged:
                                              (Set<bool> newSelection) {
                                                setState(() {
                                                  _showBySum =
                                                      newSelection.first;
                                                });
                                              },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    Expanded(
                                      child: data.isEmpty
                                          ? const Center(
                                              child: Text('Нет данных'),
                                            )
                                          : BarChart(
                                              BarChartData(
                                                alignment: BarChartAlignment
                                                    .spaceAround,
                                                maxY: _getMaxY(data),
                                                barTouchData: BarTouchData(
                                                  touchTooltipData: BarTouchTooltipData(
                                                    getTooltipColor: (_) =>
                                                        Colors.blueGrey
                                                            .withValues(
                                                              alpha: 0.9,
                                                            ),
                                                    getTooltipItem:
                                                        (
                                                          group,
                                                          groupIndex,
                                                          rod,
                                                          rodIndex,
                                                        ) {
                                                          final suffix =
                                                              _showBySum
                                                              ? ' ₽'
                                                              : ' шт.';
                                                          return BarTooltipItem(
                                                            '${rod.toY.toStringAsFixed(0)}$suffix',
                                                            const TextStyle(
                                                              color:
                                                                  Colors.white,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
                                                            ),
                                                          );
                                                        },
                                                  ),
                                                ),
                                                titlesData: FlTitlesData(
                                                  show: true,
                                                  bottomTitles: AxisTitles(
                                                    sideTitles: SideTitles(
                                                      showTitles: true,
                                                      getTitlesWidget:
                                                          (value, meta) {
                                                            return _getBottomTitles(
                                                              value,
                                                              meta,
                                                              data,
                                                            );
                                                          },
                                                      reservedSize: 30,
                                                    ),
                                                  ),
                                                  leftTitles: const AxisTitles(
                                                    sideTitles: SideTitles(
                                                      showTitles: false,
                                                    ),
                                                  ),
                                                  topTitles: const AxisTitles(
                                                    sideTitles: SideTitles(
                                                      showTitles: false,
                                                    ),
                                                  ),
                                                  rightTitles: const AxisTitles(
                                                    sideTitles: SideTitles(
                                                      showTitles: false,
                                                    ),
                                                  ),
                                                ),
                                                gridData: const FlGridData(
                                                  show: false,
                                                ),
                                                borderData: FlBorderData(
                                                  show: false,
                                                ),
                                                barGroups: _getBarGroups(data),
                                              ),
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 1,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Последние возвраты',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 16),
                              Expanded(
                                child: ListView.separated(
                                  itemCount: data.take(10).length,
                                  separatorBuilder: (_, __) => const Divider(),
                                  itemBuilder: (context, index) {
                                    final item = data[index];
                                    return ListTile(
                                      leading: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: item['marketplace'] == 'ozon'
                                              ? Colors.blue.withValues(
                                                  alpha: 0.1,
                                                )
                                              : Colors.purple.withValues(
                                                  alpha: 0.1,
                                                ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Icon(
                                          item['marketplace'] == 'ozon'
                                              ? Icons.store
                                              : Icons.storefront,
                                          color: item['marketplace'] == 'ozon'
                                              ? Colors.blue
                                              : Colors.purple,
                                          size: 20,
                                        ),
                                      ),
                                      title: Text(
                                        item['product_name'] ?? 'Товар',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        item['return_reason'] ?? '',
                                      ),
                                      trailing: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '${item['amount'] ?? 0} ₽',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  color:
                                                      Colors.redAccent.shade100,
                                                ),
                                          ),
                                          Text(
                                            (item['return_date'] as String?)
                                                    ?.split('T')
                                                    .first ??
                                                '',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: Colors.grey.shade500,
                                                ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(String label, String value) {
    bool isSelected = _selectedPeriod == value;
    if (value == 'custom' && _selectedPeriod == 'custom') {
      if (_customDateRange != null) {
        final start = _customDateRange!.start;
        final end = _customDateRange!.end;

        final hasDifferentYears = start.year != end.year;

        final startFormat = hasDifferentYears
            ? DateFormat('d MMM y', 'ru')
            : DateFormat('d MMM', 'ru');
        final endFormat = hasDifferentYears
            ? DateFormat('d MMM y', 'ru')
            : DateFormat('d MMM', 'ru');


        if (hasDifferentYears) {
          label = '${startFormat.format(start)} - ${endFormat.format(end)}';
        } else {
          if (start.year != DateTime.now().year) {
            label =
                '${DateFormat('d MMM', 'ru').format(start)} - ${DateFormat('d MMM y', 'ru').format(end)}';
          } else {
            label =
                '${DateFormat('d MMM', 'ru').format(start)} - ${DateFormat('d MMM', 'ru').format(end)}';
          }
        }
      }
    }

    return GestureDetector(
      onTap: () async {
        if (value == 'custom') {
          final values = await showDialog<List<DateTime?>>(
            context: context,
            builder: (BuildContext context) {
              List<DateTime?> dates = [
                _customDateRange?.start ??
                    DateTime.now().subtract(const Duration(days: 7)),
                _customDateRange?.end ?? DateTime.now(),
              ];

              return StatefulBuilder(
                builder: (context, setStateDialog) {
                  return Dialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: SizedBox(
                      width: 400,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CalendarDatePicker2(
                            config: CalendarDatePicker2Config(
                              calendarType: CalendarDatePicker2Type.range,
                              selectedDayHighlightColor: _accentColor,
                              dayTextStyle: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                              selectedDayTextStyle: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                              yearTextStyle: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                              selectedYearTextStyle: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            value: dates,
                            onValueChanged: (v) {
                              setStateDialog(() {
                                dates = v;
                              });
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                TextButton.icon(
                                  icon: const Icon(Icons.today, size: 16),
                                  label: const Text('До сегодня'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: _accentColor,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                  onPressed: () {
                                    if (dates.isNotEmpty && dates[0] != null) {
                                      setStateDialog(() {
                                        dates = [dates[0], DateTime.now()];
                                      });
                                    }
                                  },
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                      ),
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Отмена'),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _accentColor,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                      ),
                                      onPressed: () =>
                                          Navigator.pop(context, dates),
                                      child: const Text('Выбрать'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );

          if (values != null && values.isNotEmpty) {
            final startDate = values[0];
            final endDate = values.length > 1 && values[1] != null
                ? values[1]!
                : startDate!;
            setState(() {
              _customDateRange = DateTimeRange(start: startDate!, end: endDate);
              _selectedPeriod = value;
              _dataFuture = _fetchData();
            });
            _saveSelectedPeriod(value);
          }
        } else {
          setState(() {
            _selectedPeriod = value;
            _dataFuture = _fetchData();
          });
          _saveSelectedPeriod(value);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? _accentColor.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? _accentColor : Colors.grey,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      value,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _getPeriodDays() {
    if (_selectedPeriod == '7d') return 7;
    if (_selectedPeriod == '30d') return 30;
    if (_selectedPeriod == 'year') return 365;
    if (_selectedPeriod == 'all') return 365;
    if (_selectedPeriod == 'custom' && _customDateRange != null) {
      return _customDateRange!.end.difference(_customDateRange!.start).inDays +
          1;
    }
    return 30;
  }

  DateTime _getGroupKey(DateTime date, int periodDays) {
    if (periodDays <= 14) {
      return DateTime(date.year, date.month, date.day);
    } else if (periodDays <= 60) {
      final daysToSubtract = date.weekday - 1;
      final monday = date.subtract(Duration(days: daysToSubtract));
      return DateTime(monday.year, monday.month, monday.day);
    } else {
      return DateTime(date.year, date.month, 1);
    }
  }

  double _getMaxY(List<Map<String, dynamic>> data) {
    final counts = _getDateCounts(data);
    if (counts.isEmpty) return 1000;
    return (counts.values.reduce((a, b) => a > b ? a : b) * 1.2) + 10;
  }

  Map<DateTime, double> _getDateCounts(List<Map<String, dynamic>> data) {
    final counts = <DateTime, double>{};
    final periodDays = _getPeriodDays();

    for (var item in data) {
      final dateStr = item['return_date'] as String?;
      if (dateStr == null) continue;
      try {
        final date = DateTime.parse(dateStr);
        final groupKey = _getGroupKey(date, periodDays);

        final valueToAdd = _showBySum
            ? ((item['amount'] as num?)?.toDouble() ?? 0.0)
            : 1.0;

        counts[groupKey] = (counts[groupKey] ?? 0.0) + valueToAdd;
      } catch (_) {}
    }
    return counts;
  }

  List<BarChartGroupData> _getBarGroups(List<Map<String, dynamic>> data) {
    final counts = _getDateCounts(data);
    final sortedKeys = counts.keys.toList()..sort();

    final periodDays = _getPeriodDays();
    int maxBars = 14;
    if (periodDays > 60) maxBars = 12;

    final recentKeys = sortedKeys.length > maxBars
        ? sortedKeys.sublist(sortedKeys.length - maxBars)
        : sortedKeys;

    return List.generate(recentKeys.length, (index) {
      final date = recentKeys[index];
      return BarChartGroupData(
        x: index,
        barRods: [
          BarChartRodData(
            toY: counts[date]!,
            gradient: LinearGradient(
              colors: [
                _accentColor.withValues(alpha: 0.8),
                _accentColor.withValues(alpha: 0.3),
              ],
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
            ),
            width: periodDays > 60 ? 32 : 24,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
            backDrawRodData: BackgroundBarChartRodData(
              show: true,
              toY: _getMaxY(data),
              color: Colors.grey.withValues(alpha: 0.1),
            ),
          ),
        ],
      );
    });
  }

  Widget _getBottomTitles(
    double value,
    TitleMeta meta,
    List<Map<String, dynamic>> data,
  ) {
    final counts = _getDateCounts(data);
    final sortedKeys = counts.keys.toList()..sort();

    final periodDays = _getPeriodDays();
    int maxBars = 14;
    if (periodDays > 60) maxBars = 12;

    final recentKeys = sortedKeys.length > maxBars
        ? sortedKeys.sublist(sortedKeys.length - maxBars)
        : sortedKeys;

    if (value.toInt() >= recentKeys.length) return const Text('');

    final date = recentKeys[value.toInt()];
    String titleText = '';

    if (periodDays <= 14) {
      titleText = DateFormat('d MMM', 'ru').format(date);
    } else if (periodDays <= 60) {
      final endOfWeek = date.add(const Duration(days: 6));
      final monthStr = DateFormat('MMM', 'ru').format(date);
      titleText = '${date.day}-${endOfWeek.day} $monthStr';
    } else {
      titleText = DateFormat('MMM', 'ru').format(date);
    }

    if (titleText.isNotEmpty) {
      titleText = titleText[0].toUpperCase() + titleText.substring(1);
    }

    return SideTitleWidget(
      meta: meta,
      space: 4,
      child: Text(
        titleText,
        style: const TextStyle(fontSize: 10, color: Colors.grey),
      ),
    );
  }
}
