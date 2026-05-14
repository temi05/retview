import 'package:flutter/material.dart';

/// Утилитарный класс для стильных и современных уведомлений ("чучу чача").
/// Вместо стандартных скучных полосок, мы используем плавающие полупрозрачные
/// элементы с закруглёнными краями, тенями и приятной анимацией.
class AppSnackbars {
  static void _show(
    BuildContext context,
    String message, {
    required Color backgroundColor,
    required IconData icon,
    required Color iconColor,
    Duration duration = const Duration(seconds: 4),
  }) {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    scaffoldMessenger.hideCurrentSnackBar();

    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(20.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.1),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.3,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        padding: const EdgeInsets.only(bottom: 30, left: 24, right: 24),
        duration: duration,
        dismissDirection: DismissDirection.horizontal,
      ),
    );
  }

  /// Успешное действие (например, данные сохранены, файлы загружены)
  static void showSuccess(BuildContext context, String message) {
    _show(
      context,
      message,
      backgroundColor: const Color(0xFF1B2A1E), // Темно-зеленый премиальный фон
      icon: Icons.check_circle_rounded,
      iconColor: const Color(0xFF4ADE80), // Яркий ментоловый/зеленый акцент
    );
  }

  /// Ошибка (неверный пароль, сбой API)
  static void showError(BuildContext context, String message) {
    _show(
      context,
      message,
      backgroundColor: const Color(0xFF2E191A), // Темный красно-бордовый фон
      icon: Icons.error_rounded,
      iconColor: const Color(0xFFF87171), // Яркий лососевый/красный акцент
      duration: const Duration(seconds: 5),
    );
  }

  /// Информационное сообщение (обратите внимание, подсказка)
  static void showInfo(BuildContext context, String message) {
    _show(
      context,
      message,
      backgroundColor: const Color(0xFF1E2136), // Темно-синий/индиго фон
      icon: Icons.info_rounded,
      iconColor: const Color(0xFF60A5FA), // Голубой акцент
    );
  }

  /// Предупреждение (файл не того формата и т.д.)
  static void showWarning(BuildContext context, String message) {
    _show(
      context,
      message,
      backgroundColor: const Color(0xFF2E2413), // Темно-оранжевый/янтарный фон
      icon: Icons.warning_rounded,
      iconColor: const Color(0xFFFBBF24), // Желто-оранжевый акцент
    );
  }
}
