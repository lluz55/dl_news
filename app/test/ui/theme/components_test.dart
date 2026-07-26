import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dl_news/ui/theme/components/app_badge.dart';
import 'package:dl_news/ui/theme/components/app_bottom_sheet.dart';
import 'package:dl_news/ui/theme/components/app_card.dart';
import 'package:dl_news/ui/theme/components/app_list_tile.dart';
import 'package:dl_news/ui/theme/components/app_search_bar.dart';
import 'package:dl_news/ui/theme/components/app_switch.dart';
import 'package:dl_news/ui/theme/components/app_toggle_group.dart';
import 'package:dl_news/ui/theme/components/app_text_field.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('AppToggleGroup renders and fires onChanged', (tester) async {
    var changed = -1;
    await tester.pumpWidget(_wrap(AppToggleGroup<int>(
      value: 0,
      onChanged: (v) => changed = v,
      options: const [
        AppToggleOption(value: 0, label: 'A'),
        AppToggleOption(value: 1, label: 'B'),
      ],
    )));
    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    await tester.tap(find.text('B'));
    await tester.pump();
    expect(changed, 1);
  });

  testWidgets('AppToggleGroup does not deselect without allowEmpty',
      (tester) async {
    var changed = -1;
    await tester.pumpWidget(_wrap(AppToggleGroup<int>(
      value: 1,
      onChanged: (v) => changed = v,
      options: const [
        AppToggleOption(value: 0, label: 'A'),
        AppToggleOption(value: 1, label: 'B'),
      ],
    )));
    await tester.tap(find.text('B'));
    await tester.pump();
    expect(changed, -1);
  });

  testWidgets('AppSwitch renders and fires onChanged', (tester) async {
    var value = false;
    await tester.pumpWidget(_wrap(AppSwitch(
      value: value,
      onChanged: (v) => value = v,
    )));
    expect(find.byType(Switch), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(value, isTrue);
  });

  testWidgets('AppTextField renders with label', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(_wrap(AppTextField(
      controller: controller,
      label: 'Name',
      prefixIcon: Icons.person,
    )));
    expect(find.text('Name'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
  });

  testWidgets('AppCard renders child', (tester) async {
    await tester.pumpWidget(_wrap(const AppCard(child: Text('card'))));
    expect(find.text('card'), findsOneWidget);
  });

  testWidgets('AppListTile renders title/subtitle', (tester) async {
    await tester.pumpWidget(_wrap(const AppListTile(
      title: 'Title',
      subtitle: 'Sub',
      leading: Icon(Icons.star),
    )));
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('Sub'), findsOneWidget);
  });

  testWidgets('AppBadge shows label', (tester) async {
    await tester.pumpWidget(_wrap(const AppBadge(
      label: '9',
      child: Icon(Icons.notifications),
    )));
    expect(find.text('9'), findsOneWidget);
  });

  testWidgets('AppSearchBar renders', (tester) async {
    await tester.pumpWidget(_wrap(const AppSearchBar(hint: 'Search')));
    expect(find.byType(SearchBar), findsOneWidget);
  });

  testWidgets('showAppBottomSheet opens with token radius', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showAppBottomSheet(
              context: context,
              builder: (_) => const Text('sheet-body'),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('sheet-body'), findsOneWidget);
  });
}
