import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

// Signatures C pour les fonctions Go exportées
typedef StartEmbeddedServerC = Int32 Function(Int32 port, Pointer<Utf8> dbPath);
typedef StartEmbeddedServerDart = int Function(int port, Pointer<Utf8> dbPath);

typedef QueryJSONC = Pointer<Utf8> Function(Pointer<Utf8> inputJSON);
typedef QueryJSONDart = Pointer<Utf8> Function(Pointer<Utf8> inputJSON);

typedef FreeCStringC = Void Function(Pointer<Utf8> str);
typedef FreeCStringDart = void Function(Pointer<Utf8> str);

class GoEmbeddedEngine {
  static final GoEmbeddedEngine instance = GoEmbeddedEngine._internal();
  GoEmbeddedEngine._internal();

  DynamicLibrary? _lib;
  StartEmbeddedServerDart? _startServer;
  QueryJSONDart? _queryVoyages;
  QueryJSONDart? _queryPersons;
  QueryJSONDart? _executeGraphRAG;
  FreeCStringDart? _freeCString;

  bool _initialized = false;
  String _extractedDbPath = '';
  int _serverPort = 8080;

  bool get isInitialized => _initialized;
  int get serverPort => _serverPort;
  String get baseUrl => 'http://127.0.0.1:$_serverPort';

  /// Initialise la bibliothèque native Go et extrait la base .rl si nécessaire
  Future<void> initialize({int port = 8080}) async {
    if (_initialized) return;
    _serverPort = port;

    try {
      // 1. Extraire l'archive RelateDB depuis les assets vers le stockage local de l'appareil
      final docDir = await getApplicationDocumentsDirectory();
      final dbFile = File(p.join(docDir.path, 'slavery_archives.rl'));

      if (!await dbFile.exists() || await dbFile.length() == 0) {
        debugPrint('Extraction de slavery_archives.rl depuis les assets...');
        final byteData = await rootBundle.load('assets/data/slavery_archives.rl');
        final bytes = byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes);
        await dbFile.writeAsBytes(bytes, flush: true);
        debugPrint('Base RelateDB extraite avec succès : ${dbFile.path} (${bytes.length} octets)');
      }
      _extractedDbPath = dbFile.path;

      // 2. Charger la bibliothèque partagée compilée depuis Go (-buildmode=c-shared)
      _lib = _loadNativeLibrary();

      if (_lib != null) {
        _startServer = _lib!
            .lookup<NativeFunction<StartEmbeddedServerC>>('StartEmbeddedServer')
            .asFunction<StartEmbeddedServerDart>();

        _queryVoyages = _lib!
            .lookup<NativeFunction<QueryJSONC>>('QueryVoyagesFFI')
            .asFunction<QueryJSONDart>();

        _queryPersons = _lib!
            .lookup<NativeFunction<QueryJSONC>>('QueryPersonsFFI')
            .asFunction<QueryJSONDart>();

        _executeGraphRAG = _lib!
            .lookup<NativeFunction<QueryJSONC>>('ExecuteGraphRAGFFI')
            .asFunction<QueryJSONDart>();

        _freeCString = _lib!
            .lookup<NativeFunction<FreeCStringC>>('FreeCString')
            .asFunction<FreeCStringDart>();

        // Démarrer le serveur HTTP Go embarqué en tâche de fond dans le processus de l'app
        final cPath = _extractedDbPath.toNativeUtf8();
        final res = _startServer!(_serverPort, cPath);
        malloc.free(cPath);

        debugPrint('Moteur Go embarqué démarré via FFI (code: $res, port: $_serverPort)');
        _initialized = true;
      }
    } catch (e) {
      debugPrint('Avertissement chargement FFI direct: $e');
      debugPrint('Mode fallback actif : connexion réseau locale à $baseUrl');
      _initialized = true; // Permettre le fonctionnement via HTTP local
    }
  }

  DynamicLibrary? _loadNativeLibrary() {
    if (Platform.isAndroid) {
      return DynamicLibrary.open('librelateverify.so');
    } else if (Platform.isMacOS) {
      // Chemins possibles en développement macOS
      final candidates = [
        'librelateverify.dylib',
        p.join(Directory.current.path, 'bin', 'librelateverify.dylib'),
        p.join(Directory.current.path, '..', 'bin', 'librelateverify.dylib'),
      ];
      for (final path in candidates) {
        if (File(path).existsSync()) {
          return DynamicLibrary.open(path);
        }
      }
      return DynamicLibrary.process();
    } else if (Platform.isIOS) {
      return DynamicLibrary.process();
    } else if (Platform.isLinux) {
      return DynamicLibrary.open('librelateverify.so');
    } else if (Platform.isWindows) {
      return DynamicLibrary.open('librelateverify.dll');
    }
    return null;
  }

  /// Appel FFI direct in-memory pour requêter les voyages
  String? queryVoyagesDirect(Map<String, dynamic> filter) {
    if (_queryVoyages == null || _freeCString == null) return null;
    final jsonStr = jsonEncode(filter);
    final cIn = jsonStr.toNativeUtf8();
    final cOut = _queryVoyages!(cIn);
    malloc.free(cIn);

    if (cOut == nullptr) return null;
    final res = cOut.toDartString();
    _freeCString!(cOut);
    return res;
  }

  /// Appel FFI direct in-memory pour requêter les personnes
  String? queryPersonsDirect(Map<String, dynamic> filter) {
    if (_queryPersons == null || _freeCString == null) return null;
    final jsonStr = jsonEncode(filter);
    final cIn = jsonStr.toNativeUtf8();
    final cOut = _queryPersons!(cIn);
    malloc.free(cIn);

    if (cOut == nullptr) return null;
    final res = cOut.toDartString();
    _freeCString!(cOut);
    return res;
  }

  /// Appel FFI direct in-memory pour GraphRAG
  String? executeGraphRAGDirect(Map<String, dynamic> req) {
    if (_executeGraphRAG == null || _freeCString == null) return null;
    final jsonStr = jsonEncode(req);
    final cIn = jsonStr.toNativeUtf8();
    final cOut = _executeGraphRAG!(cIn);
    malloc.free(cIn);

    if (cOut == nullptr) return null;
    final res = cOut.toDartString();
    _freeCString!(cOut);
    return res;
  }
}
