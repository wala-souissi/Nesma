import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../l10n/app_strings.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/nesma_widgets.dart';
import '../../authentication/session_controller.dart';
import 'cart_connection_controller.dart';
import 'mock_cart_panel.dart';

/// "الشاريو متاعي": connection, the harvest in progress (live weight and
/// loads), sessions waiting for the network, and the test cart panel.
class CartConnectionScreen extends StatelessWidget {
  const CartConnectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartConnectionController>();
    final ownCartId = context.watch<SessionController>().user?.cartId ?? '';
    final p = context.nesma;

    final (statusText, statusColor) = switch (cart.status) {
      CartLinkStatus.connected => (AppStrings.cartConnected, p.greenSecondary),
      CartLinkStatus.scanning => (
        AppStrings.cartScanning,
        StatusColors.soonForeground,
      ),
      CartLinkStatus.connecting => (
        AppStrings.cartConnecting,
        StatusColors.soonForeground,
      ),
      CartLinkStatus.bluetoothOff => (
        AppStrings.bluetoothOff,
        StatusColors.danger,
      ),
      CartLinkStatus.disconnected => (
        AppStrings.cartDisconnected,
        StatusColors.danger,
      ),
    };

    return PageBody(
      title: AppStrings.cartTitle,
      children: [
        // Big status card.
        NesmaCard(
          child: Column(
            children: [
              Container(
                width: 90,
                height: 90,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cart.isConnected ? p.greenPale : p.background,
                  border: Border.all(color: statusColor, width: 3),
                ),
                child: const Text('🛒', style: TextStyle(fontSize: 40)),
              ),
              const SizedBox(height: 12),
              LtrText(
                ownCartId,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: p.heading,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (cart.isBusy)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(Icons.circle, size: 12, color: statusColor),
                  const SizedBox(width: 8),
                  Text(
                    statusText,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (cart.isConnected)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: cart.disconnect,
                    child: const Text(AppStrings.disconnect),
                  ),
                )
              else if (cart.status == CartLinkStatus.bluetoothOff)
                PrimaryButton(
                  label: AppStrings.turnOnBluetooth,
                  onPressed: cart.enableBluetooth,
                )
              else
                PrimaryButton(
                  label: AppStrings.scan,
                  loading: cart.isBusy,
                  onPressed: cart.available
                      ? () => cart.scan(ownCartId: ownCartId)
                      : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (cart.notice != null) ...[
          _NoticeBanner(notice: cart.notice!),
          const SizedBox(height: 16),
        ],

        if (cart.isConnected || cart.currentLoads.isNotEmpty) ...[
          const _CurrentSessionCard(),
          const SizedBox(height: 16),
        ],

        if (cart.pendingSessions.isNotEmpty) ...[
          const _PendingCard(),
          const SizedBox(height: 16),
        ],

        // Nearby carts.
        if (!cart.isConnected && cart.discoveredCarts.isNotEmpty) ...[
          const SectionTitle(AppStrings.availableCarts),
          NesmaCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: DividedColumn(
              children: [
                for (final found in cart.discoveredCarts)
                  _FoundCartRow(found: found, ownCartId: ownCartId),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (cart.available &&
            cart.status != CartLinkStatus.bluetoothOff &&
            !cart.isConnected &&
            !cart.isBusy &&
            cart.discoveredCarts.isEmpty) ...[
          Text(
            AppStrings.noCartsFound,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted),
          ),
          const SizedBox(height: 16),
        ],

        // Details.
        NesmaCard(
          child: KeyValueList(
            entries: [
              (
                AppStrings.bluetooth,
                Text(
                  !cart.available
                      ? AppStrings.notAvailable
                      : cart.simulated
                      ? AppStrings.simulatedBluetooth
                      : cart.status == CartLinkStatus.bluetoothOff
                      ? AppStrings.bluetoothOff
                      : AppStrings.bluetoothOn,
                ),
              ),
              (AppStrings.cartId, LtrText(cart.connectedCartId ?? '—')),
              if (cart.firmware != null && cart.firmware!.isNotEmpty)
                (AppStrings.firmware, LtrText(cart.firmware!)),
              (
                AppStrings.syncStatus,
                Text(
                  !cart.available
                      ? AppStrings.notAvailable
                      : cart.productsPendingSync
                      ? AppStrings.productsPendingSync
                      : cart.lastSyncAt == null
                      ? AppStrings.never
                      : AppStrings.synced,
                ),
              ),
              (
                AppStrings.lastSync,
                Text(
                  cart.lastSyncAt == null
                      ? AppStrings.never
                      : Fmt.dateTime(cart.lastSyncAt!),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (cart.mockDevice != null) ...[
          MockCartPanel(device: cart.mockDevice!),
          const SizedBox(height: 16),
        ],

        Text(
          cart.simulated
              ? AppStrings.simulatedCart
              : cart.available
              ? AppStrings.realCartHint
              : AppStrings.bluetoothNotReady,
          textAlign: TextAlign.center,
          style: TextStyle(color: p.muted, fontSize: 12),
        ),
      ],
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.notice});
  final CartNotice notice;

  @override
  Widget build(BuildContext context) {
    final (text, bg, fg) = switch (notice.kind) {
      CartNoticeKind.published => (
        AppStrings.noticePublished(Fmt.kg(notice.totalKg ?? 0)),
        StatusColors.okBackground,
        StatusColors.okForeground,
      ),
      CartNoticeKind.alreadyPublished => (
        AppStrings.noticeAlreadyPublished,
        StatusColors.okBackground,
        StatusColors.okForeground,
      ),
      CartNoticeKind.emptySession => (
        AppStrings.noticeEmptySession,
        StatusColors.soonBackground,
        StatusColors.soonForeground,
      ),
      CartNoticeKind.waitingForNetwork => (
        AppStrings.noticeWaitingNetwork,
        StatusColors.soonBackground,
        StatusColors.soonForeground,
      ),
      CartNoticeKind.linkLost => (
        AppStrings.noticeLinkLost,
        StatusColors.soonBackground,
        StatusColors.soonForeground,
      ),
      CartNoticeKind.wrongCart => (
        AppStrings.noticeWrongCart,
        StatusColors.soonBackground,
        StatusColors.danger,
      ),
      CartNoticeKind.connectFailed => (
        AppStrings.noticeConnectFailed,
        StatusColors.soonBackground,
        StatusColors.danger,
      ),
      CartNoticeKind.scanFailed => (
        AppStrings.noticeScanFailed,
        StatusColors.soonBackground,
        StatusColors.danger,
      ),
    };
    final detail = notice.detail;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(color: fg, fontWeight: FontWeight.w700),
          ),
          // Technical reason, useful when testing with the real cart.
          if (detail != null && detail.isNotEmpty)
            LtrText(detail, style: TextStyle(color: fg, fontSize: 11)),
        ],
      ),
    );
  }
}

/// Live weight + loads of the harvest in progress.
class _CurrentSessionCard extends StatelessWidget {
  const _CurrentSessionCard();

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartConnectionController>();
    final products =
        context.watch<SessionController>().user?.selectedProducts ?? const [];
    final p = context.nesma;
    final index = cart.liveProductIndex;
    final productName = index != null && index < products.length
        ? products[index]
        : null;
    final loads = cart.currentLoads;
    final total = loads.fold<double>(0, (s, l) => s + l.kg);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(AppStrings.currentSession),
        NesmaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (productName != null) ...[
                    ProductThumb(productName, size: 44),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          productName ?? AppStrings.noProductSelected,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: productName == null ? p.muted : p.heading,
                          ),
                        ),
                        Text(
                          AppStrings.liveWeight,
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  LtrText(
                    cart.liveKg == null ? '—' : Fmt.kg(cart.liveKg!),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: p.green,
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              if (loads.isEmpty)
                Text(
                  AppStrings.noLoadsYet,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted),
                )
              else ...[
                for (final load in loads)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        ProductThumb(load.productName, size: 30),
                        const SizedBox(width: 10),
                        Expanded(child: Text(load.productName)),
                        LtrText(
                          Fmt.kg(load.kg),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        AppStrings.sessionTotal,
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    LtrText(
                      Fmt.kg(total),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: p.green,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard();

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartConnectionController>();
    final p = context.nesma;
    final pending = cart.pendingSessions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(AppStrings.pendingSessions),
        NesmaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppStrings.pendingCount(pending.length),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final s in pending)
                Row(
                  children: [
                    Expanded(
                      child: LtrText(
                        s.sessionId,
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                    ),
                    LtrText(Fmt.kg(s.totalKg)),
                  ],
                ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: cart.isPublishing ? null : cart.retryNow,
                child: Text(
                  cart.isPublishing
                      ? AppStrings.publishing
                      : AppStrings.retryNow,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FoundCartRow extends StatelessWidget {
  const _FoundCartRow({required this.found, required this.ownCartId});
  final DiscoveredCart found;
  final String ownCartId;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    final mine = found.cartId == ownCartId;
    return Row(
      children: [
        Icon(Icons.bluetooth, color: mine ? p.greenSecondary : p.muted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LtrText(
                found.cartId,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              LtrText(
                '${found.signalStrength} dBm',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        if (mine)
          ElevatedButton(
            onPressed: () => context.read<CartConnectionController>().connect(
              found.cartId,
              ownCartId: ownCartId,
            ),
            child: const Text(AppStrings.connect),
          )
        else
          const StatusBadge(AppStrings.notYourCart, tone: BadgeTone.neutral),
      ],
    );
  }
}
