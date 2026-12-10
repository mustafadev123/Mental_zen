import '../services/app_lock_policy.dart';

/// Device-local app lock settings for one account. The PIN itself is never
/// stored; only a salted PBKDF2 hash.
class AppLockSettings {
  const AppLockSettings({
    this.enabled = false,
    this.timeout = AppLockPolicy.defaultTimeout,
    this.biometricsEnabled = false,
    this.pinHash,
    this.pinSalt,
    this.pinIterations = 0,
    this.failedAttempts = 0,
    this.lockoutUntil,
  });

  final bool enabled;
  final Duration timeout;
  final bool biometricsEnabled;
  final String? pinHash;
  final String? pinSalt;
  final int pinIterations;
  final int failedAttempts;
  final DateTime? lockoutUntil;

  bool get hasPin => pinHash != null && pinSalt != null;

  AppLockSettings copyWith({
    bool? enabled,
    Duration? timeout,
    bool? biometricsEnabled,
    String? pinHash,
    String? pinSalt,
    int? pinIterations,
    int? failedAttempts,
    DateTime? lockoutUntil,
    bool clearLockout = false,
  }) {
    return AppLockSettings(
      enabled: enabled ?? this.enabled,
      timeout: timeout ?? this.timeout,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      pinHash: pinHash ?? this.pinHash,
      pinSalt: pinSalt ?? this.pinSalt,
      pinIterations: pinIterations ?? this.pinIterations,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockoutUntil: clearLockout ? null : lockoutUntil ?? this.lockoutUntil,
    );
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'timeoutSeconds': timeout.inSeconds,
    'biometricsEnabled': biometricsEnabled,
    'pinHash': pinHash,
    'pinSalt': pinSalt,
    'pinIterations': pinIterations,
    'failedAttempts': failedAttempts,
    'lockoutUntil': lockoutUntil?.toUtc().toIso8601String(),
  };

  factory AppLockSettings.fromJson(Map<String, Object?> json) {
    final lockout = json['lockoutUntil'] as String?;
    return AppLockSettings(
      enabled: json['enabled'] as bool? ?? false,
      timeout: Duration(
        seconds:
            json['timeoutSeconds'] as int? ??
            AppLockPolicy.defaultTimeout.inSeconds,
      ),
      biometricsEnabled: json['biometricsEnabled'] as bool? ?? false,
      pinHash: json['pinHash'] as String?,
      pinSalt: json['pinSalt'] as String?,
      pinIterations: json['pinIterations'] as int? ?? 0,
      failedAttempts: json['failedAttempts'] as int? ?? 0,
      lockoutUntil: lockout == null ? null : DateTime.tryParse(lockout),
    );
  }
}
