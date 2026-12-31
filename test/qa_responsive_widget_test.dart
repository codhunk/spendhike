import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendhike/config/responsive_utils.dart';

// Supplemental MOB-02 coverage: breakpoint behavior in a widget test.
// This does not replace the documented physical-device matrix.
void main() {
  for (final (width, compact, tablet, desktop, padding) in [
    (320.0, true, false, false, 12.0),
    (360.0, false, false, false, 16.0),
    (600.0, false, true, false, 24.0),
    (900.0, false, false, true, 32.0),
  ]) {
    testWidgets('MOB-02 responsive breakpoint at $width px', (tester) async {
      late bool actualCompact;
      late bool actualTablet;
      late bool actualDesktop;
      late double actualPadding;
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 800)),
          child: Builder(builder: (context) {
            actualCompact = ResponsiveUtils.isCompact(context);
            actualTablet = ResponsiveUtils.isTablet(context);
            actualDesktop = ResponsiveUtils.isDesktop(context);
            actualPadding = ResponsiveUtils.getHorizontalPadding(context);
            return const SizedBox.shrink();
          }),
        ),
      ));
      expect(actualCompact, compact);
      expect(actualTablet, tablet);
      expect(actualDesktop, desktop);
      expect(actualPadding, padding);
    });
  }
}
