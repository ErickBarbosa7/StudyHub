import '../settings/settings_sheet.dart';
import '../../data/services/auth_service.dart';
import '../widgets/my_rooms_section.dart';
import '../widgets/account_button.dart';
import '../../logic/auth_provider.dart';
import '../../core/join_link.dart';
import "../widgets/custom_snackbar.dart";
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../data/models/user_model.dart';
import '../../logic/onboarding_provider.dart';
import '../../logic/pomodoro_provider.dart';
import '../../logic/room_provider.dart';
import '../../logic/task_provider.dart';
import '../../data/services/sound_service.dart';
import '../widgets/connection_banner.dart';
import '../room/room_workspace.dart';
import '../widgets/landing_hero.dart';
import '../widgets/mascot/onboarding_tour.dart';
import '../widgets/pomodoro_finished_overlay.dart';
import '../widgets/qr_scanner.dart';
import '../widgets/theme_toggle.dart';

enum _FormMode { create, join }

class CreateRoomScreen extends ConsumerStatefulWidget {
  const CreateRoomScreen({super.key, this.landing = false});

  /// Como pantalla de inicio en laptop: presentación a la izquierda y el
  /// formulario (crear / unirse) a la derecha, sin paso intermedio.
  final bool landing;

  static const String routeName = '/create-room';

  @override
  ConsumerState<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends ConsumerState<CreateRoomScreen> {
  _FormMode _mode = _FormMode.create;

  /// Paleta del tema activo, para los métodos auxiliares que no reciben contexto.
  AppColors get c => context.colors;

  final _roomNameController = TextEditingController();
  final _roomCodeController = TextEditingController();
  final _userNameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  static const int _codeLength = 6;

  // --- LÍMITES DE CARACTERES PARA PRODUCCIÓN ---
  static const int _maxUserNameLength = 15;
  static const int _maxRoomNameLength = 20;

  late final List<TextEditingController> _codeControllers;
  late final List<FocusNode> _codeFocusNodes;
  bool _showCodeError = false;

  @override
  void initState() {
    super.initState();
    _codeControllers = List.generate(
      _codeLength,
      (_) => TextEditingController(),
    );
    _codeFocusNodes = List.generate(_codeLength, (_) => FocusNode());

    // Con cuenta, el nombre ya se conoce: se rellena (se puede cambiar). Se
    // espera a que la sesión guardada termine de cargar.
    AuthService.instance.load().then((_) {
      final account = AuthService.instance.user.value;
      if (mounted &&
          account != null &&
          account.isAccount &&
          account.displayName != null &&
          _userNameController.text.isEmpty) {
        _userNameController.text = account.displayName!;
      }
    });

    // Entró desde un enlace/QR de invitación: directo a "Unirse" con el código.
    final invited = codeFromCurrentUrl();
    if (invited != null) {
      _mode = _FormMode.join;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fillCode(invited);
      });
    }
  }

  @override
  void dispose() {
    _roomNameController.dispose();
    _roomCodeController.dispose();
    _userNameController.dispose();
    for (final c in _codeControllers) {
      c.dispose();
    }
    for (final n in _codeFocusNodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _syncCodeController() {
    _roomCodeController.text = _codeControllers
        .map((c) => c.text)
        .join()
        .toUpperCase();
  }

  void _fillCode(String code) {
    final upper = code.toUpperCase();
    for (int i = 0; i < _codeLength; i++) {
      _codeControllers[i].text = i < upper.length ? upper[i] : '';
    }
    _syncCodeController();
    if (upper.length >= _codeLength) {
      _codeFocusNodes[_codeLength - 1].requestFocus();
    } else if (upper.isNotEmpty) {
      _codeFocusNodes[upper.length.clamp(0, _codeLength - 1)].requestFocus();
    }
    setState(() => _showCodeError = false);
  }

  void _clearCode() {
    for (final c in _codeControllers) {
      c.clear();
    }
    _syncCodeController();
  }

  void _onCodeChanged(int index, String value) {
    if (value.length > 1) {
      _fillCode(value);
      return;
    }

    final char = _codeControllers[index].text.toUpperCase();
    if (_codeControllers[index].text != char && char.isNotEmpty) {
      _codeControllers[index].text = char;
      _codeControllers[index].selection = TextSelection.fromPosition(
        TextPosition(offset: char.length),
      );
    }

    _syncCodeController();

    if (char.isNotEmpty && index < _codeLength - 1) {
      _codeFocusNodes[index + 1].requestFocus();
    }

    setState(() => _showCodeError = false);
  }

  void _onCodeKeyEvent(int index, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace) {
      if (_codeControllers[index].text.isEmpty && index > 0) {
        _codeControllers[index - 1].clear();
        _codeFocusNodes[index - 1].requestFocus();
        _syncCodeController();
      }
      return;
    }

    final isPaste =
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyV &&
        (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed);
    if (isPaste) {
      _handleCodePaste();
    }
  }

  Future<void> _handleCodePaste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim().toUpperCase() ?? '';
      final alphanumeric = text.replaceAll(RegExp(r'[^A-Z0-9]'), '');
      if (alphanumeric.length == _codeLength) {
        _fillCode(alphanumeric);
      }
    } catch (_) {}
  }

  /// Entra a una sala de "Mis salas" con el nombre escrito o el de la cuenta.
  Future<void> _joinSaved(String roomCode) async {
    final account = ref.read(authProvider);
    final typed = _userNameController.text.trim();
    final userName = typed.isNotEmpty ? typed : (account?.displayName ?? '');
    if (userName.isEmpty) {
      _formKey.currentState?.validate();
      return;
    }
    final joined = await ref
        .read(roomProvider.notifier)
        .joinRoomByCode(roomCode: roomCode, userName: userName);
    if (!mounted || joined) return;
    final error = ref.read(roomProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error ?? 'No se pudo entrar a la sala.')),
    );
    ref.read(roomProvider.notifier).clearError();
  }

  Future<void> _submit() async {
    if (_mode == _FormMode.join) {
      final code = _codeControllers.map((c) => c.text).join();
      if (code.length < _codeLength) {
        setState(() => _showCodeError = true);
        return;
      }
    }

    if (!_formKey.currentState!.validate()) return;

    final userName = _userNameController.text.trim();
    final bool created;

    if (_mode == _FormMode.create) {
      final roomName = _roomNameController.text.trim();
      created = await ref
          .read(roomProvider.notifier)
          .createAndJoinRoom(roomName: roomName, userName: userName);
    } else {
      final roomCode = _roomCodeController.text.trim();
      created = await ref
          .read(roomProvider.notifier)
          .joinRoomByCode(roomCode: roomCode, userName: userName);
    }

    if (!mounted) return;

    if (!created) {
      final error = ref.read(roomProvider).error;
      final isNotFound =
          error != null && error.toLowerCase().contains('código no válido');
      if (isNotFound) {
        _showNotFoundSheet();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error ??
                  (_mode == _FormMode.create
                      ? 'No se pudo crear la sala. Intenta de nuevo.'
                      : 'Código no válido. Verifica que esté bien escrito e intenta de nuevo.'),
            ),
          ),
        );
      }
      ref.read(roomProvider.notifier).clearError();
    }
  }

  void _showNotFoundSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: c.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Lottie.asset('assets/Lottie/404.json', height: 180, repeat: true),
            const SizedBox(height: 20),
            Text(
              'Código no válido',
              style: TextStyle(
                fontSize: AppType.sizeTitle,
                fontWeight: AppType.weightSemiBold,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'No se encontró una sala con ese código. Verifica que esté bien escrito e intenta de nuevo.',
              textAlign: TextAlign.center,
              style: AppType.secondaryItalic(context: context,
                size: AppType.sizeBodyMedium,
                color: c.muted,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Reintentar'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showKickDialog(User user) {
    showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: c.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          '¿Expulsar a ${user.name}?',
          style: TextStyle(
            color: c.ink,
            fontWeight: AppType.weightSemiBold,
          ),
        ),
        content: Text(
          '${user.name} será removido de la sala. Podrá volver a unirse con el mismo código.',
          style: AppType.secondaryItalic(context: context, color: c.ink),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(foregroundColor: c.muted),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: c.error),
            child: const Text(
              'Expulsar',
              style: TextStyle(fontWeight: AppType.weightSemiBold),
            ),
          ),
        ],
      ),
    ).then((confirmed) {
      if (confirmed == true) {
        ref.read(roomProvider.notifier).kickUser(user.id);
      }
    });
  }

  void _leaveRoom() {
    showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: c.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          '¿Salir de la sala?',
          style: TextStyle(
            color: c.ink,
            fontWeight: AppType.weightSemiBold,
          ),
        ),
        content: Text(
          'Puedes volver a entrar con el código. Pero ojo: si eres el último en irte, la sala desaparecerá.',
          style: AppType.secondaryItalic(context: context, color: c.ink),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(foregroundColor: c.muted),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: c.error),
            child: const Text(
              'Salir',
              style: TextStyle(fontWeight: AppType.weightSemiBold),
            ),
          ),
        ],
      ),
    ).then((confirmed) {
      if (confirmed == true) {
        ref.read(roomProvider.notifier).leaveRoom();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final roomState = ref.watch(roomProvider);
    final bool inRoom = roomState.room != null;
    final bool showLanding = widget.landing && !inRoom;

    ref.listen<RoomState>(roomProvider, (previous, next) {
      // Sesión terminada por conexión perdida: volver al inicio.
      if (next.sessionEnded && !(previous?.sessionEnded ?? false)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                next.error ??
                    'Se perdió la conexión. Tu sesión se cerró.',
              ),
            ),
          );
          Navigator.of(context).popUntil((route) => route.isFirst);
          ref.read(roomProvider.notifier).clearSessionEnded();
        });
        return;
      }

      if (next.error != null &&
          next.error != previous?.error &&
          !next.isCreating) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final isNotFound = next.error!.toLowerCase().contains(
            'código no válido',
          );
          if (isNotFound) {
            _showNotFoundSheet();
          } else {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(next.error!)));
          }
          ref.read(roomProvider.notifier).clearError();
        });
      }
    });

    ref.listen<TaskState>(taskProvider, (previous, next) {
      if (next.newTaskCount > 0 &&
          next.newTaskCount != previous?.newTaskCount) {
        ref.read(soundProvider.notifier).playTaskNotificationSound();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final creatorName = next.lastAddedTaskCreatorName;
          final titlePrefix = creatorName != null ? '$creatorName agregó una tarea:' : 'Nueva tarea:';
          showCustomNotification(
            context,
            title: '$titlePrefix ${next.lastAddedTaskTitle ?? 'Agregada'}',
            icon: AppIcons.listPlus,
            iconColor: c.study,
          );
          ref.read(taskProvider.notifier).consumeNewTask();
        });
      }
    });

    ref.listen<PomodoroState>(pomodoroProvider, (previous, next) {
      // También avisa si la flecha cambió de fase con el reloj corriendo.
      final phaseChangedWhileRunning =
          next.isRunning && previous != null && previous.mode != next.mode;
      if ((next.isRunning && !(previous?.isRunning ?? false)) ||
          phaseChangedWhileRunning) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          showCustomNotification(
            context,
            title: next.isBreak
                ? 'Descanso iniciado. ¡Relájate!'
                : 'Pomodoro iniciado. ¡A concentrarse!',
            icon: next.isBreak ? AppIcons.coffee : AppIcons.timer,
            iconColor: next.isBreak ? c.rest : c.study,
          );
        });
      }
    });

    return PopScope(
      canPop: !inRoom,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !inRoom) return;
        _leaveRoom();
      },
      child: Scaffold(
        backgroundColor: inRoom || showLanding ? c.bg : c.bg,
        appBar: inRoom || showLanding
            ? null
            : AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: IconThemeData(color: c.ink),
          title: const Text(''),
          actions: [
            const AccountButton(showLabel: false),
            const SizedBox(width: 8),
            const SettingsButton(),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () => showOnboardingTour(
                context,
                ref.read(onboardingProvider.notifier),
              ),
              icon: const Icon(AppIcons.circleHelp, size: 20),
              label: const Text('¿Cómo funciona?'),
              style: TextButton.styleFrom(
                foregroundColor: c.helpFg,
                backgroundColor: c.helpSoft,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
            const ThemeToggleIconButton(),
            const SizedBox(width: 16),
          ],
        ),
        body: SafeArea(
          top: inRoom || showLanding,
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  const ConnectionBanner(),
                  Expanded(
                    child: inRoom
                        ? _buildWorkspace(roomState)
                        : showLanding
                        ? _buildLanding(roomState)
                        : _buildCreateForm(roomState),
                  ),
                ],
              ),
              if (inRoom && ref.watch(pomodoroProvider).isFinished)
                PomodoroFinishedOverlay(
                  finishedMode: ref.watch(pomodoroProvider).finishedMode,
                  onDismiss: () =>
                      ref.read(pomodoroProvider.notifier).dismissFinished(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Inicio en pantallas anchas: presentación a la izquierda y, a la derecha,
  /// el formulario a la vista (sin pulsar "Crear o unirse" primero).
  Widget _buildLanding(RoomState roomState) {
    return Row(
      children: [
        const Expanded(flex: 11, child: LandingHero()),
        Expanded(
          flex: 9,
          child: Container(
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(left: BorderSide(color: c.line)),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: roomState.isRestoring
                      ? const _RestoringView()
                      : _buildCreateForm(roomState, embedded: true),
                ),
                Positioned(
                  top: 16,
                  right: 16,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AccountButton(),
                      const SizedBox(width: 8),
                      const SettingsButton(),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: () => showOnboardingTour(
                          context,
                          ref.read(onboardingProvider.notifier),
                        ),
                        icon: const Icon(AppIcons.circleHelp, size: 20),
                        label: const Text('¿Cómo funciona?'),
                        style: TextButton.styleFrom(
                          foregroundColor: c.muted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const ThemeToggleIconButton(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _formShell({required bool embedded, required Widget child}) {
    if (embedded) return child;
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(24),
      ),
      child: child,
    );
  }

  Widget _buildCreateForm(RoomState roomState, {bool embedded = false}) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (embedded) ...[
                Text(
                  'Empieza ahora',
                  style: TextStyle(
                    color: c.ink,
                    fontSize: 28,
                    fontWeight: AppType.weightBold,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Crea una sala nueva o entra a una con su código.',
                  style: TextStyle(
                    color: c.muted,
                    fontSize: AppType.sizeBodyMedium,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 28),
              ] else ...[
                Text(
                  'StudyHub',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: c.ink,
                    fontWeight: AppType.weightBold,
                    fontSize: AppType.sizeHero,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Crea tu sala y coordina a tu equipo en tiempo real.',
                  textAlign: TextAlign.center,
                  style: AppType.secondaryItalic(context: context),
                ),
                const SizedBox(height: 48),
              ],

              _formShell(
                embedded: embedded,
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildModeToggle(),
                      const SizedBox(height: 8),
                      _buildModeHelpText(),
                      const SizedBox(height: 20),

                      // --- CAMPO: NOMBRE DE USUARIO ---
                      _buildOrganicTextField(
                        controller: _userNameController,
                        label: 'Tu nombre',
                        hint: 'ej. Ana',
                        icon: AppIcons.user,
                        maxLength: _maxUserNameLength,
                      ),

                      const SizedBox(height: 24),
                      if (_mode == _FormMode.create)
                        // --- CAMPO: NOMBRE DE SALA ---
                        _buildOrganicTextField(
                          controller: _roomNameController,
                          label: 'Nombre de la sala',
                          hint: 'ej. Sesión de Física',
                          icon: AppIcons.doorOpen,
                          textCapitalization: TextCapitalization.sentences,
                          keyboardType: TextInputType.text,
                          maxLength: _maxRoomNameLength,
                        )
                      else ...[
                        _buildCodeInputFields(),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final scannedCode = await QrScannerSheet.show(
                                context,
                              );
                              if (scannedCode != null && mounted) {
                                _fillCode(codeFromScan(scannedCode) ?? scannedCode);
                              }
                            },
                            icon: const Icon(
                              AppIcons.scanQrCode,
                              size: 22,
                            ),
                            label: const Text(
                              'Escanear QR para unirse',
                              style: TextStyle(
                                fontSize: AppType.sizeBodyMedium,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 16,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 40),
                      SizedBox(
                        height: 56,
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: roomState.isCreating ? null : _submit,
                          icon: roomState.isCreating
                              ? const SizedBox.shrink()
                              : Icon(
                                  _mode == _FormMode.create
                                      ? AppIcons.plus
                                      : AppIcons.logIn,
                                ),
                          label: roomState.isCreating
                              ? SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: c.onAccent,
                                  ),
                                )
                              : Text(
                                  _mode == _FormMode.create
                                      ? 'Crear sala'
                                      : 'Unirse',
                                ),
                        ),
                      ),
                      // Con cuenta: salas guardadas (spec 001, Fase C).
                      MyRoomsSection(onJoin: _joinSaved),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCodeInputFields() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bool compact = screenWidth < 400;
    final double boxWidth = compact ? 38 : 46;
    final double boxHeight = boxWidth * 1.2;
    final double gap = compact ? 8 : 10;
    final double fontSize = compact ? 16 : 20;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Código de la sala',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: _showCodeError ? c.error : c.muted,
            fontWeight: AppType.weightSemiBold,
            fontSize: AppType.sizeCaption,
          ),
        ),
        SizedBox(height: boxWidth < 40 ? 8 : 12),
        SizedBox(
          width: screenWidth - 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_codeLength, (index) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (index > 0) SizedBox(width: gap),
                  SizedBox(
                    width: boxWidth,
                    height: boxHeight,
                    child: KeyboardListener(
                      focusNode: FocusNode(),
                      onKeyEvent: (event) => _onCodeKeyEvent(index, event),
                      child: GestureDetector(
                        onTap: _handleCodePaste,
                        child: TextField(
                          controller: _codeControllers[index],
                          focusNode: _codeFocusNodes[index],
                          textAlign: TextAlign.center,
                          textCapitalization: TextCapitalization.characters,
                          keyboardType: TextInputType.visiblePassword,
                          maxLength: 1,
                          style: TextStyle(
                            fontFamily: kFontFamilyMono,
                            fontWeight: AppType.weightSemiBold,
                            fontSize: fontSize,
                            color: c.ink,
                          ),
                          cursorColor: c.study,
                          decoration: InputDecoration(
                            counterText: '',
                            contentPadding: EdgeInsets.zero,
                            filled: true,
                            fillColor: c.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color:
                                    _showCodeError &&
                                        _codeControllers[index].text.isEmpty
                                    ? c.errorLine
                                    : c.line,
                                width: 1.5,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color:
                                    _showCodeError &&
                                        _codeControllers[index].text.isEmpty
                                    ? c.errorLine
                                    : c.line,
                                width: 1.5,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: c.study,
                                width: 2,
                              ),
                            ),
                          ),
                          onChanged: (value) => _onCodeChanged(index, value),
                          onTap: () {
                            _codeControllers[index].selection = TextSelection(
                              baseOffset: 0,
                              extentOffset: _codeControllers[index].text.length,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
          ),
        ),
        if (_showCodeError) ...[
          const SizedBox(height: 8),
          Text(
            'Ingresa los 6 caracteres del código',
            style: TextStyle(
              color: c.error,
              fontSize: AppType.sizeCaption,
              fontWeight: AppType.weightMedium,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildModeHelpText() {
    final bool isCreate = _mode == _FormMode.create;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          isCreate
              ? AppIcons.info
              : AppIcons.lightbulb,
          size: 16,
          color: c.muted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            isCreate
                ? 'Genera un código único que podrás compartir para invitar a tu equipo.'
                : 'Ingresa el código que te compartió tu compañero para entrar a su sala de estudio.',
            style: AppType.secondaryItalic(context: context,
              size: AppType.sizeCaption,
              color: c.muted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModeToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          _modePill(
            label: 'Crear sala',
            selected: _mode == _FormMode.create,
            onTap: () => setState(() {
              _mode = _FormMode.create;
              _clearCode();
            }),
          ),
          const SizedBox(width: 4),
          _modePill(
            label: 'Unirte',
            selected: _mode == _FormMode.join,
            onTap: () => setState(() {
              _mode = _FormMode.join;
              _roomNameController.clear();
              _showCodeError = false;
            }),
          ),
        ],
      ),
    );
  }

  Widget _modePill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? c.study : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? c.bg : c.muted,
              fontWeight: AppType.weightSemiBold,
              fontSize: AppType.sizeBody,
            ),
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildWorkspace(RoomState roomState) {
    return RoomWorkspace(
      onLeave: _leaveRoom,
      onKick: _showKickDialog,
      onHelp: () => showOnboardingTour(
        context,
        ref.read(onboardingProvider.notifier),
        inRoom: true,
      ),
    );
  }

  Widget _buildOrganicTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextCapitalization textCapitalization = TextCapitalization.sentences,
    TextInputType? keyboardType,
    int? maxLength,
  }) {
    return TextFormField(
      controller: controller,
      textCapitalization: textCapitalization,

      // Bloqueo de entrada
      maxLength: maxLength,
      maxLengthEnforcement: maxLength != null
          ? MaxLengthEnforcement.enforced
          : null,

      autofillHints: keyboardType == TextInputType.visiblePassword
          ? const [AutofillHints.oneTimeCode]
          : null,
      style: TextStyle(color: c.ink),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,

        // Ocultar el contador "0/20" para mantener el diseño limpio
        counterText: '',

        labelStyle: TextStyle(color: c.muted),
        hintStyle: TextStyle(color: c.muted.withValues(alpha: 0.5)),
        prefixIcon: Icon(icon, color: c.study),
        filled: true,
        fillColor: c.bg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 20,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: c.study, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: c.errorLine, width: 1.5),
        ),
      ),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return 'Por favor, completa este campo.';
        if (maxLength != null && text.length > maxLength) {
          return 'Uy, el texto es demasiado largo.';
        }
        return null;
      },
    );
  }
}

/// Mientras se recupera la sesión anterior, en lugar del formulario.
class _RestoringView extends StatelessWidget {
  const _RestoringView();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: c.study,
            ),
          ),
          SizedBox(height: 16),
          Text(
            'Restaurando tu sesión anterior...',
            style: TextStyle(color: c.muted, fontSize: AppType.sizeBody),
          ),
        ],
      ),
    );
  }
}
