import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notifications/notification_service.dart';
import '../di.dart';
import '../domain/entities/app_update.dart';
import 'update_settings_provider.dart';

sealed class UpdateState {
  const UpdateState();
}

final class UpdateIdle extends UpdateState {
  const UpdateIdle();
}

final class UpdateChecking extends UpdateState {
  const UpdateChecking();
}

final class UpdateUpToDate extends UpdateState {
  const UpdateUpToDate();
}

final class UpdateAvailable extends UpdateState {
  const UpdateAvailable(this.update);

  final AppUpdate update;
}

final class UpdateDownloading extends UpdateState {
  const UpdateDownloading(this.update, this.progress);

  final AppUpdate update;
  final double progress;
}

final class UpdateError extends UpdateState {
  const UpdateError(this.error, {required this.isCheck});

  final Object error;
  final bool isCheck;
}

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

final class UpdateController extends Notifier<UpdateState> {
  // Хранит timestamp последней проверки — это состояние, не настройка
  static const _lastCheckKey = 'last_update_check_ms';

  @override
  UpdateState build() => const UpdateIdle();

  Future<void> checkForUpdate({
    bool silent = false,
    String Function(String version)? notifTitleBuilder,
    String? notifBody,
  }) async {
    if (state is UpdateChecking || state is UpdateDownloading) return;
    if (!silent) state = const UpdateChecking();
    try {
      final update = await ref.read(updateRepositoryProvider).checkForUpdate();
      if (!ref.mounted) return;
      if (update != null) {
        state = UpdateAvailable(update);
        if (silent && notifTitleBuilder != null) {
          final notify = ref.read(updateSettingsProvider).notifyUpdates;
          if (notify) {
            await NotificationService.showUpdateAvailable(
              notifTitleBuilder(update.version),
              notifBody ?? '',
            );
          }
        }
      } else {
        state = const UpdateUpToDate();
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = silent ? const UpdateIdle() : UpdateError(e, isCheck: true);
    }
  }

  Future<void> downloadAndInstall() async {
    final current = state;
    if (current is! UpdateAvailable) return;
    try {
      state = UpdateDownloading(current.update, 0);
      final repo = ref.read(updateRepositoryProvider);
      final path = await repo.downloadUpdate(
        current.update,
        onProgress: (received, total) {
          if (!ref.mounted) return;
          if (total != null && total > 0) {
            state = UpdateDownloading(
              current.update,
              (received / total).clamp(0.0, 1.0),
            );
          }
        },
      );
      if (!ref.mounted) return;
      await repo.installUpdate(current.update, path);
      if (!ref.mounted) return;
      state = const UpdateIdle();
    } catch (e) {
      if (!ref.mounted) return;
      state = UpdateError(e, isCheck: false);
    }
  }

  Future<void> maybeBackgroundCheck({
    required String Function(String version) notifTitleBuilder,
    required String notifBody,
  }) async {
    final repo = ref.read(updateRepositoryProvider);
    await repo.cleanupOldDownloads();
    if (!ref.mounted) return;

    // Настройки читаем из провайдера (единственный источник истины)
    final settings = ref.read(updateSettingsProvider);
    if (!settings.backgroundCheck) return;

    // _lastCheckKey — это состояние (не настройка), хранится в prefs напрямую
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) return;
    const minuteMs = 60000;
    final last = prefs.getInt(_lastCheckKey) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - last < settings.intervalMinutes * minuteMs) return;

    await checkForUpdate(
      silent: true,
      notifTitleBuilder: notifTitleBuilder,
      notifBody: notifBody,
    );
    if (!ref.mounted) return;
    if (state is! UpdateAvailable && state is! UpdateUpToDate) return;
    await prefs.setInt(_lastCheckKey, now);
    if (!ref.mounted) return;

    if (state is UpdateAvailable && settings.backgroundInstall) {
      await downloadAndInstall();
    }
  }
}
