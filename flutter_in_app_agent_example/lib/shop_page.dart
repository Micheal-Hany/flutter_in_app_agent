import 'package:flutter/material.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';

import 'app_icons.dart';
import 'demo_provider.dart';
import 'diagnostics.dart';
import 'lab_page.dart';
import 'model_sheet.dart';
import 'store.dart';
import 'theme.dart';

class ShopPage extends StatelessWidget {
  const ShopPage({
    super.key,
    required this.store,
    required this.provider,
    required this.controller,
    required this.host,
    required this.diagnostics,
  });

  final Store store;
  final SwitchableProvider provider;
  final AgentController controller;
  final AgentHostController host;
  final ShopDiagnostics diagnostics;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, provider]),
      builder: (context, _) => Scaffold(
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _Header(page: this)),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(child: _CartCard(store: store)),
            ),
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'Products',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: catalog.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) =>
                    _ProductCard(product: catalog[index], store: store),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 120),
              sliver: SliverToBoxAdapter(child: _Orders(store: store)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.page});

  final ShopPage page;

  @override
  Widget build(BuildContext context) {
    final store = page.store;
    return Container(
      decoration: const BoxDecoration(
        gradient: brandGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.paddingOf(context).top + 12,
        12,
        24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Demo Shop',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _HeaderButton(
                icon: AppIcons.lab,
                label: 'Lab',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LabPage(
                      controller: page.controller,
                      host: page.host,
                      diagnostics: page.diagnostics,
                    ),
                  ),
                ),
              ),
              _HeaderButton(
                icon: AppIcons.settings,
                label: 'Model',
                onPressed: () => showModelSheet(context, page.provider),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'A shop with a policy-first assistant',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Pill(icon: AppIcons.assistant, text: page.provider.name),
              _Pill(
                icon: AppIcons.cart,
                text: '${store.itemCount} · \$${store.total.toStringAsFixed(2)}',
              ),
              _Pill(
                icon: AppIcons.shield,
                text: store.readOnly ? 'Read-only on' : 'Read-only off',
                trailing: Switch(
                  value: store.readOnly,
                  onChanged: (value) => store.readOnly = value,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white, semanticLabel: label),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, this.trailing});

  final IconData icon;
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: 12,
          end: trailing == null ? 12 : 4,
          top: trailing == null ? 8 : 0,
          bottom: trailing == null ? 8 : 0,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: Colors.white),
            const SizedBox(width: 6),
            Text(text, style: const TextStyle(color: Colors.white)),
            if (trailing != null) ...[
              const SizedBox(width: 4),
              Transform.scale(scale: 0.8, child: trailing),
            ],
          ],
        ),
      ),
    );
  }
}

class _CartCard extends StatelessWidget {
  const _CartCard({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(AppIcons.cart, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text('Your cart', style: theme.textTheme.titleMedium),
                const Spacer(),
                if (store.cart.isNotEmpty)
                  TextButton(
                    onPressed: store.clearCart,
                    child: const Text('Empty'),
                  ),
              ],
            ),
            if (store.cart.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Nothing here yet. Ask the assistant to add something.'),
              )
            else ...[
              const SizedBox(height: 8),
              for (final entry in store.cart.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(child: Text(store.byId(entry.key)!.name)),
                      Text('× ${entry.value}'),
                    ],
                  ),
                ),
              if (store.discountPercent > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Coupon: ${store.discountPercent}% off',
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                ),
              const Divider(height: 20),
              Row(
                children: [
                  const Text('Total'),
                  const Spacer(),
                  Text(
                    '\$${store.total.toStringAsFixed(2)}',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.store});

  final Product product;
  final Store store;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: brandGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                product.name[0],
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    product.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '\$${product.price.toStringAsFixed(2)}',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                IconButton.filledTonal(
                  onPressed:
                      store.readOnly ? null : () => store.add(product.id, 1),
                  icon: Icon(AppIcons.add, size: 18, semanticLabel: 'Add'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Orders extends StatelessWidget {
  const _Orders({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Orders', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (store.orders.isEmpty) const Text('No orders yet.'),
        for (final order in store.orders)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                leading: Icon(AppIcons.receipt, color: theme.colorScheme.primary),
                title: Text(order.id),
                trailing: Text('\$${order.total.toStringAsFixed(2)}'),
              ),
            ),
          ),
        if (store.receipts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Receipts sent to: ${store.receipts.join(', ')}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
