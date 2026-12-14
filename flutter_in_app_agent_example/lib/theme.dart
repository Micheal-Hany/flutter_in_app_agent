import 'package:flutter/material.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';

const Color brandViolet = Color(0xFF6C4DFF);
const Color brandBlue = Color(0xFF2E7CF6);

const LinearGradient brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [brandViolet, brandBlue],
);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: brandViolet,
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: brightness == Brightness.light
        ? const Color(0xFFF6F5FB)
        : scheme.surface,
    cardTheme: CardTheme(
      elevation: 0,
      color: scheme.surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(0.5)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withOpacity(0.5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

const AgentChatStyle chatStyle = AgentChatStyle(
  userBubbleGradient: brandGradient,
  userTextColor: Colors.white,
  bubbleRadius: 18,
);
