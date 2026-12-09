import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../l10n/app_strings.dart';
import '../constants/product_catalog.dart';
import '../utils/formatters.dart';

/// Scrollable page body with the reference's mobile padding.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.children,
    this.title,
    this.subtitle,
  });

  final String? title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
      children: [
        if (title != null) PageTitle(title!),
        if (subtitle != null) ...[
          Text(subtitle!, style: TextStyle(color: context.nesma.muted)),
          const SizedBox(height: 16),
        ],
        ...children,
      ],
    );
  }
}

/// `h1` of the reference.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 23,
          fontWeight: FontWeight.w800,
          color: context.nesma.heading,
        ),
      ),
    );
  }
}

/// `h3` of the reference.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: context.nesma.heading,
        ),
      ),
    );
  }
}

/// `.card` of the reference: white, soft border, 16px radius.
class NesmaCard extends StatelessWidget {
  const NesmaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// `.stat` card: small muted label and a big green number.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.compact = false,
  });
  final String label;
  final String value;

  /// Smaller padding and text, for three cards side by side on a phone.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return NesmaCard(
      padding: EdgeInsets.all(compact ? 12 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 2,
            style: TextStyle(color: p.muted, fontSize: compact ? 12.5 : 14),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: TextStyle(
                fontSize: compact ? 22 : 28,
                fontWeight: FontWeight.w800,
                color: p.heading,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.em` thumbnail: emoji on the product's colour.
class ProductThumb extends StatelessWidget {
  const ProductThumb(this.productName, {super.key, this.size = 44});
  final String productName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final info = ProductCatalog.of(productName);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: info.color,
        borderRadius: BorderRadius.circular(size * 0.27),
      ),
      child: Text(info.emoji, style: TextStyle(fontSize: size * 0.55)),
    );
  }
}

enum BadgeTone { ok, soon, neutral }

/// `.badge.ok` / `.badge.soon`.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, this.tone = BadgeTone.ok});
  final String text;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      BadgeTone.ok => (StatusColors.okBackground, StatusColors.okForeground),
      BadgeTone.soon => (
        StatusColors.soonBackground,
        StatusColors.soonForeground,
      ),
      BadgeTone.neutral => (context.nesma.greenPale, context.nesma.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Remaining validity badge of a label ("باقي 3 أيام").
class ExpiryBadge extends StatelessWidget {
  const ExpiryBadge({super.key, required this.remaining});
  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    return StatusBadge(
      Fmt.remaining(remaining),
      tone: remaining <= Duration.zero
          ? BadgeTone.neutral
          : Fmt.isExpiringSoon(remaining)
          ? BadgeTone.soon
          : BadgeTone.ok,
    );
  }
}

/// Phone numbers, emails and IDs are left-to-right inside Arabic text
/// (`.ph` in the reference), otherwise "+216 22 345 678" gets scrambled.
class LtrText extends StatelessWidget {
  const LtrText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    // The Align is resolved with the page direction (RTL), so the number
    // stays at the start (right) of its column like the Arabic text around
    // it; only the characters inside are laid out left-to-right.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Text(text, style: style),
      ),
    );
  }
}

/// Round avatar with initials (`.av`).
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.initials, {super.key, this.size = 70});
  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.greenLight, shape: BoxShape.circle),
      child: Text(
        initials,
        style: TextStyle(
          color: p.green,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.37,
        ),
      ),
    );
  }
}

/// `.kv` grid: muted label column of 110px and a value column.
class KeyValueList extends StatelessWidget {
  const KeyValueList({super.key, required this.entries});
  final List<(String, Widget)> entries;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return Column(
      children: [
        for (final (k, v) in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: Text(k, style: TextStyle(color: p.muted)),
                ),
                Expanded(child: v),
              ],
            ),
          ),
      ],
    );
  }
}

/// `.row` list line with a bottom border (none on the last one).
class DividedColumn extends StatelessWidget {
  const DividedColumn({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.nesma;
    return Column(
      children: [
        for (var i = 0; i < children.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              border: i == children.length - 1
                  ? null
                  : Border(bottom: BorderSide(color: p.border)),
            ),
            child: children[i],
          ),
      ],
    );
  }
}

/// `.empty` card.
class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.emoji = '🌾'});
  final String message;
  final String emoji;

  @override
  Widget build(BuildContext context) {
    return NesmaCard(
      padding: const EdgeInsets.all(40),
      child: Column(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 36)),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.nesma.muted),
          ),
        ],
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Text(
            AppStrings.loading,
            style: TextStyle(color: context.nesma.muted),
          ),
        ],
      ),
    );
  }
}

/// Full-width primary button with a loading state.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              )
            : Text(label),
      ),
    );
  }
}

/// Equivalent of CSS `grid-template-columns: repeat(auto-fit, minmax(X, 1fr))`:
/// as many equal columns as fit with at least [minItemWidth] each.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 190,
    this.gap = 16,
  });

  final List<Widget> children;
  final double minItemWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = ((c.maxWidth + gap) / (minItemWidth + gap)).floor().clamp(
          1,
          children.length.clamp(1, 99),
        );
        // Rows of `cols` cells; every cell of a row gets the same height,
        // like CSS grid.
        return Column(
          children: [
            for (var start = 0; start < children.length; start += cols) ...[
              if (start > 0) SizedBox(height: gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = start; i < start + cols; i++) ...[
                      if (i > start) SizedBox(width: gap),
                      Expanded(
                        child: i < children.length
                            ? children[i]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message, textAlign: TextAlign.center)),
    );
}
