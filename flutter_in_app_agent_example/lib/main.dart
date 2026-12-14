import 'package:flutter/material.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';

import 'app_icons.dart';
import 'demo_provider.dart';
import 'diagnostics.dart';
import 'shop_agent.dart';
import 'shop_page.dart';
import 'store.dart';
import 'theme.dart';

void main() => runApp(const ShopApp());

class ShopApp extends StatefulWidget {
  const ShopApp({super.key});

  @override
  State<ShopApp> createState() => _ShopAppState();
}

class _ShopAppState extends State<ShopApp> {
  final Store store = Store();
  final ApprovalBroker broker = ApprovalBroker();
  final SwitchableProvider provider = SwitchableProvider(DemoShopProvider());
  late final FlutterInAppAgent agent = buildShopAgent(
    store: store,
    provider: provider,
    onApprovalRequest: broker.request,
  );
  late final AgentController controller =
      AgentController(agent: agent, broker: broker);
  final AgentHostController host = AgentHostController();
  final ShopDiagnostics diagnostics = ShopDiagnostics();

  @override
  void initState() {
    super.initState();
    diagnostics.attach(agent.events);
  }

  @override
  void dispose() {
    diagnostics.dispose();
    host.dispose();
    controller.dispose();
    broker.dispose();
    agent.dispose();
    provider.dispose();
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Demo Shop',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      builder: (context, child) => AgentHost(
        controller: controller,
        broker: broker,
        hostController: host,
        toolLabel: _toolLabel,
        buttonIcon: AppIcons.assistant,
        icons: AppIcons.chat,
        style: chatStyle,
        child: child!,
      ),
      home: ShopPage(
        store: store,
        provider: provider,
        controller: controller,
        host: host,
        diagnostics: diagnostics,
      ),
    );
  }

  static String _toolLabel(String name) => switch (name) {
        'search_products' => 'Searching products',
        'add_to_cart' => 'Adding to cart',
        'checkout' => 'Checking out',
        'context_cart' => 'Reading your cart',
        'context_profile' => 'Reading your profile',
        'apply_coupon' => 'Applying coupon',
        'send_receipt' => 'Sending receipt',
        'generate_report' => 'Building report',
        _ => name,
      };
}
