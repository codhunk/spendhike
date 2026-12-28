import 'package:flutter_test/flutter_test.dart';
import 'package:spendhike/models/app_models.dart';

void main() {
  group('formatCompactCurrency', () {
    test('keeps small amounts uncompressed', () {
      expect(formatCompactCurrency(850), '₹850.00');
    });

    test('compacts large values and preserves transaction signs', () {
      expect(formatCompactCurrency('+₹12345.00'), '+₹12.35K');
      expect(formatCompactCurrency('-₹1250000.00'), '-₹1.25M');
    });

    test('preserves already compact values', () {
      expect(formatCompactCurrency('₹1.2K'), '₹1.2K');
    });

    test('expands legacy K-formatted amounts below one thousand', () {
      expect(formatCompactCurrency('+₹0.85K'), '+₹850.00');
    });
  });

  test('dashboard compacts activity and site amounts without losing signs', () {
    final dashboard = DashboardModel.fromJson({
      'totalBalance': '₹12000.00',
      'activeSites': [
        {'amount': '₹12000.00'},
      ],
      'recentActivities': [
        {'amount': '+₹12000.00', 'type': 'RECEIVED'},
        {'amount': 25000, 'type': 'DEBIT'},
      ],
    });

    expect(dashboard.totalBalance, '₹12K');
    expect(dashboard.activeSites.single['amount'], '₹12K');
    expect(dashboard.recentActivities[0]['amount'], '+₹12K');
    expect(dashboard.recentActivities[1]['amount'], '-₹25K');
  });
}
