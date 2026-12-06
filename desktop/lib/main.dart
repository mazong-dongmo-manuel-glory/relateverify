import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import 'core/ai/relate_agent_service.dart';
import 'core/ffi/go_engine.dart';
import 'ui/features/home_screen.dart';
import 'ui/presentation/app_language.dart';
import 'ui/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Initialisation du runtime Google LiteRT-LM via flutter_edge_ai (macOS, Windows, Linux).
  // Les archives restent consultables sans lui : l’assistant bascule alors sur
  // ses synthèses factuelles.
  try {
    await FlutterEdgeAi.initialize(inferenceEngines: [LiteRtLmEngine()]);
  } catch (error) {
    debugPrint('LiteRT-LM runtime unavailable: $error');
  }

  // 2. Initialisation du moteur Go + RelateDB (.rl) en mémoire via dart:ffi (zéro serveur HTTP)
  try {
    await GoEmbeddedEngine.instance.initialize();
  } catch (error) {
    runApp(StartupErrorApp(details: error.toString()));
    return;
  }

  runApp(const RelateVerifyApp());

  // 3. Préchargement en arrière-plan de Gemma 4 E2B (.litertlm). Un échec est
  // conservé par le service et affiché dans l’assistant.
  unawaited(RelateAgentService.instance.ensureInitialized());
}

class RelateVerifyApp extends StatelessWidget {
  const RelateVerifyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Every workspace reads its labels when it is built, so a language change
    // rebuilds the shell under a new key.
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: AppLocale.language,
      builder: (context, language, _) => MaterialApp(
        title: 'RelateVerify — SlaveVoyages & Gemma 4 E2B Desktop',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        home: HomeScreen(key: ValueKey(language)),
      ),
    );
  }
}

/// Shown instead of a blank window when the embedded archive engine cannot
/// start (native library or `.rl` bundle missing).
class StartupErrorApp extends StatelessWidget {
  final String details;

  const StartupErrorApp({super.key, required this.details});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RelateVerify',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: Scaffold(
        backgroundColor: AppTheme.whiteBg,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      'The archives could not be opened',
                      'Les archives n’ont pas pu être ouvertes',
                    ),
                    style: const TextStyle(
                      fontFamily: 'serif',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    tr(
                      'The embedded archive engine did not start. '
                          'Reinstall the application or, from the sources, '
                          'rebuild the native library (make build-macos, '
                          'make build-linux or make build-windows).',
                      'Le moteur d’archives intégré n’a pas démarré. '
                          'Réinstallez l’application ou, depuis les sources, '
                          'reconstruisez la bibliothèque native (make build-macos, '
                          'make build-linux ou make build-windows).',
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SelectableText(
                    details,
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: AppTheme.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
