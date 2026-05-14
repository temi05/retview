import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../auth/login_screen.dart';
import '../../../core/models/api_key_model.dart';
import '../../../core/utils/app_snackbars.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  User? _user;
  Map<String, dynamic>? _profile;
  bool _isLoading = true;

  final _ozonClientIdController = TextEditingController();
  final _ozonApiKeyController = TextEditingController();
  final _wbApiKeyController = TextEditingController();

  bool _isSavingOzon = false;
  bool _isSavingWb = false;

  @override
  void initState() {
    super.initState();
    _fetchProfileAndKeys();
  }

  @override
  void dispose() {
    _ozonClientIdController.dispose();
    _ozonApiKeyController.dispose();
    _wbApiKeyController.dispose();
    super.dispose();
  }

  Future<void> _fetchProfileAndKeys() async {
    await Future.wait([_fetchProfile(), _fetchApiKeys()]);
  }

  Future<void> _fetchProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      try {
        final data = await Supabase.instance.client
            .from('profiles')
            .select()
            .eq('id', user.id)
            .maybeSingle();

        if (mounted) {
          setState(() {
            _user = user;
            _profile = data;
          });
        }
      } catch (e) {
        debugPrint('Error fetching profile: $e');
      }
    }
  }

  Future<void> _fetchApiKeys() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      final data = await Supabase.instance.client
          .from('api_keys')
          .select()
          .eq('user_id', user.id);

      if (data != null && data.isNotEmpty) {
        for (var item in data) {
          final key = ApiKeyModel.fromJson(item);
          if (key.isOzon) {
            _ozonClientIdController.text = key.clientId ?? '';
            _ozonApiKeyController.text = key.apiKey;
          } else if (key.isWildberries) {
            _wbApiKeyController.text = key.apiKey;
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching API keys: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveApiKey(String marketplace) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    setState(() {
      if (marketplace == 'ozon') _isSavingOzon = true;
      if (marketplace == 'wb') _isSavingWb = true;
    });

    try {
      final String apiKey = marketplace == 'ozon'
          ? _ozonApiKeyController.text.trim()
          : _wbApiKeyController.text.trim();

      final String? clientId = marketplace == 'ozon'
          ? _ozonClientIdController.text.trim()
          : null;

      if (apiKey.isEmpty) {
        AppSnackbars.showWarning(context, 'API ключ не может быть пустым');
        return;
      }

      final keyData = {
        'user_id': user.id,
        'marketplace': marketplace,
        'api_key': apiKey,
        if (clientId != null) 'client_id': clientId,
        'updated_at': DateTime.now().toIso8601String(),
      };

      await Supabase.instance.client
          .from('api_keys')
          .upsert(keyData, onConflict: 'user_id, marketplace');

      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Настройки для ${marketplace.toUpperCase()} успешно сохранены!',
        );
      }
    } catch (e) {
      debugPrint('Error saving API key: $e');
      if (mounted) {
        AppSnackbars.showError(context, 'Ошибка при сохранении: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          if (marketplace == 'ozon') _isSavingOzon = false;
          if (marketplace == 'wb') _isSavingWb = false;
        });
      }
    }
  }

  Future<void> _showEditProfileDialog() async {
    if (_profile == null) return;

    final fullNameController = TextEditingController(
      text: _profile!['full_name'],
    );
    String selectedRole = _profile!['role'] ?? 'analyst';
    bool isSavingProfile = false;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text('Редактировать профиль'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: fullNameController,
                    decoration: const InputDecoration(
                      labelText: 'ФИО',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_profile?['role'] == 'admin')
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'Роль',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'admin', child: Text('Админ')),
                        DropdownMenuItem(
                          value: 'analyst',
                          child: Text('Аналитик'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setStateDialog(() => selectedRole = value);
                        }
                      },
                    )
                  else
                    TextFormField(
                      initialValue: selectedRole.toUpperCase(),
                      enabled: false,
                      decoration: const InputDecoration(
                        labelText: 'Роль (нельзя изменить)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: isSavingProfile
                      ? null
                      : () async {
                          setStateDialog(() => isSavingProfile = true);
                          try {
                            final userId =
                                Supabase.instance.client.auth.currentUser?.id;
                            if (userId == null) return;

                            await Supabase.instance.client.functions.invoke(
                              'update-user',
                              body: {
                                'target_user_id': userId,
                                'full_name': fullNameController.text.trim(),
                                'role': selectedRole,
                              },
                            );

                            await _fetchProfile();

                            if (context.mounted) {
                              Navigator.pop(context);
                              AppSnackbars.showSuccess(
                                context,
                                'Профиль обновлен',
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              AppSnackbars.showError(context, 'Ошибка: $e');
                            }
                          } finally {
                            if (mounted) {
                              setStateDialog(() => isSavingProfile = false);
                            }
                          }
                        },
                  child: isSavingProfile
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Сохранить'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Настройки', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 24),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Профиль',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      IconButton(
                        onPressed: _showEditProfileDialog,
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        tooltip: 'Редактировать профиль',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(_profile?['full_name'] ?? 'Имя не указано'),
                    subtitle: Text(_user?.email ?? ''),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.security),
                    title: const Text('Роль'),
                    subtitle: Text(
                      (_profile?['role'] ?? 'user').toString().toUpperCase(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          if (_profile?['role'] != 'admin') ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.hub_outlined,
                          color: Colors.tealAccent,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Интеграции с маркетплейсами',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    _buildMarketplaceSection(
                      context,
                      title: 'Ozon',
                      icon: Icons.store,
                      color: Colors.blueAccent,
                      isSaving: _isSavingOzon,
                      onSave: () => _saveApiKey('ozon'),
                      children: [
                        _buildTextField(
                          controller: _ozonClientIdController,
                          label: 'Client Id',
                          hint: 'Например: 123456',
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: _ozonApiKeyController,
                          label: 'API Key',
                          hint: 'Ваш секретный API ключ Ozon',
                          isPassword: true,
                        ),
                      ],
                    ),

                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16.0),
                      child: Divider(),
                    ),

                    _buildMarketplaceSection(
                      context,
                      title: 'Wildberries',
                      icon: Icons.storefront,
                      color: Colors.purpleAccent,
                      isSaving: _isSavingWb,
                      onSave: () => _saveApiKey('wb'),
                      children: [
                        _buildTextField(
                          controller: _wbApiKeyController,
                          label: 'API Key',
                          hint: 'Токен из личного кабинета WB (Статистика)',
                          isPassword: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          Card(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Приложение',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  const ListTile(
                    leading: Icon(Icons.info_outline),
                    title: Text('Версия'),
                    subtitle: Text('1.1.0 (API Integration)'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () async {
              await Supabase.instance.client.auth.signOut();
              if (context.mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              }
            },
            icon: const Icon(Icons.logout),
            label: const Text('Выйти из аккаунта'),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          ),
        ],
      ),
    );
  }

  Widget _buildMarketplaceSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required List<Widget> children,
    required bool isSaving,
    required VoidCallback onSave,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            IconButton.filledTonal(
              onPressed: isSaving ? null : onSave,
              icon: isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save, size: 18),
              style: IconButton.styleFrom(
                backgroundColor: color.withValues(alpha: 0.1),
                foregroundColor: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    bool isPassword = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: isPassword,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
    );
  }
}
