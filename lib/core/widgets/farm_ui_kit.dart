import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Gives any tappable control a subtle press-down scale and light haptic so
/// buttons feel responsive. Uses [Listener] so it never competes with the
/// child's tap/InkWell gesture recognizers.
class FarmPressable extends StatefulWidget {
  const FarmPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.97,
    this.haptic = true,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;
  final bool haptic;

  @override
  State<FarmPressable> createState() => _FarmPressableState();
}

class _FarmPressableState extends State<FarmPressable> {
  bool _down = false;

  void _setDown(bool value) {
    if (!widget.enabled || _down == value) return;
    setState(() => _down = value);
  }

  @override
  void didUpdateWidget(covariant FarmPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _down) _down = false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        if (!widget.enabled) return;
        _setDown(true);
        if (widget.haptic) {
          HapticFeedback.selectionClick();
        }
      },
      onPointerUp: (_) => _setDown(false),
      onPointerCancel: (_) => _setDown(false),
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1,
        duration: Duration(milliseconds: _down ? 80 : 150),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Two-option language switch (My / Eng) with an animated sliding thumb.
class FarmLanguageToggle extends StatefulWidget {
  const FarmLanguageToggle({
    super.key,
    required this.localeCode,
    required this.onChanged,
    this.expand = false,
    this.height = 44,
    this.width = 104,
  });

  final String localeCode;
  final ValueChanged<String> onChanged;
  final bool expand;
  final double height;
  final double width;

  @override
  State<FarmLanguageToggle> createState() => _FarmLanguageToggleState();
}

class _FarmLanguageToggleState extends State<FarmLanguageToggle> {
  double? _tapX;

  bool get _isMyanmar => widget.localeCode == 'my';

  void _selectAt(double x, double width) {
    final halfway = width / 2;
    // A tap on the middle divider flips to the other language instead of
    // feeling unresponsive.
    final next = (x - halfway).abs() < 4
        ? (_isMyanmar ? 'en' : 'my')
        : (x < halfway ? 'my' : 'en');
    if (next != widget.localeCode) {
      HapticFeedback.selectionClick();
      widget.onChanged(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      label: context.isMyanmarLabel ? 'မြန်မာ / English' : 'My / Eng',
      child: FarmPressable(
        pressedScale: 0.96,
        haptic: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = widget.expand
                ? constraints.maxWidth
                : constraints.constrainWidth(widget.width);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _tapX = details.localPosition.dx,
              onTapUp: (details) {
                final x = _tapX ?? details.localPosition.dx;
                _tapX = null;
                _selectAt(x, width);
              },
              onTapCancel: () => _tapX = null,
              child: SizedBox(
                width: width,
                height: widget.height,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: colors.leafMist50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.borderSubtle),
                  ),
                  child: Stack(
                    children: [
                      AnimatedAlign(
                        alignment: _isMyanmar
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        child: FractionallySizedBox(
                          widthFactor: 0.5,
                          heightFactor: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              color: colors.brandPrimary,
                              borderRadius: BorderRadius.circular(11),
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadowSoft,
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          _LanguageSegment(
                            label: 'My',
                            selected: _isMyanmar,
                            height: widget.height - 6,
                          ),
                          _LanguageSegment(
                            label: 'Eng',
                            selected: !_isMyanmar,
                            height: widget.height - 6,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

extension on BuildContext {
  bool get isMyanmarLabel =>
      Localizations.maybeLocaleOf(this)?.languageCode == 'my';
}

class _LanguageSegment extends StatelessWidget {
  const _LanguageSegment({
    required this.label,
    required this.selected,
    required this.height,
  });

  final String label;
  final bool selected;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Expanded(
      child: SizedBox(
        height: height,
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            style: TextStyle(
              color: selected ? colors.onBrand : colors.brandStrong,
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              letterSpacing: selected ? 0.2 : 0,
            ),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }
}

/// Shared surface for the app: a glass card with a soft green edge and large
/// radius. The card renders its own glass layer internally so screens keep a
/// single [FarmGlassSurface] only for standalone chrome/hero surfaces.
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = color;
    final baseTint = tint == null
        ? colors.glassSurface
        : Color.alphaBlend(
            tint.withValues(alpha: isDark ? 0.72 : 0.64),
            colors.glassSurface,
          );
    final edge =
        borderColor ??
        Color.lerp(
          colors.glassBorder,
          colors.borderSubtle,
          isDark ? 0.25 : 0.55,
        )!;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: edge),
    );
    final glassGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(baseTint, colors.glassHighlight, isDark ? 0.36 : 0.48)!,
        baseTint,
        Color.lerp(baseTint, colors.brandTint, isDark ? 0.14 : 0.18)!,
      ],
      stops: const [0, 0.42, 1],
    );

    Widget content = Ink(
      decoration: BoxDecoration(gradient: glassGradient),
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : FarmPressable(
              pressedScale: 0.985,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(radius),
                child: Padding(padding: padding, child: child),
              ),
            ),
    );

    Widget card = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Card(
          margin: EdgeInsets.zero,
          color: Colors.transparent,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: shape,
          child: content,
        ),
      ),
    );

    card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: colors.shadowSoft,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: card,
    );

    return margin == EdgeInsets.zero
        ? card
        : Padding(padding: margin, child: card);
  }
}

/// Root backdrop with soft ambient radial lights. Place behind glass surfaces
/// so dark-mode cards pick up a subtle mint/amber glow without hurting contrast.
class FarmAmbientBackground extends StatelessWidget {
  const FarmAmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(colors.bgPage, colors.ambientGlowA, 0.48) ??
                colors.bgPage,
            colors.bgPage,
            Color.lerp(colors.bgPage, colors.ambientGlowB, 0.28) ??
                colors.bgPage,
          ],
          stops: const [0, 0.42, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: Stack(
              children: [
                Positioned(
                  top: -110,
                  right: -96,
                  child: _AmbientGlow(color: colors.ambientGlowA, size: 320),
                ),
                Positioned(
                  top: 260,
                  left: -130,
                  child: _AmbientGlow(color: colors.ambientGlowB, size: 300),
                ),
                if (isDark)
                  Positioned(
                    bottom: -90,
                    right: -80,
                    child: _AmbientGlow(
                      color: colors.ambientGlowA.withValues(alpha: 0.72),
                      size: 280,
                    ),
                  ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientGlow extends StatelessWidget {
  const _AmbientGlow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color,
            color.withValues(alpha: color.a * 0.45),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.52, 1],
        ),
      ),
    );
  }
}

/// Translucent blurred surface layered over [FarmAmbientBackground]. Use for
/// floating chrome and hero-adjacent cards; dense lists should keep using
/// [FarmCard] for contrast.
class FarmGlassSurface extends StatelessWidget {
  const FarmGlassSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.radius = FarmLayout.radiusHero,
    this.blur = 18,
    this.tintColor,
    this.borderColor,
    this.onTap,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final double blur;
  final Color? tintColor;
  final Color? borderColor;
  final VoidCallback? onTap;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseTint = tintColor ?? colors.glassSurface;
    final edge = borderColor ?? colors.glassBorder;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: edge, width: 1),
    );

    // A top-left specular wash gives the surface a deliberate glass edge
    // instead of looking like a flat translucent card.
    final glassGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(baseTint, colors.glassHighlight, isDark ? 0.42 : 0.55)!,
        baseTint,
        Color.lerp(baseTint, colors.brandTint, isDark ? 0.16 : 0.22)!,
      ],
      stops: const [0, 0.42, 1],
    );

    Widget surface = Material(
      color: Colors.transparent,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: glassGradient,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: edge, width: 1),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 18,
              right: 18,
              child: IgnorePointer(
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(1),
                    gradient: LinearGradient(
                      colors: [
                        colors.glassHighlight.withValues(alpha: 0),
                        colors.glassHighlight,
                        colors.glassHighlight.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (onTap == null)
              Padding(padding: padding, child: child)
            else
              FarmPressable(
                pressedScale: 0.985,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(radius),
                  child: Padding(padding: padding, child: child),
                ),
              ),
          ],
        ),
      ),
    );

    Widget glass = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: surface,
      ),
    );

    if (shadow) {
      glass = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: colors.shadowSoft,
              blurRadius: 26,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: colors.brandStrong.withValues(alpha: isDark ? 0.12 : 0.08),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: glass,
      );
    }

    return margin == EdgeInsets.zero
        ? glass
        : Padding(padding: margin, child: glass);
  }
}

/// Full-bleed editorial hero with gradient, ambient highlights and one primary
/// action. The caller supplies the action button so contrast colors stay clear.
class FarmFullBleedHero extends StatelessWidget {
  const FarmFullBleedHero({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.badge,
    this.assetImage = 'assets/farmer.png',
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  final Widget? badge;
  final String? assetImage;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colors.heroStart, colors.heroEnd],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -72,
              right: -56,
              child: IgnorePointer(
                child: Container(
                  width: 232,
                  height: 232,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        colors.onHero.withValues(alpha: isDark ? 0.20 : 0.16),
                        colors.onHero.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (assetImage != null)
              Positioned(
                right: 4,
                bottom: 4,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: isDark ? 0.12 : 0.16,
                    child: Image.asset(assetImage!, width: 132, height: 132),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: colors.onHero.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: colors.onHero.withValues(alpha: 0.24),
                          ),
                        ),
                        child: Icon(icon, color: colors.onHero, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (badge != null) ...[
                              badge!,
                              const SizedBox(height: 6),
                            ],
                            Text(
                              title,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: colors.onHero,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                    height: 1.25,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              subtitle,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colors.onHero.withValues(
                                      alpha: 0.86,
                                    ),
                                    fontSize: 13.5,
                                    height: 1.42,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (action != null) ...[const SizedBox(height: 20), action!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Visible, accessible back control for pushed screens. Falls back to a safe
/// no-op when the screen is rendered without a route below it.
class FarmBackButton extends StatelessWidget {
  const FarmBackButton({super.key, this.onPressed, this.tooltip, this.color});

  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return IconButton(
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      tooltip: tooltip ?? MaterialLocalizations.of(context).backButtonTooltip,
      icon: Icon(Icons.arrow_back_rounded, color: color ?? colors.textMain),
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
    final accent = accentColor ?? colors.brandStrong;
    final badgeBackground = iconBackground ?? colors.brandPrimary;
    final badgeForeground = iconForeground ?? colors.onBrand;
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
                background: badgeBackground,
                foreground: badgeForeground,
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
        color: foreground ?? colors.brandStrong,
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
          foreground: iconColor ?? colors.brandStrong,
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
    final tone = color ?? colors.brandStrong;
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
          foregroundColor: foreground ?? colors.onBrand,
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
          foregroundColor: foreground ?? colors.brandStrong,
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
          foregroundColor: foreground ?? colors.brandStrong,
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
          foregroundColor: foreground ?? colors.brandStrong,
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
      child: FarmPressable(enabled: onPressed != null, child: button),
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
    final fg = foreground ?? colors.brandStrong;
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
              foreground: colors.brandStrong,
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
