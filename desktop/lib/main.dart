import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import 'core/ai/relate_agent_service.dart';
import 'core/ffi/go_engine.dart';
import 'ui/features/home_screen.dart';
import 'ui/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Initialize Google LiteRT-LM runtime via flutter_edge_ai (macOS, Windows, Linux).
  // Archives remain browsable without it: the assistant falls back to
  // its factual summaries.
  try {
    await FlutterEdgeAi.initialize(inferenceEngines: [LiteRtLmEngine()]);
  } catch (error) {
    debugPrint('LiteRT-LM runtime unavailable: $error');
  }

  // 2. Initialize the in-process Go + RelateDB (.rl) engine via dart:ffi (zero HTTP server).
  try {
    await GoEmbeddedEngine.instance.initialize();
  } catch (error) {
    runApp(StartupErrorApp(details: error.toString()));
    return;
  }

  runApp(const RelateVerifyApp());

  // 3. Preload Gemma 4 E2B (.litertlm) in the background. Any failure is
  // retained by the service and displayed in the assistant.
  unawaited(RelateAgentService.instance.ensureInitialized());
}

class RelateVerifyApp extends StatelessWidget {
  const RelateVerifyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RelateVerify — SlaveVoyages & Gemma 4 E2B Desktop',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const HomeScreen(),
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
                  const Text(
                    'Could not open the archives',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'The embedded archive engine failed to start. '
                    'Reinstall the application or, from source, '
                    'rebuild the native library (make build-macos, '
                    'make build-linux, or make build-windows).',
                    style: TextStyle(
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
