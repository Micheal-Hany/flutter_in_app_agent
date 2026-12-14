import 'package:flutter/material.dart';
import 'package:flutter_in_app_agent_example/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the app starts and the assistant answers', (tester) async {
    await tester.pumpWidget(const ShopApp());
    expect(find.text('Demo Shop'), findsOneWidget);

    await tester.tap(find.byKey(const Key('agent_open')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('agent_input')), 'find shoes');
    await tester.tap(find.byKey(const Key('agent_send')));
    await tester.pumpAndSettle();

    expect(find.textContaining('I found: Trail Running Shoes'), findsOneWidget);
  });

  testWidgets('read-only mode disables the add buttons', (tester) async {
    await tester.pumpWidget(const ShopApp());

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    final buttons = tester.widgetList<IconButton>(find.byType(IconButton));
    expect(buttons.where((b) => b.onPressed == null), isNotEmpty);
  });
}
