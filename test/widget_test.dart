import 'package:flutter_test/flutter_test.dart';
import 'package:kibice_zuzla/format.dart';
import 'package:kibice_zuzla/models.dart';

void main() {
  test('rodzaj raportu odczytuje się z kodu', () {
    expect(ReportKind.fromCode('rain'), ReportKind.rain);
    expect(ReportKind.fromCode('nieznany'), ReportKind.other);
  });

  test('czas względny', () {
    expect(timeAgo(DateTime.now()), 'przed chwilą');
    expect(
        timeAgo(DateTime.now().subtract(const Duration(minutes: 5))), '5 min temu');
  });

  test('odznaka z nieznaną ikoną dostaje domyślną', () {
    final b = FanBadge.fromMap(
        {'code': 'x', 'name': 'X', 'description': 'd', 'icon': 'nie_ma'});
    expect(b.name, 'X');
    expect(b.iconData, isNotNull);
  });
}
