import 'package:duha_app/models/task.dart';
import 'package:duha_app/screens/task_detail_screen.dart';
import 'package:duha_app/services/repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/harness.dart';

void main() {
  testWidgets('dodavanje u plan dana iz detalja zadatka', (t) async {
    await tall(t);
    final h = await Harness.create();
    final id = h.repo.createTask(const TaskItem(id: '', projectId: 'p_a', title: 'Mlijeko', createdBy: 'a'), 'Amra');
    await t.pumpWidget(
      h.app(
        home: TaskDetailScreen(projectId: 'p_a', taskId: id),
      ),
    );
    await settle(t);
    await t.tap(find.text('U plan dana'));
    await settle(t);
    final profile = (await h.db.collection('users').doc('a').get()).data()!;
    expect((profile['myDay'] as Map)['tasks'], ['p_a/$id']);
    expect(find.text('U planu dana'), findsOneWidget);
    expect(find.textContaining('je u planu za danas'), findsOneWidget);
  });
}
