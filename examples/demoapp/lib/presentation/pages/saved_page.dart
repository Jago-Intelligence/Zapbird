import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../../core/theme/palette.dart';
import '../../domain/entities/chat_mode.dart';
import '../../domain/entities/conversation.dart';
import '../state/auth_controller.dart';
import '../state/saved_controller.dart';
import '../widgets/avatar.dart';
import '../widgets/pill_tabs.dart';
import '../widgets/round_icon_button.dart';
import '../widgets/saved_card.dart';
import '../widgets/settings_sheet.dart';

class SavedPage extends StatelessWidget {
  const SavedPage({super.key, required this.onOpen});

  final ValueChanged<Conversation> onOpen;

  @override
  Widget build(BuildContext context) {
    final saved = context.watch<SavedController>();
    final email = context.read<AuthController>().user?.email ?? '';
    final items = saved.visible;
    return CupertinoPageScaffold(
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: const Text('Saved'),
            automaticallyImplyLeading: false,
            backgroundColor: context.palette.background,
            border: null,
            leading: RoundIconButton(
              icon: CupertinoIcons.line_horizontal_3,
              size: 38,
              onTap: () => showSettingsSheet(context, email),
            ),
            trailing: Avatar(email: email, size: 38),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: CupertinoSearchTextField(
                placeholder: 'Search',
                onChanged: saved.search,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: PillTabs<ChatMode?>(
                labels: const ['All', 'Goal', 'Task'],
                values: const [null, ChatMode.goal, ChatMode.task],
                selected: saved.filter,
                onChanged: saved.filterBy,
              ),
            ),
          ),
          if (items.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('Nothing saved yet')),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) => SavedCard(
                  key: ValueKey(items[index].id),
                  conversation: items[index],
                  expanded: saved.expanded == items[index].id,
                  onToggle: () => saved.toggle(items[index].id),
                  onOpen: () => onOpen(items[index]),
                  onDelete: () => saved.remove(items[index].id),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
