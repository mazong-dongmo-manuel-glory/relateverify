import 'dart:io';

import 'package:flutter/foundation.dart';

enum AppLanguage { en, fr }

/// Interface language of the desktop app.
///
/// English unless the operating system is set to French. The sidebar switch
/// changes it at runtime; the workspaces are rebuilt when it does.
class AppLocale {
  static final ValueNotifier<AppLanguage> language = ValueNotifier<AppLanguage>(
    _systemDefault(),
  );

  static AppLanguage _systemDefault() {
    try {
      return Platform.localeName.toLowerCase().startsWith('fr')
          ? AppLanguage.fr
          : AppLanguage.en;
    } catch (_) {
      return AppLanguage.en;
    }
  }

  static bool get isFrench => language.value == AppLanguage.fr;

  static void toggle() {
    language.value = isFrench ? AppLanguage.en : AppLanguage.fr;
  }
}

/// Returns [en] or [fr] according to the interface language.
String tr(String en, String fr) => AppLocale.isFrench ? fr : en;
