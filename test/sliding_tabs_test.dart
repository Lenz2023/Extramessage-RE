import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yishijie_comm/ui/home_shell.dart';

void main() {
  testWidgets('drag tabs both ways, keep position and tap', (t) async {
    int current = 0;
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, refresh) {
            void select(int i) => refresh(() => current = i);
            return Scaffold(
              body: ContactTabPages(
                index: current,
                onPageChanged: select,
                pages: [
                  ListView.builder(
                    controller: controller,
                    itemCount: 80,
                    itemBuilder: (_, i) => Text('row $i'),
                  ),
                  const Center(child: Text('posts')),
                  const Center(child: Text('profile')),
                ],
              ),
              bottomNavigationBar: SlidingTabBar(
                onPreview: select,
                onFinish: () {},
                child: BottomNavigationBar(
                  currentIndex: current,
                  onTap: select,
                  items: [
                    for (final label in ['消息', '动态', '我的'])
                      BottomNavigationBarItem(
                        icon: const Icon(Icons.star),
                        label: label,
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    controller.jumpTo(250);
    await t.pumpAndSettle();
    final a = t.getCenter(find.text('消息')),
        b = t.getCenter(find.text('动态')),
        c = t.getCenter(find.text('我的'));
    final finger = await t.startGesture(a);
    await finger.moveTo(b);
    await t.pump();
    expect(current, 1);
    await finger.moveTo(c);
    await t.pump(const Duration(milliseconds: 45));
    expect(current, 2);
    await finger.moveTo(a);
    await t.pump();
    expect(current, 0);
    await finger.up();
    await t.pumpAndSettle();
    expect(controller.offset, 250);
    await t.tap(find.text('我的'));
    await t.pumpAndSettle();
    expect(current, 2);

    // Horizontal swipe on page body smoothly navigates back to tab 1 -> tab 0
    await t.fling(find.byType(PageView), const Offset(350, 0), 1200);
    await t.pumpAndSettle();
    expect(current, 1);
    await t.fling(find.byType(PageView), const Offset(350, 0), 1200);
    await t.pumpAndSettle();
    expect(current, 0);
    expect(controller.offset, 250);
  });
}
