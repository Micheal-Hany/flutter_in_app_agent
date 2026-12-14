import 'package:flutter/widgets.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

/// Every icon the example uses, in one place. If your Iconsax version names
/// one differently, fix it here and nowhere else.
abstract final class AppIcons {
  static const IconData assistant = Iconsax.magicpen;
  static const IconData cart = Iconsax.shopping_cart;
  static const IconData settings = Iconsax.setting_2;
  static const IconData lab = Iconsax.cpu;
  static const IconData send = Iconsax.send_1;
  static const IconData stop = Iconsax.close_circle;
  static const IconData clear = Iconsax.trash;
  static const IconData close = Iconsax.close_circle;
  static const IconData ok = Iconsax.tick_circle;
  static const IconData warning = Iconsax.danger;
  static const IconData waiting = Iconsax.clock;
  static const IconData shield = Iconsax.security_safe;
  static const IconData copy = Iconsax.copy;
  static const IconData user = Iconsax.user;
  static const IconData receipt = Iconsax.receipt;
  static const IconData add = Iconsax.add;
  static const IconData lock = Iconsax.lock;
  static const IconData play = Iconsax.play;

  /// Handed to the chat UI so the whole assistant matches.
  static const AgentChatIcons chat = AgentChatIcons(
    send: send,
    stop: stop,
    clear: clear,
    close: close,
    toolRunning: waiting,
    toolSucceeded: ok,
    toolFailed: warning,
    toolRejected: shield,
  );
}
