import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendhike/models/app_models.dart';
import 'package:spendhike/screens/reports/reports_screen.dart';

ReportModel reportWith({
  List<Map<String, dynamic>> categories = const [],
  List<Map<String, dynamic>> breakdown = const [],
}) => ReportModel(
  totalIncome: '₹0.00',
  totalExpenses: '₹0.00',
  incomeTrend: '0.0%',
  expenseTrend: '0.0%',
  categories: categories,
  transactionBreakdown: breakdown,
  forecast: const {},
);

void main() {
  Future<void> showReport(
    WidgetTester tester,
    ReportModel report, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReportsScreen(reportLoader: () async => report)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty reports show no sample categories or rows', (
    tester,
  ) async {
    await showReport(tester, reportWith());
    expect(find.text('No expenses recorded yet'), findsOneWidget);
    expect(find.text('No transactions for this filter'), findsOneWidget);
    expect(find.text('Labour Costs'), findsNothing);
  });

  testWidgets('chart and breakdown render supplied transaction totals', (
    tester,
  ) async {
    await showReport(
      tester,
      reportWith(
        categories: [
          {'category': 'MATERIAL', 'total': 125.5, 'count': 1},
        ],
        breakdown: [
          {
            'category': 'MATERIAL',
            'type': 'EXPENSE',
            'amount': 125.5,
            'count': 1,
          },
          {'category': 'OTHER', 'type': 'INCOME', 'amount': 50, 'count': 1},
        ],
      ),
    );
    expect(find.text('Material'), findsWidgets);
    expect(find.text('₹125.50'), findsWidgets);
    expect(find.text('-₹125.50'), findsOneWidget);
    expect(find.text('+₹50.00'), findsOneWidget);
    expect(find.text('No expenses recorded yet'), findsNothing);
    await tester.ensureVisible(find.text('Received (+)'));
    await tester.tap(find.text('Received (+)'));
    await tester.pumpAndSettle();
    expect(find.text('+₹50.00'), findsOneWidget);
    expect(find.text('-₹125.50'), findsNothing);
    await tester.tap(find.text('Spent (-)'));
    await tester.pumpAndSettle();
    expect(find.text('-₹125.50'), findsOneWidget);
    expect(find.text('+₹50.00'), findsNothing);
  });

  testWidgets('desktop report header fits with live report sections', (
    tester,
  ) async {
    await showReport(tester, reportWith(), size: const Size(1280, 900));
    expect(find.text('No expenses recorded yet'), findsOneWidget);
    expect(find.text('No transactions for this filter'), findsOneWidget);
  });
}
