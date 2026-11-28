import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/security_repository_impl.dart';
import '../../domain/models/security_settings.dart';
import '../../domain/repositories/security_repository.dart';

class SecurityState {
  const SecurityState({
    this.isLocked = false,
    this.isPrivacyShieldActive = false,
    this.settings = const SecuritySettings(),
    this.lockout = const LockoutInfo(),
    this.canUseBiometrics = false,
    this.isInitialized = false,
  });

  final bool isLocked;
  final bool isPrivacyShieldActive;
  final SecuritySettings settings;
  final LockoutInfo lockout;
  final bool canUseBiometrics;
  final bool isInitialized;

  SecurityState copyWith({
    bool? isLocked,
    bool? isPrivacyShieldActive,
    SecuritySettings? settings,
    LockoutInfo? lockout,
    bool? canUseBiometrics,
    bool? isInitialized,
  }) {
    return SecurityState(
      isLocked: isLocked ?? this.isLocked,
      isPrivacyShieldActive:
          isPrivacyShieldActive ?? this.isPrivacyShieldActive,
      settings: settings ?? this.settings,
      lockout: lockout ?? this.lockout,
      canUseBiometrics: canUseBiometrics ?? this.canUseBiometrics,
      isInitialized: isInitialized ?? this.isInitialized,
    );
  }
}

final securityControllerProvider =
    NotifierProvider<SecurityController, SecurityState>(SecurityController.new);

class SecurityController extends Notifier<SecurityState>
    with WidgetsBindingObserver {
  late SecurityRepository _repository;
  Stopwatch? _pauseStopwatch;
  Timer? _countdownTimer;

  @override
  SecurityState build() {
    _repository = ref.watch(securityRepositoryProvider);
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      _countdownTimer?.cancel();
      _pauseStopwatch?.stop();
      WidgetsBinding.instance.removeObserver(this);
    });

    Future.microtask(_init);
    return const SecurityState();
  }

  Future<void> _init() async {
    final settings = await _repository.loadSettings();
    final canBio = await _repository.canCheckBiometrics();
    final lockout = await _repository.getLockoutInfo();
    if (!ref.mounted) return;

    state = state.copyWith(
      settings: settings,
      lockout: lockout,
      canUseBiometrics: canBio,
      isLocked: settings.isPinEnabled,
      isInitialized: true,
    );

    if (lockout.isLockedOut) {
      _startLockoutCountdown();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!this.state.settings.isPinEnabled) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pauseStopwatch ??= Stopwatch()..start();

      // Активируем Privacy Shield для диспетчера задач
      if (this.state.settings.isHideContentEnabled &&
          !this.state.isPrivacyShieldActive) {
        this.state = this.state.copyWith(isPrivacyShieldActive: true);
      }
    } else if (state == AppLifecycleState.inactive) {
      // При inactive (шторка уведомлений, системный диалог) включаем Privacy Shield если нужно,
      // но не фиксируем _pauseStopwatch, чтобы транзитные диалоги/шторки не вызывали ложную автоблокировку
      if (this.state.settings.isHideContentEnabled &&
          !this.state.isPrivacyShieldActive) {
        this.state = this.state.copyWith(isPrivacyShieldActive: true);
      }
    } else if (state == AppLifecycleState.resumed) {
      // Снимаем Privacy Shield при возврате на передний план
      this.state = this.state.copyWith(isPrivacyShieldActive: false);

      // Синхронизируем таймер блокировки
      _refreshLockout();

      if (_pauseStopwatch != null) {
        _pauseStopwatch!.stop();
        final elapsed = _pauseStopwatch!.elapsed.inSeconds;
        final timeout = this.state.settings.autoLockDuration.seconds;

        if (elapsed >= timeout) {
          this.state = this.state.copyWith(isLocked: true);
        }
        _pauseStopwatch = null;
      }
    }
  }

  Future<void> _refreshLockout() async {
    final lockout = await _repository.getLockoutInfo();
    if (!ref.mounted) return;
    state = state.copyWith(lockout: lockout);
    if (lockout.isLockedOut) {
      _startLockoutCountdown();
    } else {
      _countdownTimer?.cancel();
    }
  }

  void _startLockoutCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (!ref.mounted) {
        _countdownTimer?.cancel();
        return;
      }
      final lockout = await _repository.getLockoutInfo();
      if (!ref.mounted) {
        _countdownTimer?.cancel();
        return;
      }
      state = state.copyWith(lockout: lockout);

      if (!lockout.isLockedOut) {
        _countdownTimer?.cancel();
      }
    });
  }

  Future<bool> verifyCurrentPin(String pin) async {
    final lockout = await _repository.getLockoutInfo();
    if (!ref.mounted) return false;
    if (lockout.isLockedOut) {
      if (state.lockout.remainingSeconds != lockout.remainingSeconds) {
        state = state.copyWith(lockout: lockout);
      }
      return false;
    }

    final isValid = await _repository.verifyPin(pin);
    if (!ref.mounted) return isValid;
    if (isValid) {
      _countdownTimer?.cancel();
      await _repository.resetLockout();
      if (!ref.mounted) return true;
      state = state.copyWith(
        lockout: const LockoutInfo(),
      );
      return true;
    } else {
      final updatedLockout = await _repository.recordFailedAttempt();
      if (!ref.mounted) return false;
      state = state.copyWith(lockout: updatedLockout);

      if (updatedLockout.isLockedOut) {
        _startLockoutCountdown();
      }
      return false;
    }
  }

  Future<bool> verifyAndUnlock(String pin) async {
    final lockout = await _repository.getLockoutInfo();
    if (!ref.mounted) return false;
    if (lockout.isLockedOut) {
      if (state.lockout.remainingSeconds != lockout.remainingSeconds) {
        state = state.copyWith(lockout: lockout);
      }
      return false;
    }

    final isValid = await _repository.verifyPin(pin);
    if (!ref.mounted) return isValid;
    if (isValid) {
      _countdownTimer?.cancel();
      await _repository.resetLockout();
      if (!ref.mounted) return true;
      state = state.copyWith(
        isLocked: false,
        isPrivacyShieldActive: false,
        lockout: const LockoutInfo(),
      );
      _pauseStopwatch = null;
      return true;
    } else {
      final updatedLockout = await _repository.recordFailedAttempt();
      if (!ref.mounted) return false;
      state = state.copyWith(lockout: updatedLockout);

      if (updatedLockout.isLockedOut) {
        _startLockoutCountdown();
      }
      return false;
    }
  }

  Future<bool> unlockWithBiometrics({required String reason}) async {
    if (!state.settings.isBiometricsEnabled) return false;
    if (state.lockout.isBiometricsLockedOut || state.lockout.isLockedOut) {
      return false;
    }

    final success = await _repository.authenticateWithBiometrics(
      reason: reason,
    );
    if (!ref.mounted) return success;
    if (success) {
      _countdownTimer?.cancel();
      await _repository.resetLockout();
      if (!ref.mounted) return true;
      state = state.copyWith(
        isLocked: false,
        isPrivacyShieldActive: false,
        lockout: const LockoutInfo(),
      );
      _pauseStopwatch = null;
      return true;
    }
    return false;
  }

  Future<void> setPin(String pin) async {
    await _repository.setPin(pin);
    _countdownTimer?.cancel();
    // setPin уже вызывает saveSettings внутри репозитория — повторный вызов не нужен
    final settings = await _repository.loadSettings();
    if (!ref.mounted) return;
    state = state.copyWith(
      settings: settings,
      isLocked: false,
      isPrivacyShieldActive: false,
      lockout: const LockoutInfo(),
    );
  }

  Future<void> removePin() async {
    await _repository.removePin();
    _countdownTimer?.cancel();
    if (!ref.mounted) return;
    final updated = state.settings.copyWith(
      isPinEnabled: false,
      isBiometricsEnabled: false,
    );
    state = state.copyWith(
      settings: updated,
      isLocked: false,
      isPrivacyShieldActive: false,
      lockout: const LockoutInfo(),
    );
  }

  Future<void> setBiometricsEnabled(bool enabled) async {
    final updated = state.settings.copyWith(isBiometricsEnabled: enabled);
    await _repository.saveSettings(updated);
    if (!ref.mounted) return;
    state = state.copyWith(settings: updated);
  }

  Future<void> setAutoLockDuration(AutoLockDuration duration) async {
    final updated = state.settings.copyWith(autoLockDuration: duration);
    await _repository.saveSettings(updated);
    if (!ref.mounted) return;
    state = state.copyWith(settings: updated);
  }

  Future<void> setHideContentEnabled(bool enabled) async {
    final updated = state.settings.copyWith(isHideContentEnabled: enabled);
    await _repository.saveSettings(updated);
    if (!ref.mounted) return;
    state = state.copyWith(settings: updated);
  }

  void lockManually() {
    if (state.settings.isPinEnabled) {
      state = state.copyWith(isLocked: true);
    }
  }
}
