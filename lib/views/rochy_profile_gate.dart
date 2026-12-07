import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../providers/bento_canvas_provider.dart';
import '../services/rochy_account_service.dart';
import '../services/rochy_cloud_sync_service.dart';
import '../services/rochy_secure_api.dart';
import '../theme/rochy_theme.dart';
import 'bento_scrapbook_view.dart';

/// One-time device linking. Subsequent launches restore the same profile.
class RochyProfileGate extends ConsumerStatefulWidget {
  const RochyProfileGate({super.key});
  @override
  ConsumerState<RochyProfileGate> createState() => _RochyProfileGateState();
}

class _RochyProfileGateState extends ConsumerState<RochyProfileGate> {
  final _code = TextEditingController();
  String _selected = 'samuel';
  bool _busy = true, _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_restore);
  }

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final notifier = ref.read(bentoCanvasProvider.notifier);
      await notifier.whenHydrated;
      final account = ref.read(rochyAccountProvider);
      final config = ref.read(bentoCanvasProvider).cloudConfig;
      final api = RochySecureApi(
          config.isConfigured ? config : const FirebaseCoupleConfig(), account);
      String? profile;
      try {
        profile = await api.restoreBinding();
      } on http.ClientException {
        if (account.isLinked) {
          profile = account.authorId;
        } else {
          rethrow;
        }
      } on TimeoutException {
        if (account.isLinked) {
          profile = account.authorId;
        } else {
          rethrow;
        }
      }
      if (profile != null) {
        notifier.setViewerAuthor(profile);
        if (mounted) setState(() => _ready = true);
        notifier.syncNowWithFirebase(silent: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'No se pudo comprobar el dispositivo. Revisa tu conexión e inténtalo de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link() async {
    HapticFeedback.lightImpact();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final config = ref.read(bentoCanvasProvider).cloudConfig;
      await RochySecureApi(
              config.isConfigured ? config : const FirebaseCoupleConfig(),
              ref.read(rochyAccountProvider))
          .linkDevice(_selected, _code.text);
      final notifier = ref.read(bentoCanvasProvider.notifier);
      notifier.setViewerAuthor(_selected);
      _code.clear();
      if (mounted) setState(() => _ready = true);
      notifier.syncNowWithFirebase(silent: true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(rochyAccountProvider).isLinked) _ready = false;
    if (_ready) return const BentoScrapbookView();

    final theme = ref.watch(activeRochyThemeProvider);

    return Scaffold(
      backgroundColor: theme.canvasBackground,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              theme.canvasBackground,
              theme.canvasSecondary,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  decoration: BoxDecoration(
                    color: theme.ivorySurface,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: theme.borderTint),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: theme.espresso.withValues(alpha: 0.08),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: theme.brandAccent.withValues(alpha: 0.25),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/icon/us_wave.png',
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'US',
                        style: RochyTypography.brandTitle(theme.brandAccent)
                            .copyWith(fontSize: 30, letterSpacing: 2.2),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Elige tu perfil e introduce tu código de acceso para vincular este dispositivo.',
                        textAlign: TextAlign.center,
                        style: RochyTypography.sansBody(
                          theme.inkSecondary,
                          fontSize: 13.2,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Selector editorial Sam / Rochy
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: theme.sandSurface,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          children: <Widget>[
                            _GateProfilePill(
                              label: 'Sam',
                              selected: _selected == 'samuel',
                              theme: theme,
                              enabled: !_busy,
                              onTap: () => setState(() => _selected = 'samuel'),
                            ),
                            _GateProfilePill(
                              label: 'Rochy',
                              selected: _selected == 'rochy',
                              theme: theme,
                              enabled: !_busy,
                              onTap: () => setState(() => _selected = 'rochy'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      TextField(
                        controller: _code,
                        enabled: !_busy,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: RochyTypography.sansBody(
                          theme.inkPrimary,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Código de acceso',
                          labelStyle: RochyTypography.metadata(
                            theme.inkSecondary,
                            fontSize: 12.5,
                          ),
                          prefixIcon: Icon(
                            Icons.key_rounded,
                            size: 18,
                            color: theme.brandAccent,
                          ),
                          filled: true,
                          fillColor: theme.canvasBackground,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide(color: theme.borderTint),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide(color: theme.borderTint),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide(
                              color: theme.brandAccent,
                              width: 1.4,
                            ),
                          ),
                        ),
                        onSubmitted: (_) {
                          if (!_busy) _link();
                        },
                      ),
                      const SizedBox(height: 18),
                      if (_busy)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: CircularProgressIndicator(
                            color: theme.brandAccent,
                            strokeWidth: 2.4,
                          ),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: theme.brandAccent,
                              foregroundColor: const Color(0xFFFAF7F2),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: _link,
                            child: const Text('Abrir mi cuaderno'),
                          ),
                        ),
                      if (_error != null) ...<Widget>[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: theme.terracotta.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: theme.terracotta.withValues(alpha: 0.30),
                            ),
                          ),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: RochyTypography.sansBody(
                              theme.terracotta,
                              fontSize: 12.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: _busy ? null : _restore,
                          child: Text(
                            'Reintentar',
                            style: RochyTypography.sansTitle(
                              theme.brandAccent,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GateProfilePill extends StatelessWidget {
  const _GateProfilePill({
    required this.label,
    required this.selected,
    required this.theme,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final RochyThemeData theme;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? theme.ivorySurface : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: theme.espresso.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: RochyTypography.sansTitle(
              selected ? theme.brandAccent : theme.inkSecondary,
              fontSize: 13.5,
            ),
          ),
        ),
      ),
    );
  }
}
