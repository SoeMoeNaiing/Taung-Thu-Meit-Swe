import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shared surface for the app: white card, soft leaf border, large radius.
class FarmCard extends StatelessWidget {
  const FarmCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.color,
    this.borderColor,
    this.radius = 16,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor ?? colors.borderSubtle),
    );

    return Card(
      margin: margin,
      color: color ?? colors.bgSurface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: shape,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}

/// Pale mint hero used for the primary action on a screen.
class FarmHeroCard extends StatelessWidget {
  const FarmHeroCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.accentColor,
    this.tintColor,
    this.iconBackground,
    this.iconForeground,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  final Color? accentColor;
  final Color? tintColor;
  final Color? iconBackground;
  final Color? iconForeground;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final accent = accentColor ?? colors.brandPrimary;
    return FarmCard(
      color: tintColor ?? colors.leafMist50,
      borderColor: accent.withValues(alpha: 0.22),
      radius: FarmLayout.radiusHero,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FarmIconBadge(
                icon: icon,
                size: 48,
                iconSize: 26,
                radius: 14,
                background: iconBackground ?? accent,
                foreground: iconForeground ?? Colors.white,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.textMuted,
                        fontSize: 13.5,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// Rounded tinted icon badge used across cards and banners.
class FarmIconBadge extends StatelessWidget {
  const FarmIconBadge({
    super.key,
    required this.icon,
    this.size = 36,
    this.iconSize,
    this.radius = 12,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final double size;
  final double? iconSize;
  final double radius;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? colors.brandTint,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        icon,
        size: iconSize ?? size * 0.5,
        color: foreground ?? colors.brandPrimary,
      ),
    );
  }
}

/// Icon badge + title row for card sections.
class FarmSectionHeader extends StatelessWidget {
  const FarmSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    this.iconBackground,
    this.iconColor,
    this.titleStyle,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;
  final Color? iconBackground;
  final Color? iconColor;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      children: [
        FarmIconBadge(
          icon: icon,
          size: 28,
          iconSize: 15,
          radius: 9,
          background: iconBackground ?? colors.leafMist50,
          foreground: iconColor ?? colors.brandPrimary,
        ),
        const SizedBox(width: FarmLayout.gapSm),
        Expanded(
          child: Text(
            title,
            style:
                titleStyle ??
                Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: colors.textMain,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}

/// Tinted actionable tip row, used for weather and contextual advice.
class FarmTipBanner extends StatelessWidget {
  const FarmTipBanner({
    super.key,
    required this.icon,
    required this.text,
    this.color,
    this.background,
    this.borderColor,
    this.label,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final Color? background;
  final Color? borderColor;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = color ?? colors.brandPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background ?? colors.leafSurfaceAlt,
        borderRadius: BorderRadius.circular(FarmLayout.radiusChip),
        border: Border.all(color: borderColor ?? colors.borderSubtle, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FarmIconBadge(
            icon: icon,
            size: 28,
            iconSize: 15,
            radius: 8,
            background: tone.withValues(alpha: 0.12),
            foreground: tone,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label != null && label!.trim().isNotEmpty) ...[
                  Text(
                    label!,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  text,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textMain,
                    fontSize: 13.2,
                    height: 1.38,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum FarmButtonVariant { primary, soft, outline, text }

/// Standard action button with large rounded shape and accessible height.
class FarmActionButton extends StatelessWidget {
  const FarmActionButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = FarmButtonVariant.primary,
    this.height,
    this.expand = true,
    this.buttonKey,
    this.background,
    this.foreground,
    this.borderColor,
    this.padding,
    this.labelStyle,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final FarmButtonVariant variant;
  final double? height;
  final bool expand;
  final Key? buttonKey;
  final Color? background;
  final Color? foreground;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final minHeight =
        height ??
        switch (variant) {
          FarmButtonVariant.primary => 54.0,
          FarmButtonVariant.soft => 50.0,
          FarmButtonVariant.outline => 52.0,
          FarmButtonVariant.text => 44.0,
        };

    final Widget labelWidget = Text(label, style: labelStyle);
    final Widget button;
    switch (variant) {
      case FarmButtonVariant.primary:
        final style = FilledButton.styleFrom(
          backgroundColor: background ?? colors.brandPrimary,
          foregroundColor: foreground ?? Colors.white,
          minimumSize: Size(0, minHeight),
          padding:
              padding ??
              const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        );
        button = icon == null
            ? FilledButton(
                key: buttonKey,
                onPressed: onPressed,
                style: style,
                child: labelWidget,
              )
            : FilledButton.icon(
                key: buttonKey,
                onPressed: onPressed,
                style: style,
                icon: Icon(icon, size: 20),
                label: labelWidget,
              );
      case FarmButtonVariant.soft:
        final style = FilledButton.styleFrom(
          backgroundColor: background ?? colors.brandTint,
          foregroundColor: foreground ?? colors.brandPrimary,
          minimumSize: Size(0, minHeight),
          padding:
              padding ??
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        );
        button = icon == null
            ? FilledButton(
                key: buttonKey,
                onPressed: onPressed,
                style: style,
                child: labelWidget,
              )
            : FilledButton.icon(
                key: buttonKey,
                onPressed: onPressed,
                style: style,
                icon: Icon(icon, size: 20),
                label: labelWidget,
              );
      case FarmButtonVariant.outline:
        final style = OutlinedButton.styleFrom(
          foregroundColor: foreground ?? colors.brandPrimary,
          backgroundColor: background,
          minimumSize: Size(0, minHeight),
          padding:
              padding ??
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(
            color: borderColor ?? colors.borderSubtle,
            width: 1.2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        );
        button = icon == null
            ? OutlinedButton(
                key: buttonKey,
                onPressed: onPressed,
                style: style,
                child: labelWidget,
              )
            : OutlinedButton.icon(
                key: buttonKey,
                onPressed: onPressed,
                style: style,
                icon: Icon(icon, size: 19),
                label: labelWidget,
              );
      case FarmButtonVariant.text:
        final style = TextButton.styleFrom(
          foregroundColor: foreground ?? colors.brandPrimary,
          backgroundColor: background,
          minimumSize: Size(0, minHeight),
          padding:
              padding ??
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        );
        button = icon == null
            ? TextButton(
                key: buttonKey,
                onPressed: onPressed,
                style: style,
                child: labelWidget,
              )
            : TextButton.icon(
                key: buttonKey,
                onPressed: onPressed,
                style: style,
                icon: Icon(icon, size: 18),
                label: labelWidget,
              );
    }

    return SizedBox(
      height: minHeight,
      width: expand ? double.infinity : null,
      child: button,
    );
  }
}

/// Compact rounded status/category pill.
class FarmPill extends StatelessWidget {
  const FarmPill({
    super.key,
    required this.label,
    this.icon,
    this.foreground,
    this.background,
    this.borderColor,
    this.labelStyle,
    this.padding = const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
  });

  final String label;
  final IconData? icon;
  final Color? foreground;
  final Color? background;
  final Color? borderColor;
  final TextStyle? labelStyle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fg = foreground ?? colors.brandPrimary;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background ?? colors.brandTint,
        borderRadius: BorderRadius.circular(10),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  labelStyle ??
                  Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon + single-line text row for product/shop metadata.
class FarmInfoRow extends StatelessWidget {
  const FarmInfoRow({
    super.key,
    required this.icon,
    required this.text,
    this.iconColor,
    this.textStyle,
    this.iconSize = 15,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.gap = 5,
  });

  final IconData icon;
  final String text;
  final Color? iconColor;
  final TextStyle? textStyle;
  final double iconSize;
  final int maxLines;
  final TextOverflow overflow;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            icon,
            size: iconSize,
            color: iconColor ?? colors.textMuted,
          ),
        ),
        SizedBox(width: gap),
        Expanded(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: overflow,
            style:
                textStyle ??
                Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.textMuted),
          ),
        ),
      ],
    );
  }
}

/// Empty-state block with a soft leaf icon badge and optional action.
class FarmEmptyState extends StatelessWidget {
  const FarmEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.actionKey,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FarmIconBadge(
              icon: icon,
              size: 60,
              iconSize: 30,
              radius: 18,
              background: colors.leafMist50,
              foreground: colors.brandPrimary,
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.textMuted, height: 1.45),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: FarmActionButton(
                  buttonKey: actionKey,
                  label: actionLabel!,
                  onPressed: onAction,
                  expand: false,
                  height: 50,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
