import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_colors.dart';
import '../providers/auth_pin_provider.dart';

class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({super.key});

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen>
    with TickerProviderStateMixin {
  String _pin = '';
  bool _showPin = false;
  String? _errorMessage;
  String? _pressedKey;
  Timer? _lockoutTimer;

  final FocusNode _keyboardFocus = FocusNode();
  late final AnimationController _shakeCtrl;
  late final AnimationController _floatCtrl;
  late final AnimationController _entranceCtrl;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat(reverse: true);
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keyboardFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _keyboardFocus.dispose();
    _shakeCtrl.dispose();
    _floatCtrl.dispose();
    _entranceCtrl.dispose();
    super.dispose();
  }

  void _startLockoutTicker() {
    _lockoutTimer?.cancel();
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final auth = ref.read(pinAuthProvider);
      if (!auth.isLockedOut) {
        t.cancel();
        setState(() => _errorMessage = null);
      } else {
        setState(() {
          _errorMessage =
              'Too many wrong attempts. Locked for ${auth.lockoutSecondsRemaining}s.';
        });
      }
    });
  }

  void _flashKey(String keyId) {
    setState(() => _pressedKey = keyId);
    Future<void>.delayed(const Duration(milliseconds: 140), () {
      if (mounted && _pressedKey == keyId) {
        setState(() => _pressedKey = null);
      }
    });
  }

  void _onDigit(String digit) {
    final auth = ref.read(pinAuthProvider);
    if (auth.isLockedOut) {
      _startLockoutTicker();
      return;
    }
    _flashKey(digit);
    if (_pin.length >= 4) return;
    HapticFeedback.lightImpact();
    setState(() {
      _pin += digit;
      _errorMessage = null;
    });
    if (_pin.length == 4) {
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (mounted && _pin.length == 4) {
          _onUnlock();
        }
      });
    }
  }

  void _onBackspace() {
    _flashKey('back');
    if (_pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _errorMessage = null;
    });
  }

  void _onClear() {
    _flashKey('clear');
    HapticFeedback.selectionClick();
    setState(() {
      _pin = '';
      _errorMessage = null;
    });
  }

  void _onUnlock() {
    _flashKey('unlock');
    if (_pin.length < 4) {
      setState(() => _errorMessage = 'Please enter all 4 PIN digits.');
      _shakeCtrl.forward(from: 0);
      return;
    }

    final err = ref.read(pinAuthProvider.notifier).verifyPinWithFeedback(_pin);
    if (err != null) {
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = err;
        _pin = '';
      });
      _shakeCtrl.forward(from: 0);
      if (ref.read(pinAuthProvider).isLockedOut) {
        _startLockoutTicker();
      }
    }
  }

  Future<void> _openForgotPinDialog() async {
    _flashKey('forgot');
    await showDialog<void>(
      context: context,
      builder: (_) => const _ForgotPinRecoveryDialog(),
    );
    if (mounted) _keyboardFocus.requestFocus();
  }

  String? _digitFromKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      return '0';
    }
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
      return '1';
    }
    if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) {
      return '2';
    }
    if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) {
      return '3';
    }
    if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) {
      return '4';
    }
    if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) {
      return '5';
    }
    if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) {
      return '6';
    }
    if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7) {
      return '7';
    }
    if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8) {
      return '8';
    }
    if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) {
      return '9';
    }
    final ch = event.character;
    if (ch != null && RegExp(r'^[0-9]$').hasMatch(ch)) {
      return ch;
    }
    final label = key.keyLabel;
    if (RegExp(r'^[0-9]$').hasMatch(label)) {
      return label;
    }
    return null;
  }

  void _handlePhysicalKey(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final digit = _digitFromKeyEvent(event);
    if (digit != null) {
      _onDigit(digit);
      return;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _onBackspace();
    } else if (key == LogicalKeyboardKey.escape) {
      _onClear();
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _onUnlock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // Responsive 3:4 card sizing so entire 3D character + keypad + Unlock + Forgot PIN fits cleanly
    final maxH = (screen.height - 76).clamp(420.0, 740.0);
    final maxW = (screen.width - 24).clamp(290.0, 520.0);
    final aspect = 1086 / 1448; // Exact 0.75 aspect ratio of LOGIN PIC.png
    double imgH = maxH;
    double imgW = imgH * aspect;
    if (imgW > maxW) {
      imgW = maxW;
      imgH = imgW / aspect;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFCBB1F8),
      body: KeyboardListener(
        focusNode: _keyboardFocus,
        autofocus: true,
        onKeyEvent: _handlePhysicalKey,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFD6BEFA),
                Color(0xFFC8A8F8),
                Color(0xFFDEC9FC),
              ],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Error pill above card
                    if (_errorMessage != null)
                      Container(
                        constraints: BoxConstraints(maxWidth: imgW),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFFCA5A5),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.circleAlert,
                              size: 16,
                              color: AppColors.dangerRose,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _errorMessage!,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.dangerRose,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Main 3D Interactive Scene (LOGIN PIC.png + aligned live hitboxes)
                    FadeTransition(
                      opacity: CurvedAnimation(
                        parent: _entranceCtrl,
                        curve: Curves.easeOut,
                      ),
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.95, end: 1.0).animate(
                          CurvedAnimation(
                            parent: _entranceCtrl,
                            curve: Curves.easeOutBack,
                          ),
                        ),
                        child: AnimatedBuilder(
                          animation: Listenable.merge([_shakeCtrl, _floatCtrl]),
                          builder: (_, child) {
                            final shakeX = sin(_shakeCtrl.value * pi * 6) *
                                10 *
                                (1 - _shakeCtrl.value);
                            final floatY = sin(_floatCtrl.value * pi) * 4.0;
                            return Transform.translate(
                              offset: Offset(shakeX, -floatY),
                              child: child,
                            );
                          },
                          child: Container(
                            width: imgW,
                            height: imgH,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF4C1D95)
                                      .withValues(alpha: 0.22),
                                  blurRadius: 34,
                                  offset: const Offset(0, 16),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                // 1. Original 3D Artwork (preserved completely)
                                Positioned.fill(
                                  child: Image.asset(
                                    'assets/images/login_pic.png',
                                    fit: BoxFit.fill,
                                  ),
                                ),

                                // 2. Live 4 PIN Dot Wells (covers static dots cleanly)
                                _buildPinDotsOverlay(imgW, imgH),

                                // 3. Show/Hide PIN & Clear mini pills beside dots
                                Positioned(
                                  right: imgW * 0.195,
                                  top: imgH * 0.468,
                                  child: Tooltip(
                                    message: _showPin ? 'Hide PIN' : 'Show PIN',
                                    child: InkWell(
                                      onTap: () => setState(
                                          () => _showPin = !_showPin),
                                      borderRadius: BorderRadius.circular(14),
                                      child: Container(
                                        padding: const EdgeInsets.all(5),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFAF3EA)
                                              .withValues(alpha: 0.9),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          _showPin
                                              ? LucideIcons.eyeOff
                                              : LucideIcons.eye,
                                          size: (imgW * 0.036).clamp(12, 17),
                                          color: const Color(0xFF6D5FA8),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (_pin.isNotEmpty)
                                  Positioned(
                                    left: imgW * 0.195,
                                    top: imgH * 0.468,
                                    child: Tooltip(
                                      message: 'Clear PIN',
                                      child: InkWell(
                                        onTap: _onClear,
                                        borderRadius: BorderRadius.circular(14),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFEE2E2),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            'CLR',
                                            style: GoogleFonts.jetBrainsMono(
                                              fontSize:
                                                  (imgW * 0.024).clamp(8.5, 11),
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.dangerRose,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                // 4. Interactive 3x4 Keypad Hitboxes (1-9, Fingerprint, 0, Backspace)
                                ..._buildKeypadHitboxes(imgW, imgH),

                                // 5. Interactive Unlock Button Hitbox
                                Positioned(
                                  left: imgW * 0.255,
                                  top: imgH * 0.812,
                                  width: imgW * 0.495,
                                  height: imgH * 0.074,
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(30),
                                      onTap: _pin.length == 4 ? _onUnlock : null,
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 140),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(30),
                                          color: _pressedKey == 'unlock'
                                              ? Colors.white
                                                  .withValues(alpha: 0.25)
                                              : (_pin.length < 4
                                                  ? const Color(0xFFFAF3EA)
                                                      .withValues(alpha: 0.35)
                                                  : Colors.transparent),
                                          border: _pin.length == 4
                                              ? Border.all(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.65),
                                                  width: 1.8,
                                                )
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                                // 6. Interactive Forgot PIN? Hitbox
                                Positioned(
                                  left: imgW * 0.34,
                                  top: imgH * 0.892,
                                  width: imgW * 0.32,
                                  height: imgH * 0.052,
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: _openForgotPinDialog,
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPinDotsOverlay(double w, double h) {
    // 4 circular wells aligned exactly over the 4 circles in LOGIN PIC.png
    const centersX = [0.369, 0.461, 0.554, 0.647];
    final wellSize = w * 0.082;
    final topY = h * 0.463;

    return Stack(
      children: List.generate(4, (i) {
        final filled = i < _pin.length;
        return Positioned(
          left: w * centersX[i] - wellSize / 2,
          top: topY,
          width: wellSize,
          height: wellSize,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFAF3EA),
              border: Border.all(
                color: filled
                    ? const Color(0xFF6D5FA8)
                    : const Color(0xFFE5DACB),
                width: filled ? 1.8 : 1.2,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: filled
                ? (_showPin
                    ? Text(
                        _pin[i],
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: (wellSize * 0.52).clamp(12, 22),
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF3E3B78),
                        ),
                      )
                    : Container(
                        width: wellSize * 0.38,
                        height: wellSize * 0.38,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF3E3B78),
                        ),
                      ))
                : const SizedBox.shrink(),
          ),
        );
      }),
    );
  }

  List<Widget> _buildKeypadHitboxes(double w, double h) {
    const colLefts = [0.275, 0.435, 0.595];
    const rowTops = [0.540, 0.606, 0.672, 0.738];
    const cellW = 0.142;
    const cellH = 0.060;

    final keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['clear', '0', 'back'],
    ];

    final widgets = <Widget>[];
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 3; c++) {
        final keyId = keys[r][c];
        final isPressed = _pressedKey == keyId;
        final isClear = keyId == 'clear';
        widgets.add(
          Positioned(
            left: w * colLefts[c],
            top: h * rowTops[r],
            width: w * cellW,
            height: h * cellH,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(26),
                splashColor: const Color(0xFF7C3AED).withValues(alpha: 0.22),
                highlightColor:
                    const Color(0xFF7C3AED).withValues(alpha: 0.14),
                onTap: () {
                  _keyboardFocus.requestFocus();
                  if (isClear) {
                    _onClear();
                  } else if (keyId == 'back') {
                    _onBackspace();
                  } else {
                    _onDigit(keyId);
                  }
                },
                onLongPress: keyId == 'back' ? _onClear : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    color: isClear
                        ? (isPressed
                            ? const Color(0xFFEDE4F8)
                            : const Color(0xFFFCF7F0))
                        : (isPressed
                            ? const Color(0xFF7C3AED).withValues(alpha: 0.16)
                            : Colors.transparent),
                    border: isClear
                        ? Border.all(
                            color: const Color(0xFFE7DDD0),
                            width: 1.0,
                          )
                        : null,
                    boxShadow: isClear
                        ? const [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: isClear
                      ? Text(
                          'Clear',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: (w * 0.036).clamp(11, 16),
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF3E3B78),
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ),
        );
      }
    }
    return widgets;
  }
}

/// Forgot PIN Recovery Dialog supporting Google Sign-In & Mobile Phone OTP via Firebase Auth.
class _ForgotPinRecoveryDialog extends ConsumerStatefulWidget {
  const _ForgotPinRecoveryDialog();

  @override
  ConsumerState<_ForgotPinRecoveryDialog> createState() =>
      _ForgotPinRecoveryDialogState();
}

class _ForgotPinRecoveryDialogState
    extends ConsumerState<_ForgotPinRecoveryDialog> {
  int _tab = 0; // 0 = Google Sign-In, 1 = Mobile OTP
  bool _verified = false;
  bool _busy = false;
  String? _statusMsg;
  String? _errorMsg;
  String _verifiedIdentity = '';

  final _phoneCtrl = TextEditingController(text: '+966');
  final _otpCtrl = TextEditingController();
  final _newPinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();

  ConfirmationResult? _webConfirmation;
  String? _mobileVerificationId;
  bool _otpSent = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _newPinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      final provider = GoogleAuthProvider();
      UserCredential cred;
      if (kIsWeb) {
        cred = await FirebaseAuth.instance.signInWithPopup(provider);
      } else {
        cred = await FirebaseAuth.instance.signInWithProvider(provider);
      }
      if (!mounted) return;
      setState(() {
        _verified = true;
        _verifiedIdentity = cred.user?.email ?? 'Google Account';
        _statusMsg = 'Verified as $_verifiedIdentity. Set your new 4-digit PIN.';
      });
    } on FirebaseAuthException catch (e) {
      setState(() {
        _errorMsg = e.code == 'operation-not-allowed'
            ? 'Enable Google Sign-In in Firebase Console → Authentication → Sign-in method.'
            : (e.message ?? 'Google sign-in failed (${e.code}).');
      });
    } catch (e) {
      setState(() => _errorMsg = 'Google sign-in failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendPhoneOtp() async {
    final phone = _phoneCtrl.text.trim();
    if (!phone.startsWith('+') || phone.length < 9) {
      setState(() => _errorMsg = 'Enter a valid number with country code (e.g. +9665XXXXXXXX).');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    try {
      if (kIsWeb) {
        _webConfirmation =
            await FirebaseAuth.instance.signInWithPhoneNumber(phone);
        if (!mounted) return;
        setState(() {
          _otpSent = true;
          _statusMsg = 'OTP sent to $phone. Enter the 6-digit code below.';
        });
      } else {
        await FirebaseAuth.instance.verifyPhoneNumber(
          phoneNumber: phone,
          verificationCompleted: (PhoneAuthCredential credential) async {
            await FirebaseAuth.instance.signInWithCredential(credential);
            if (!mounted) return;
            setState(() {
              _verified = true;
              _verifiedIdentity = phone;
              _statusMsg = 'Phone verified automatically! Set your new PIN.';
            });
          },
          verificationFailed: (FirebaseAuthException e) {
            if (!mounted) return;
            setState(() => _errorMsg = e.message ?? 'Phone verification failed.');
          },
          codeSent: (String verId, int? resendToken) {
            if (!mounted) return;
            setState(() {
              _mobileVerificationId = verId;
              _otpSent = true;
              _statusMsg = 'OTP sent to $phone. Enter the 6-digit code below.';
            });
          },
          codeAutoRetrievalTimeout: (_) {},
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() {
        _errorMsg = e.code == 'operation-not-allowed'
            ? 'Enable Phone Auth in Firebase Console → Authentication → Sign-in method.'
            : (e.message ?? 'Failed to send OTP (${e.code}).');
      });
    } catch (e) {
      setState(() => _errorMsg = 'OTP request failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyPhoneOtp() async {
    final code = _otpCtrl.text.trim();
    if (code.length < 6) {
      setState(() => _errorMsg = 'Enter the 6-digit SMS code.');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      if (kIsWeb && _webConfirmation != null) {
        await _webConfirmation!.confirm(code);
      } else if (_mobileVerificationId != null) {
        final cred = PhoneAuthProvider.credential(
          verificationId: _mobileVerificationId!,
          smsCode: code,
        );
        await FirebaseAuth.instance.signInWithCredential(cred);
      }
      if (!mounted) return;
      setState(() {
        _verified = true;
        _verifiedIdentity = _phoneCtrl.text.trim();
        _statusMsg = 'Mobile verified! Set your new 4-digit PIN below.';
      });
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMsg = e.message ?? 'Invalid OTP code.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveNewPin() async {
    final p1 = _newPinCtrl.text.trim();
    final p2 = _confirmPinCtrl.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(p1)) {
      setState(() => _errorMsg = 'PIN must be exactly 4 digits.');
      return;
    }
    if (p1 != p2) {
      setState(() => _errorMsg = 'PINs do not match.');
      return;
    }
    setState(() => _busy = true);
    final err =
        await ref.read(pinAuthProvider.notifier).resetAdminPinAfterRecovery(p1);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _errorMsg = err);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const Icon(LucideIcons.keyRound, color: Color(0xFF6D28D9), size: 22),
          const SizedBox(width: 8),
          Text(
            _verified ? 'Set New 4-Digit PIN' : 'Recover Forgotten PIN',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_verified) ...[
                Text(
                  'Verify your identity using Google Sign-In or Mobile Number OTP to securely reset your PIN.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      icon: Icon(LucideIcons.mail, size: 15),
                      label: Text('Google'),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: Icon(LucideIcons.smartphone, size: 15),
                      label: Text('Mobile OTP'),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() {
                    _tab = s.first;
                    _errorMsg = null;
                  }),
                ),
                const SizedBox(height: 14),
                if (_tab == 0)
                  FilledButton.icon(
                    onPressed: _busy ? null : _signInWithGoogle,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF6D28D9),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(LucideIcons.logIn, size: 17),
                    label: Text(
                      _busy ? 'Signing in...' : 'Continue with Google',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                    ),
                  )
                else ...[
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Mobile Number (with country code)',
                      hintText: '+9665XXXXXXXX',
                      prefixIcon: const Icon(LucideIcons.phone, size: 17),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (!_otpSent)
                    FilledButton(
                      onPressed: _busy ? null : _sendPhoneOtp,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF6D28D9),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: Text(_busy ? 'Sending OTP...' : 'Send SMS Code'),
                    )
                  else ...[
                    TextField(
                      controller: _otpCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: InputDecoration(
                        labelText: '6-Digit SMS Code',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : _verifyPhoneOtp,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accentEmerald,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(_busy ? 'Verifying...' : 'Verify Code'),
                    ),
                  ],
                ],
              ] else ...[
                TextField(
                  controller: _newPinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'New 4-Digit PIN',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _confirmPinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Confirm New 4-Digit PIN',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: _busy ? null : _saveNewPin,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accentEmerald,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: Text(
                    _busy ? 'Saving...' : 'Reset PIN & Unlock',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              if (_statusMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMsg!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accentEmerald,
                  ),
                ),
              ],
              if (_errorMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMsg!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.dangerRose,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
