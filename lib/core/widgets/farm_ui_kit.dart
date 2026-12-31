import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n/l10n_ext.dart';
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

/// Shared surface for the app: a glass card with a soft green edge, large
/// radius, and a restrained ambient glow.
///
/// The card renders its own glass layer internally so screens keep a single
/// [FarmGlassSurface] only for standalone chrome/hero surfaces.
///
/// Dense scrollable lists should pass `blur: 0` to use the matte variant:
/// a flat solid surface, using [color] directly when provided, with no
/// gradient sheen, glow, or [BackdropFilter]. This avoids per-card blur cost
/// while scrolling and keeps list cards calm.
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
    this.blur = 14,
    this.glow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  /// Backdrop blur sigma. A value of `0` or less switches to the matte,
  /// unblurred surface used by dense catalog lists.
  final double blur;

  /// Paints a restrained brand-tinted glow around the surface.
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final matte = blur <= 0;
    final surfaceBase = matte ? colors.bgSurface : colors.glassSurface;
    final tint = color;
    final baseTint = matte
        ? (tint ?? surfaceBase)
        : tint == null
        ? surfaceBase
        : Color.alphaBlend(
            tint.withValues(alpha: isDark ? 0.72 : 0.64),
            surfaceBase,
          );
    final edge =
        borderColor ??
        (matte
            ? Color.lerp(
                colors.borderSubtle,
                colors.glassBorder,
                isDark ? 0.55 : 0.35,
              )!
            : Color.lerp(
                colors.glassBorder,
                colors.borderSubtle,
                isDark ? 0.25 : 0.55,
              )!);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: edge),
    );
    final glassGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: matte
          ? [
              Color.lerp(
                baseTint,
                colors.glassHighlight,
                isDark ? 0.03 : 0.08,
              )!,
              baseTint,
              Color.lerp(baseTint, colors.brandTint, isDark ? 0.05 : 0.08)!,
            ]
          : [
              Color.lerp(
                baseTint,
                colors.glassHighlight,
                isDark ? 0.22 : 0.30,
              )!,
              baseTint,
              Color.lerp(baseTint, colors.brandTint, isDark ? 0.10 : 0.14)!,
            ],
      stops: const [0, 0.45, 1],
    );

    Widget content = Ink(
      decoration: matte
          ? BoxDecoration(color: baseTint)
          : BoxDecoration(gradient: glassGradient),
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

    final cardBody = Card(
      margin: EdgeInsets.zero,
      color: Colors.transparent,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: shape,
      child: content,
    );

    Widget card = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: matte
          ? cardBody
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: cardBody,
            ),
    );

    if (!matte) {
      card = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: colors.shadowSoft,
              blurRadius: 18,
              offset: const Offset(0, 5),
            ),
            if (glow)
              BoxShadow(
                color: colors.glassGlow,
                blurRadius: 18,
                spreadRadius: 0.5,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: card,
      );
    }

    return margin == EdgeInsets.zero
        ? card
        : Padding(padding: margin, child: card);
  }
}

/// Page canvas behind app content. The paddy-field photo is painted full-bleed
/// under a theme-aware scrim and two very low-alpha radial halos so glass
/// surfaces always have depth to sit over. Uses no [BackdropFilter].
class FarmAmbientBackground extends StatelessWidget {
  const FarmAmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ColoredBox(
      key: const Key('farm_ambient_base'),
      color: colors.bgPage,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: IgnorePointer(
                child: Image.asset(
                  'assets/image.png',
                  key: const Key('farm_ambient_background_image'),
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.1),
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(
              child: IgnorePointer(
                child: ColoredBox(
                  key: const Key('farm_ambient_scrim'),
                  color: colors.backgroundScrim,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const Key('farm_ambient_glow_primary'),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.85, -0.95),
                      radius: 1.15,
                      colors: [
                        colors.ambientGlowPrimary,
                        colors.ambientGlowPrimary.withValues(alpha: 0),
                      ],
                      stops: const [0, 1],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const Key('farm_ambient_glow_secondary'),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.95, 0.75),
                      radius: 1.05,
                      colors: [
                        colors.ambientGlowSecondary,
                        colors.ambientGlowSecondary.withValues(alpha: 0),
                      ],
                      stops: const [0, 1],
                    ),
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Restrained blurred surface layered over the ambient canvas. Use for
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
    this.glow = true,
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

  /// Paints a restrained brand-tinted glow around the surface.
  final bool glow;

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

    // A brighter top-left reflection plus a soft bottom-right tint makes the
    // frosted pane read as glass over the paddy background in both themes.
    final glassGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(baseTint, colors.glassHighlight, isDark ? 0.22 : 0.34)!,
        baseTint,
        Color.lerp(baseTint, colors.brandTint, isDark ? 0.10 : 0.14)!,
      ],
      stops: const [0, 0.44, 1],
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
              left: 16,
              right: 16,
              child: IgnorePointer(
                child: Container(
                  height: 1.4,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(1.4),
                    gradient: LinearGradient(
                      colors: [
                        colors.glassHighlight.withValues(alpha: 0),
                        colors.glassHighlight.withValues(
                          alpha: isDark ? 0.85 : 1,
                        ),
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

    if (shadow || glow) {
      glass = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            if (shadow)
              BoxShadow(
                color: colors.shadowSoft,
                blurRadius: isDark ? 20 : 24,
                offset: Offset(0, isDark ? 6 : 8),
              ),
            if (glow)
              BoxShadow(
                color: colors.glassGlow,
                blurRadius: isDark ? 22 : 20,
                spreadRadius: 0.5,
                offset: const Offset(0, 2),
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

/// Full-bleed, compact paddy-backed hero with one primary action.
///
/// Blurs and tints the paddy canvas underneath with a translucent brand wash
/// so the photo remains visible while the supplied foreground stays readable.
/// The caller supplies the action button so contrast colors stay clear.
class FarmFullBleedHero extends StatelessWidget {
  const FarmFullBleedHero({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.badge,
    this.assetImage = 'assets/farmer.png',
    this.topPadding = 24,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  final Widget? badge;
  final String? assetImage;

  /// Space above the hero content. Callers extending the hero behind the
  /// status bar or floating chrome pass their full top clearance here.
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final start = isDark
        ? colors.heroStart
        : Color.lerp(colors.heroStart, colors.brandStrong, 0.35)!;
    final end = isDark
        ? colors.heroEnd
        : Color.lerp(colors.heroEnd, colors.brandStrong, 0.45)!;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                start.withValues(alpha: isDark ? 0.94 : 0.92),
                end.withValues(alpha: isDark ? 0.90 : 0.90),
              ],
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.85, -0.85),
                        radius: 0.95,
                        colors: [
                          colors.onHero.withValues(alpha: isDark ? 0.07 : 0.12),
                          colors.onHero.withValues(alpha: 0),
                        ],
                        stops: const [0, 1],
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
                      opacity: isDark ? 0.10 : 0.12,
                      child: Image.asset(assetImage!, width: 112, height: 112),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(18, topPadding, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: colors.onHero.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: colors.onHero.withValues(alpha: 0.24),
                            ),
                          ),
                          child: Icon(icon, color: colors.onHero, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (badge != null) ...[
                                badge!,
                                const SizedBox(height: 4),
                              ],
                              Text(
                                title,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(
                                      color: colors.onHero,
                                      fontSize: 21,
                                      fontWeight: FontWeight.w700,
                                      height: 1.22,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                subtitle,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: colors.onHero.withValues(
                                        alpha: 0.97,
                                      ),
                                      fontSize: 13,
                                      height: 1.36,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (action != null) ...[
                      const SizedBox(height: 14),
                      action!,
                    ],
                  ],
                ),
              ),
            ],
          ),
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

/// Tinted hero card used for the primary action on a screen.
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

/// Square icon-only button with a built-in tooltip/semantics label, used for
/// compact row actions such as the product-card buy button.
class FarmIconActionButton extends StatelessWidget {
  const FarmIconActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.buttonKey,
    this.size = 48,
    this.variant = FarmButtonVariant.primary,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Key? buttonKey;
  final double size;
  final FarmButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final Color background;
    final Color foreground;
    var side = BorderSide.none;
    switch (variant) {
      case FarmButtonVariant.primary:
        background = colors.brandPrimary;
        foreground = colors.onBrand;
      case FarmButtonVariant.soft:
        background = colors.brandTint;
        foreground = colors.brandStrong;
      case FarmButtonVariant.outline:
        background = Colors.transparent;
        foreground = colors.brandStrong;
        side = BorderSide(color: colors.borderSubtle, width: 1.2);
      case FarmButtonVariant.text:
        background = Colors.transparent;
        foreground = colors.brandStrong;
    }
    return SizedBox.square(
      dimension: size,
      child: FarmPressable(
        enabled: onPressed != null,
        child: IconButton(
          key: buttonKey,
          onPressed: onPressed,
          tooltip: tooltip,
          icon: Icon(icon, size: 22),
          style: IconButton.styleFrom(
            backgroundColor: background,
            foregroundColor: foreground,
            disabledBackgroundColor: variant == FarmButtonVariant.primary
                ? colors.borderSubtle
                : colors.leafMist50,
            disabledForegroundColor: colors.textMuted.withValues(alpha: 0.6),
            minimumSize: Size.square(size),
            maximumSize: Size.square(size),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: side,
            ),
          ),
        ),
      ),
    );
  }
}

/// Dedicated, copyable order-ID block. Shows the full stored `order_id` value
/// with tabular figures and wrapping instead of ellipsis, plus a 44dp copy
/// button that confirms with a snackbar.
class FarmOrderIdBlock extends StatelessWidget {
  const FarmOrderIdBlock({
    super.key,
    required this.orderId,
    this.label,
    this.copyButtonKey,
  });

  final String orderId;
  final String? label;
  final Key? copyButtonKey;

  Future<void> _copy(BuildContext context) async {
    final value = orderId.trim();
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Order ID copied', 'အော်ဒါ နံပါတ် ကူးယူပြီးပါပြီ'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final value = orderId.trim();
    if (value.isEmpty) return const SizedBox.shrink();
    final heading = label ?? context.tr('Order ID', 'အော်ဒါ နံပါတ်');
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 4, 2, 4),
      decoration: BoxDecoration(
        color: colors.leafSurfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  heading,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  softWrap: true,
                  overflow: TextOverflow.visible,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.textMain,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 2),
          SizedBox.square(
            dimension: 44,
            child: IconButton(
              key: copyButtonKey,
              tooltip: context.tr('Copy order ID', 'အော်ဒါ နံပါတ် ကူးယူရန်'),
              onPressed: () => _copy(context),
              padding: EdgeInsets.zero,
              iconSize: 18,
              style: IconButton.styleFrom(
                foregroundColor: colors.brandStrong,
                backgroundColor: Colors.transparent,
                minimumSize: const Size.square(44),
                maximumSize: const Size.square(44),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.copy_rounded),
            ),
          ),
        ],
      ),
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
