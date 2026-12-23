import 'package:flutter_test/flutter_test.dart';
import 'package:resolution_gmtpc/main.dart';

void main() {
  testWidgets('ResolutionApp renders title', (WidgetTester tester) async {
    await tester.pumpWidget(const ResolutionApp());
    expect(find.text('PANEL ĐỘ PHÂN GIẢI'), findsOneWidget);
  });
}
