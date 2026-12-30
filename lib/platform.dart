import 'package:flutter/foundation.dart';

/// The Windows app: a sidebar, dialogs, a mouse and a keyboard. Everywhere
/// else it is the phone app.
bool get isDesktop => defaultTargetPlatform == TargetPlatform.windows;

/// What to call the thing the app runs on.
String get deviceName => isDesktop ? 'কম্পিউটার' : 'ফোন';
