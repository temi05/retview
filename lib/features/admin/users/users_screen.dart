import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/utils/app_snackbars.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _users = [];

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    try {
      final response = await Supabase.instance.client
          .from('profiles')
          .select()
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _users = List<Map<String, dynamic>>.from(response);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching users: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        AppSnackbars.showError(context, 'Ошибка загрузки пользователей: $e');
      }
    }
  }

  Future<void> _deleteUser(String userId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удаление пользователя'),
        content: const Text(
          'Вы уверены, что хотите удалить этого пользователя?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      if (!mounted) return;
      setState(() => _isLoading = true);

      await Supabase.instance.client.functions.invoke(
        'delete-user',
        body: {'target_user_id': userId},
      );

      await _fetchUsers();

      if (mounted) {
        AppSnackbars.showSuccess(context, 'Пользователь полностью удален');
      }
    } on FunctionException catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        String errorMessage = 'Ошибка функции';
        if (e.details != null &&
            e.details is Map &&
            (e.details as Map)['error'] != null) {
          errorMessage = (e.details as Map)['error'].toString();
        } else if (e.reasonPhrase != null) {
          errorMessage = e.reasonPhrase!;
        }
        AppSnackbars.showError(context, errorMessage);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackbars.showError(context, 'Ошибка удаления: $e');
      }
    }
  }

  Future<void> _showEditUserDialog(Map<String, dynamic> user) async {
    final fullNameController = TextEditingController(text: user['full_name']);
    String selectedRole = user['role'] ?? 'analyst';
    bool isLoading = false;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text('Редактировать пользователя'),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: fullNameController,
                      decoration: const InputDecoration(labelText: 'ФИО'),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: const InputDecoration(labelText: 'Роль'),
                      items: const [
                        DropdownMenuItem(value: 'admin', child: Text('Админ')),
                        DropdownMenuItem(
                          value: 'analyst',
                          child: Text('Аналитик'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setStateDialog(() {
                            selectedRole = value;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          setStateDialog(() => isLoading = true);
                          try {
                            await Supabase.instance.client.functions.invoke(
                                'update-user',
                                body: {
                                  'target_user_id': user['id'],
                                  'full_name': fullNameController.text.trim(),
                                  'role': selectedRole,
                                },
                              );
                            if (context.mounted) {
                              Navigator.of(context).pop();
                            }
                          } catch (e) {
                            if (context.mounted) {
                              AppSnackbars.showError(context, 'Ошибка обновления: $e');
                            }
                            setStateDialog(() => isLoading = false);
                          }
                        },
                  child: isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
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

    _fetchUsers();
  }

  Future<void> _showUpdatePasswordDialog(Map<String, dynamic> user) async {
    final passwordController = TextEditingController();
    bool isLoading = false;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: Text('Сменить пароль для ${user['full_name']}'),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: passwordController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Новый пароль',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          final newPassword = passwordController.text.trim();
                          if (newPassword.isEmpty || newPassword.length < 6) {
                            AppSnackbars.showWarning(context, 'Пароль должен быть не менее 6 символов');
                            return;
                          }

                          setStateDialog(() => isLoading = true);
                          try {
                            await Supabase.instance.client.functions.invoke(
                              'update-user-password',
                              body: {
                                'user_id': user['id'],
                                'new_password': newPassword,
                              },
                            );
                            if (context.mounted) {
                              AppSnackbars.showSuccess(context, 'Пароль успешно изменен');
                              Navigator.of(context).pop();
                            }
                          } on FunctionException catch (e) {
                            if (context.mounted) {
                              String errorMessage = 'Ошибка функции';
                              if (e.details != null &&
                                  e.details is Map &&
                                  (e.details as Map)['error'] != null) {
                                errorMessage = (e.details as Map)['error']
                                    .toString();
                              } else if (e.reasonPhrase != null) {
                                errorMessage = e.reasonPhrase!;
                              }
                              AppSnackbars.showError(context, errorMessage);
                            }
                            setStateDialog(() => isLoading = false);
                          } catch (e) {
                            if (context.mounted) {
                              AppSnackbars.showError(context, 'Ошибка обновления пароля: $e');
                            }
                            setStateDialog(() => isLoading = false);
                          }
                        },
                  child: isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Сменить пароль'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showAddUserDialog() async {
    final fullNameController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    String selectedRole = 'analyst';
    bool isLoading = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text('Новый пользователь'),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: fullNameController,
                        decoration: const InputDecoration(labelText: 'ФИО'),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: emailController,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: passwordController,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Пароль'),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: selectedRole,
                        decoration: const InputDecoration(labelText: 'Роль'),
                        items: const [
                          DropdownMenuItem(
                            value: 'admin',
                            child: Text('Админ'),
                          ),
                          DropdownMenuItem(
                            value: 'analyst',
                            child: Text('Аналитик'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setStateDialog(() {
                              selectedRole = value;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          setStateDialog(() => isLoading = true);
                          try {
                            await Supabase.instance.client.functions.invoke(
                              'create-user',
                              body: {
                                'email': emailController.text.trim(),
                                'password': passwordController.text.trim(),
                                'full_name': fullNameController.text.trim(),
                                'role': selectedRole,
                              },
                            );

                            if (context.mounted) {
                              Navigator.of(context).pop();
                            }
                          } on FunctionException catch (e) {
                            if (context.mounted) {
                              String errorMessage = 'Произошла ошибка функции';

                              if (e.details != null &&
                                  e.details is Map &&
                                  (e.details as Map)['error'] != null) {
                                errorMessage = (e.details as Map)['error']
                                    .toString();
                                if (errorMessage.contains(
                                  'already been registered',
                                )) {
                                  errorMessage =
                                      'Пользователь с таким email уже зарегистрирован.';
                                }
                              } else if (e.reasonPhrase != null) {
                                errorMessage = e.reasonPhrase!;
                              }

                              AppSnackbars.showError(context, errorMessage);
                            }
                            setStateDialog(() => isLoading = false);
                          } on AuthException catch (e) {
                            if (context.mounted) {
                              AppSnackbars.showError(context, e.message);
                            }
                            setStateDialog(() => isLoading = false);
                          } catch (e) {
                            if (context.mounted) {
                              AppSnackbars.showError(context, 'Ошибка регистрации: $e');
                            }
                            setStateDialog(() => isLoading = false);
                          }
                        },
                  child: isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Добавить'),
                ),
              ],
            );
          },
        );
      },
    );

    _fetchUsers();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Пользователи',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
              ),
              FilledButton.icon(
                onPressed: _showAddUserDialog,
                icon: const Icon(Icons.add),
                label: const Text('Добавить пользователя'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const double minWidth = 900;
                final bool useHorizontalScroll = constraints.maxWidth < minWidth;

                Widget tableHeader() {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    ),
                    child: Row(
                      children: [
                        const Expanded(flex: 3, child: Text('Имя', style: TextStyle(fontWeight: FontWeight.bold))),
                        const Expanded(flex: 3, child: Text('Email', style: TextStyle(fontWeight: FontWeight.bold))),
                        const Expanded(flex: 2, child: Text('Роль', style: TextStyle(fontWeight: FontWeight.bold))),
                        const Expanded(flex: 2, child: Text('Регистрация', style: TextStyle(fontWeight: FontWeight.bold))),
                        const Expanded(flex: 2, child: Text('Действия', style: TextStyle(fontWeight: FontWeight.bold))),
                      ],
                    ),
                  );
                }

                Widget userRow(Map<String, dynamic> user) {
                  return Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: Theme.of(context).dividerColor.withValues(alpha: 0.1),
                        ),
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {},
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                                      child: Text(
                                        (user['full_name'] ?? '?')[0].toUpperCase(),
                                        style: TextStyle(
                                          color: Theme.of(context).colorScheme.primary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        user['full_name'] ?? 'Без имени',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  user['email'] ?? '',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: user['role'] == 'admin'
                                          ? Colors.blue.withValues(alpha: 0.15)
                                          : Colors.grey.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: user['role'] == 'admin'
                                            ? Colors.blue.withValues(alpha: 0.3)
                                            : Colors.grey.withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: Text(
                                      user['role'] == 'admin' ? 'Админ' : 'Аналитик',
                                      style: TextStyle(
                                        color: user['role'] == 'admin' ? Colors.blue : Colors.grey[400],
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  user['created_at'] != null
                                      ? DateTime.parse(user['created_at']).toLocal().toString().split(' ')[0]
                                      : '',
                                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildActionButton(
                                      icon: Icons.vpn_key_outlined,
                                      color: Colors.orange,
                                      tooltip: 'Пароль',
                                      onPressed: () => _showUpdatePasswordDialog(user),
                                    ),
                                    _buildActionButton(
                                      icon: Icons.edit_outlined,
                                      color: Colors.blue,
                                      tooltip: 'Изменить',
                                      onPressed: () => _showEditUserDialog(user),
                                    ),
                                    _buildActionButton(
                                      icon: Icons.delete_outline,
                                      color: Colors.red,
                                      tooltip: 'Удалить',
                                      onPressed: () => _deleteUser(user['id']),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                final tableWidget = Column(
                  children: [
                    tableHeader(),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _users.length,
                        itemBuilder: (context, index) => userRow(_users[index]),
                      ),
                    ),
                  ],
                );

                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: useHorizontalScroll
                      ? SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: minWidth,
                            child: tableWidget,
                          ),
                        )
                      : tableWidget,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      icon: Icon(icon, color: color.withValues(alpha: 0.8), size: 20),
      onPressed: onPressed,
      tooltip: tooltip,
      hoverColor: color.withValues(alpha: 0.1),
      splashRadius: 24,
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    );
  }
}
