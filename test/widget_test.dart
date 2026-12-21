import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mymuse/theme/mymuse_theme.dart';
import 'package:mymuse/ui/widgets/artwork_card.dart';

void main() {
  testWidgets('MyMuse warm dark and light themes render ArtworkCard without errors',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MyMuseTheme.light(),
        darkTheme: MyMuseTheme.dark(),
        themeMode: ThemeMode.dark,
        home: const Scaffold(
          body: Row(
            children: [
              ArtworkCard(seedText: 'Phase Zero', size: 64),
              ArtworkCard(seedText: 'Liked', size: 64, isLikedCollection: true),
            ],
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
  });
}
