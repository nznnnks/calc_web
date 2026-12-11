import 'package:material_ui/material_ui.dart';

/// Режим адаптивной раскладки, определяемый шириной окна.
///
/// Каждому режиму соответствует собственное поведение интерфейса:
///   mobile  (< 768)  — одна колонка, нижняя навигация, списки карточками;
///   tablet  (768)    — боковая навигация, две колонки в сетках;
///   desktop (1280)   — таблицы вместо карточек, подписи в навигации;
///   wide    (1920)   — содержимое ограничено по ширине.
enum ScreenSize { mobile, tablet, desktop, wide }

/// Адаптивные пороги интерфейса в логических пикселях.
///
/// [mobile] — нижняя граница целевого диапазона (узкий телефон);
/// [tablet] — переход к боковой навигации и двухколоночным сеткам;
/// [desktop] — переход к таблицам и развёрнутой навигации с подписями;
/// [wide] — ограничение ширины содержимого.
abstract final class Breakpoints {
  static const double mobile = 360;
  static const double tablet = 768;
  static const double desktop = 1280;
  static const double wide = 1920;

  static ScreenSize of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= wide) return ScreenSize.wide;
    if (width >= desktop) return ScreenSize.desktop;
    if (width >= tablet) return ScreenSize.tablet;
    return ScreenSize.mobile;
  }
}

extension ScreenSizeLayout on ScreenSize {
  bool get isMobile => this == ScreenSize.mobile;

  bool get usesSideNavigation => this != ScreenSize.mobile;

  /// Табличное представление списков вместо карточек.
  bool get usesTables => this == ScreenSize.desktop || this == ScreenSize.wide;

  /// Развёрнутая навигация с подписями.
  bool get usesNavigationLabels =>
      this == ScreenSize.desktop || this == ScreenSize.wide;

  int get statColumns => switch (this) {
    ScreenSize.mobile => 1,
    ScreenSize.tablet => 2,
    ScreenSize.desktop => 4,
    ScreenSize.wide => 4,
  };

  EdgeInsets get padding => switch (this) {
    ScreenSize.mobile => const EdgeInsets.all(12),
    ScreenSize.tablet => const EdgeInsets.all(16),
    ScreenSize.desktop => const EdgeInsets.all(24),
    ScreenSize.wide => const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
  };

  /// На экране от 1920 пикселей содержимое не растягивается на всю ширину.
  double get contentMaxWidth => switch (this) {
    ScreenSize.wide => 1600,
    _ => double.infinity,
  };

  double get formMaxWidth => switch (this) {
    ScreenSize.mobile => 420,
    ScreenSize.tablet => 460,
    ScreenSize.desktop => 480,
    ScreenSize.wide => 480,
  };

  /// Отступы содержимого с дополнительными полями по краям на экране
  /// от 1920 пикселей, чтобы содержимое не растягивалось на всю ширину.
  EdgeInsets insets(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = this == ScreenSize.wide
        ? ((width - 1600) / 2).clamp(0.0, double.infinity).toDouble()
        : padding.horizontal;
    return EdgeInsets.symmetric(
      horizontal: horizontal,
      vertical: padding.vertical,
    );
  }
}

/// Ограничивает и центрирует содержимое на широких экранах.
class ResponsiveWidth extends StatelessWidget {
  final Widget child;
  const ResponsiveWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final size = Breakpoints.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: size.contentMaxWidth),
        child: child,
      ),
    );
  }
}

/// Ограничивает содержимое по ширине и добавляет адаптивные отступы.
class ResponsiveContent extends StatelessWidget {
  final Widget child;
  const ResponsiveContent({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      Padding(padding: Breakpoints.of(context).insets(context), child: child);
}
