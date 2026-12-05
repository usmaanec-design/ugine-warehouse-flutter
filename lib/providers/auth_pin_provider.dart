import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/app_constants.dart';
import '../core/utils/session_storage_utils.dart';

const String _kCustomPinPrefsKey = 'ugine_custom_security_pin_hash_v2';
const String _kLegacyPinPrefsKey = 'ugine_custom_security_pin_v1';
const String _kUsersPrefsKey = 'ugine_app_users_v2';
const String _kLegacyUsersPrefsKey = 'ugine_app_users_v1';
const String _kSessionRoleKey = 'warehouse_app_session_role';
const String _kSessionUserNameKey = 'warehouse_app_session_user_name';

String _generateSalt() {
  final rng = Random.secure();
  final bytes = List<int>.generate(12, (_) => rng.nextInt(256));
  return base64Url.encode(bytes);
}

String hashPinValue(String pin, {String? salt}) {
  final s = salt ?? _generateSalt();
  final digest = sha256.convert(utf8.encode('$s:$pin')).toString();
  return 'sha256:$s:$digest';
}

bool verifyPinAgainstStored(String enteredPin, String stored) {
  if (stored.startsWith('sha256:')) {
    final parts = stored.split(':');
    if (parts.length == 3) {
      final salt = parts[1];
      final expected = parts[2];
      final actual = sha256.convert(utf8.encode('$salt:$enteredPin')).toString();
      return actual == expected;
    }
    return false;
  }
  // Legacy plaintext compatibility
  return enteredPin == stored;
}

class AppUserAccount {
  final String id;
  final String name;
  final String pinHash; // Always stored as salted sha256:<salt>:<hash>
  final String role; // 'admin' | 'viewer'

  const AppUserAccount({
    required this.id,
    required this.name,
    required this.pinHash,
    required this.role,
  });

  /// Masked display for UI (never exposes raw PIN)
  String get pin => '••••';

  bool get isViewer => role == 'viewer';
  bool get isAdmin => role == 'admin';

  bool matchesPin(String entered) => verifyPinAgainstStored(entered, pinHash);

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'pinHash': pinHash,
        'role': role,
      };

  factory AppUserAccount.fromMap(Map<String, dynamic> map) {
    final rawHash = (map['pinHash'] ?? '').toString();
    final legacyPin = (map['pin'] ?? '').toString();
    final resolvedHash = rawHash.startsWith('sha256:')
        ? rawHash
        : (legacyPin.isNotEmpty ? hashPinValue(legacyPin) : '');
    return AppUserAccount(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? 'Guest User').toString(),
      pinHash: resolvedHash,
      role: (map['role'] ?? 'viewer').toString(),
    );
  }
}

class AuthSessionState {
  final bool isUnlocked;
  final String role; // 'admin' | 'viewer'
  final String userName;
  final String adminPinHash;
  final List<AppUserAccount> extraUsers;
  final int failedAttempts;
  final DateTime? lockedUntil;

  const AuthSessionState({
    required this.isUnlocked,
    required this.role,
    required this.userName,
    required this.adminPinHash,
    required this.extraUsers,
    this.failedAttempts = 0,
    this.lockedUntil,
  });

  bool get isViewOnly => role == 'viewer';
  bool get isAdmin => role != 'viewer';

  bool get isLockedOut =>
      lockedUntil != null && DateTime.now().isBefore(lockedUntil!);

  int get lockoutSecondsRemaining {
    if (!isLockedOut) return 0;
    return lockedUntil!.difference(DateTime.now()).inSeconds + 1;
  }

  AuthSessionState copyWith({
    bool? isUnlocked,
    String? role,
    String? userName,
    String? adminPinHash,
    List<AppUserAccount>? extraUsers,
    int? failedAttempts,
    DateTime? lockedUntil,
    bool clearLockout = false,
  }) {
    return AuthSessionState(
      isUnlocked: isUnlocked ?? this.isUnlocked,
      role: role ?? this.role,
      userName: userName ?? this.userName,
      adminPinHash: adminPinHash ?? this.adminPinHash,
      extraUsers: extraUsers ?? this.extraUsers,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockedUntil: clearLockout ? null : (lockedUntil ?? this.lockedUntil),
    );
  }
}

class PinAuthNotifier extends StateNotifier<AuthSessionState> {
  StreamSubscription? _cloudSub;

  PinAuthNotifier() : super(_initialState()) {
    _loadPersisted();
  }

  DocumentReference<Map<String, dynamic>>? get _cloudDoc {
    try {
      if (Firebase.apps.isEmpty) return null;
      final db =
          kFirestoreDatabaseId.isEmpty || kFirestoreDatabaseId == '(default)'
              ? FirebaseFirestore.instance
              : FirebaseFirestore.instanceFor(
                  app: Firebase.app(),
                  databaseId: kFirestoreDatabaseId,
                );
      return db.collection('settings').doc('auth_users');
    } catch (_) {
      return null;
    }
  }

  void _syncToCloud() {
    final doc = _cloudDoc;
    if (doc == null) return;
    doc
        .set({
          'adminPinHash': state.adminPinHash,
          'extraUsers': state.extraUsers.map((e) => e.toMap()).toList(),
          'updatedAt': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true))
        .catchError((_) {});
  }

  void _listenCloud() {
    final doc = _cloudDoc;
    if (doc == null) return;
    _cloudSub?.cancel();
    _cloudSub = doc.snapshots().listen((snap) {
      final data = snap.data();
      if (data == null) {
        _syncToCloud();
        return;
      }
      var nextHash = state.adminPinHash;
      final cloudHash = (data['adminPinHash'] ?? '').toString();
      final legacyCloudPin = (data['adminPin'] ?? '').toString();
      if (cloudHash.startsWith('sha256:')) {
        nextHash = cloudHash;
      } else if (RegExp(r'^\d{4}$').hasMatch(legacyCloudPin)) {
        nextHash = hashPinValue(legacyCloudPin);
      }

      final cloudUsers = (data['extraUsers'] is List)
          ? (data['extraUsers'] as List)
              .whereType<Map>()
              .map((e) => AppUserAccount.fromMap(Map<String, dynamic>.from(e)))
              .toList()
          : state.extraUsers;

      state = state.copyWith(adminPinHash: nextHash, extraUsers: cloudUsers);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _cloudSub?.cancel();
    super.dispose();
  }

  static AuthSessionState _initialState() {
    final unlocked = readSessionStorage(kPinSessionStorageKey) == 'true';
    final role = readSessionStorage(_kSessionRoleKey) ?? 'admin';
    final name = readSessionStorage(_kSessionUserNameKey) ?? 'Admin';
    return AuthSessionState(
      isUnlocked: unlocked,
      role: role,
      userName: name,
      adminPinHash: hashPinValue(kSecurityPin, salt: 'ugine_default_v2'),
      extraUsers: const [],
    );
  }

  Future<void> _loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var adminPinHash = state.adminPinHash;

      final savedHash = prefs.getString(_kCustomPinPrefsKey);
      if (savedHash != null && savedHash.startsWith('sha256:')) {
        adminPinHash = savedHash;
      } else {
        // Migrate legacy plaintext PIN to salted SHA-256
        final legacyPin = prefs.getString(_kLegacyPinPrefsKey);
        if (legacyPin != null && RegExp(r'^\d{4}$').hasMatch(legacyPin)) {
          adminPinHash = hashPinValue(legacyPin);
          await prefs.setString(_kCustomPinPrefsKey, adminPinHash);
          await prefs.remove(_kLegacyPinPrefsKey);
        }
      }

      var users = <AppUserAccount>[];
      final rawUsers = prefs.getString(_kUsersPrefsKey) ??
          prefs.getString(_kLegacyUsersPrefsKey);
      if (rawUsers != null) {
        final decoded = jsonDecode(rawUsers) as List;
        users = decoded
            .whereType<Map>()
            .map((e) => AppUserAccount.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      }
      state = state.copyWith(adminPinHash: adminPinHash, extraUsers: users);
    } catch (_) {}
    _listenCloud();
  }

  /// Verifies PIN with salted SHA-256 + 5-attempt rate-limiting lockout.
  /// Returns null on success, or an error message on failure.
  String? verifyPinWithFeedback(String enteredPin) {
    if (state.isLockedOut) {
      return 'Too many failed attempts. Try again in ${state.lockoutSecondsRemaining}s.';
    }

    if (verifyPinAgainstStored(enteredPin, state.adminPinHash)) {
      _unlockSession(role: 'admin', userName: 'Admin');
      return null;
    }

    for (final user in state.extraUsers) {
      if (user.matchesPin(enteredPin)) {
        _unlockSession(role: user.role, userName: user.name);
        return null;
      }
    }

    final nextFails = state.failedAttempts + 1;
    if (nextFails >= 5) {
      final until = DateTime.now().add(const Duration(seconds: 30));
      state = state.copyWith(failedAttempts: 0, lockedUntil: until);
      return 'Too many wrong attempts. Locked for 30 seconds.';
    }

    state = state.copyWith(failedAttempts: nextFails);
    final remaining = 5 - nextFails;
    return 'Incorrect PIN ($remaining attempt${remaining == 1 ? '' : 's'} left).';
  }

  /// Backwards-compatible bool wrapper
  bool verifyPin(String enteredPin) => verifyPinWithFeedback(enteredPin) == null;

  void _unlockSession({required String role, required String userName}) {
    writeSessionStorage(kPinSessionStorageKey, 'true');
    writeSessionStorage(_kSessionRoleKey, role);
    writeSessionStorage(_kSessionUserNameKey, userName);
    state = state.copyWith(
      isUnlocked: true,
      role: role,
      userName: userName,
      failedAttempts: 0,
      clearLockout: true,
    );
  }

  /// Called after device biometric (Fingerprint / FaceID) verification succeeds.
  void unlockViaBiometric() {
    _unlockSession(role: 'admin', userName: 'Admin');
  }

  /// Called after Firebase Auth Google / Phone OTP verification in Forgot PIN flow.
  Future<String?> resetAdminPinAfterRecovery(String newPin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(newPin)) {
      return 'New PIN must be exactly 4 digits (0-9).';
    }
    final newHash = hashPinValue(newPin);
    state = state.copyWith(
      adminPinHash: newHash,
      failedAttempts: 0,
      clearLockout: true,
    );
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCustomPinPrefsKey, newHash);
    _unlockSession(role: 'admin', userName: 'Admin');
    return null;
  }

  Future<String?> changePin({
    required String currentPin,
    required String newPin,
    required String confirmPin,
  }) async {
    if (!verifyPinAgainstStored(currentPin, state.adminPinHash)) {
      return 'Current PIN is incorrect.';
    }
    if (!RegExp(r'^\d{4}$').hasMatch(newPin)) {
      return 'New PIN must be exactly 4 digits (0-9).';
    }
    if (newPin != confirmPin) {
      return 'New PIN and Confirm PIN do not match.';
    }
    if (state.extraUsers.any((u) => u.matchesPin(newPin))) {
      return 'This PIN is already assigned to another user.';
    }
    final newHash = hashPinValue(newPin);
    state = state.copyWith(adminPinHash: newHash);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCustomPinPrefsKey, newHash);
    return null;
  }

  Future<String?> addUser({
    required String name,
    required String pin,
    required String role, // 'viewer' | 'admin'
  }) async {
    final cleanName = name.trim();
    final cleanPin = pin.trim();
    if (cleanName.isEmpty) return 'User name is required.';
    if (!RegExp(r'^\d{4}$').hasMatch(cleanPin)) {
      return 'User PIN must be exactly 4 digits.';
    }
    if (verifyPinAgainstStored(cleanPin, state.adminPinHash) ||
        state.extraUsers.any((u) => u.matchesPin(cleanPin))) {
      return 'That 4-digit PIN is already in use. Choose a different PIN.';
    }

    final newUser = AppUserAccount(
      id: 'usr-${DateTime.now().millisecondsSinceEpoch}',
      name: cleanName,
      pinHash: hashPinValue(cleanPin),
      role: role == 'admin' ? 'admin' : 'viewer',
    );
    final next = [...state.extraUsers, newUser];
    state = state.copyWith(extraUsers: next);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kUsersPrefsKey,
      jsonEncode(next.map((e) => e.toMap()).toList()),
    );
    return null;
  }

  Future<void> deleteUser(String id) async {
    final next = state.extraUsers.where((u) => u.id != id).toList();
    state = state.copyWith(extraUsers: next);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kUsersPrefsKey,
      jsonEncode(next.map((e) => e.toMap()).toList()),
    );
  }

  void lock() {
    removeSessionStorage(kPinSessionStorageKey);
    removeSessionStorage(_kSessionRoleKey);
    removeSessionStorage(_kSessionUserNameKey);
    state = state.copyWith(isUnlocked: false);
  }
}

final pinAuthProvider =
    StateNotifierProvider<PinAuthNotifier, AuthSessionState>(
  (ref) => PinAuthNotifier(),
);
