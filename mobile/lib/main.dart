import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/ffi/go_engine.dart';
import 'ui/features/home_screen.dart';
import 'ui/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Forcer l'orientation portrait et la barre de statut transparente (fond blanc muséal)
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: AppTheme.whiteBg,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  // Initialisation du Moteur Go Embarqué (.rl + FFI + serveur local in-memory)
  await GoEmbeddedEngine.instance.initialize(port: 8080);

  runApp(const RelateVerifyApp());
}

class RelateVerifyApp extends StatelessWidget {
  const RelateVerifyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RelateVerify — SlaveVoyages & GraphRAG',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const HomeScreen(),
    );
  }
}
