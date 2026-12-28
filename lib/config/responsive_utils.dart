import 'package:flutter/material.dart';

/// Screen breakpoints and lightweight responsive utilities for all screen sizes
/// (Small Mobile < 360, Standard Mobile 360-599, Tablet 600-899, Desktop >= 900).
/// Uses [MediaQuery.sizeOf] to avoid unnecessary widget rebuilds on keyboard/inset changes.
class ResponsiveUtils {
  /// Screen width helper (fast, only listens to size changes)
  static double widthOf(BuildContext context) => MediaQuery.sizeOf(context).width;

  /// Screen height helper
  static double heightOf(BuildContext context) => MediaQuery.sizeOf(context).height;

  /// Screen size categories
  static bool isCompact(BuildContext context) => widthOf(context) < 360;

  static bool isMobile(BuildContext context) => widthOf(context) < 600;

  static bool isStandardMobile(BuildContext context) {
    final w = widthOf(context);
    return w >= 360 && w < 600;
  }

  static bool isTablet(BuildContext context) {
    final w = widthOf(context);
    return w >= 600 && w < 900;
  }

  static bool isTabletOrWide(BuildContext context) => widthOf(context) >= 600;

  static bool isDesktop(BuildContext context) => widthOf(context) >= 900;

  /// Adaptive horizontal padding based on screen width
  static double getHorizontalPadding(BuildContext context) {
    final width = widthOf(context);
    if (width < 360) return 12.0;
    if (width < 600) return 16.0;
    if (width < 900) return 24.0;
    return 32.0;
  }

  /// Adaptive vertical padding based on screen width
  static double getVerticalPadding(BuildContext context) {
    final width = widthOf(context);
    if (width < 360) return 12.0;
    if (width < 600) return 16.0;
    return 24.0;
  }

  /// Adaptive page EdgeInsets
  static EdgeInsets getPagePadding(BuildContext context, {double bottomExtra = 0}) {
    final h = getHorizontalPadding(context);
    final v = getVerticalPadding(context);
    return EdgeInsets.fromLTRB(h, v, h, v + bottomExtra);
  }

  /// Adaptive card internal padding
  static EdgeInsets getCardPadding(BuildContext context) {
    final width = widthOf(context);
    if (width < 360) return const EdgeInsets.all(14.0);
    if (width < 600) return const EdgeInsets.all(18.0);
    return const EdgeInsets.all(24.0);
  }

  /// Adaptive grid column count
  static int getGridColumnCount(BuildContext context, {int minWidthPerColumn = 160}) {
    final width = widthOf(context);
    if (width < 340) return 1;
    if (width < 600) return 2;
    if (width < 900) return 3;
    return (width / minWidthPerColumn).floor().clamp(2, 4);
  }

  /// Adaptive font size multiplier
  static double getFontScale(BuildContext context) {
    final width = widthOf(context);
    if (width < 340) return 0.88;
    if (width < 380) return 0.94;
    if (width >= 1200) return 1.05;
    return 1.0;
  }

  /// Responsive value selector for mobile / tablet / desktop
  static T value<T>(
    BuildContext context, {
    required T mobile,
    T? compact,
    T? tablet,
    T? desktop,
  }) {
    final w = widthOf(context);
    if (w >= 900 && desktop != null) return desktop;
    if (w >= 600 && tablet != null) return tablet;
    if (w < 360 && compact != null) return compact;
    return mobile;
  }

  /// Responsive max dialog width
  static double getDialogWidth(BuildContext context, {double max = 520}) {
    final w = widthOf(context);
    return (w - 32).clamp(260.0, max);
  }

  /// Filter types enum / constants
  static const String filterAll = 'all';
  static const String filterReceived = 'received';
  static const String filterSpent = 'spent';

  /// Helper to test if a transaction matches the active filter
  static bool matchesFilter({
    required String filter,
    required String amountText,
    String? type, // 'INCOME', 'EXPENSE', 'CREDIT', 'DEBIT', etc.
  }) {
    if (filter == filterAll) return true;

    final trimmed = amountText.trim();
    final upperType = type?.toUpperCase();

    final isIncome = trimmed.startsWith('+') ||
        upperType == 'INCOME' ||
        upperType == 'CREDIT' ||
        upperType == 'RECEIVED';

    final isExpense = trimmed.startsWith('-') ||
        upperType == 'EXPENSE' ||
        upperType == 'DEBIT' ||
        upperType == 'SPENT';

    if (filter == filterReceived) {
      return isIncome || (!isExpense && !trimmed.startsWith('-'));
    }

    if (filter == filterSpent) {
      return isExpense || (!isIncome && trimmed.startsWith('-'));
    }

    return true;
  }
}
