import 'package:flutter/material.dart';
import 'lesson_demos_more.dart';

/// The working version of a lesson's code. These are real widgets, so every
/// preview can be tapped, typed into and dragged.
Widget? lessonDemo(String id) => switch (id) {
  'widgets' => const _Hello(),
  'styling' => const _Styling(),
  'layout' => const _LayoutDemo(),
  'state' => const _Counter(),
  'input' => const _Input(),
  'todo' => const _Todo(),
  'icons' => const _Icons(),
  'images' => const _Images(),
  'navigation' => const _Navigation(),
  'switches' => const _Switches(),
  'cards' => const _Cards(),
  'animation' => const _Animation(),
  'stack' => const _StackDemo(),
  'grid' => const _GridDemo(),
  'choices' => const _Choices(),
  'tabs' => const _Tabs(),
  'gestures' => const _Gestures(),
  _ => moreLessonDemos[id]?.call(),
};

/// Draws a demo like a macOS window on a display: traffic lights, a title bar
/// and a thin outline, with the demo's own theme and navigator inside so pages
/// opened in it stay in it.
class LessonDemoFrame extends StatelessWidget {
  const LessonDemoFrame({
    super.key,
    required this.demo,
    this.title = 'Preview',
  });

  final Widget demo;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD0D0D0)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.white,
          child: Column(
            children: [
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFEDEDED),
                  border: Border(bottom: BorderSide(color: Color(0xFFD0D0D0))),
                ),
                child: Row(
                  children: [
                    for (final c in const [
                      Color(0xFFFF5F57),
                      Color(0xFFFEBC2E),
                      Color(0xFF28C840),
                    ])
                      Container(
                        width: 11,
                        height: 11,
                        margin: const EdgeInsets.only(right: 7),
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                        ),
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 50),
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF4D4D4D),
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Theme(
                  data: theme,
                  child: Navigator(
                    onGenerateRoute: (_) => MaterialPageRoute<void>(
                      builder: (_) =>
                          Scaffold(backgroundColor: Colors.white, body: demo),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hello extends StatelessWidget {
  const _Hello();

  @override
  Widget build(BuildContext context) => const Center(child: Text('Hello'));
}

class _Styling extends StatefulWidget {
  const _Styling();

  @override
  State<_Styling> createState() => _StylingState();
}

class _StylingState extends State<_Styling> {
  bool big = false;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => setState(() => big = !big),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: big ? Colors.deepOrange : Colors.indigo,
          borderRadius: BorderRadius.circular(big ? 32 : 16),
        ),
        child: Text(
          'Styled',
          style: TextStyle(color: Colors.white, fontSize: big ? 40 : 24),
        ),
      ),
    ),
  );
}

class _LayoutDemo extends StatefulWidget {
  const _LayoutDemo();

  @override
  State<_LayoutDemo> createState() => _LayoutDemoState();
}

class _LayoutDemoState extends State<_LayoutDemo> {
  bool row = true;

  @override
  Widget build(BuildContext context) {
    final children = [
      const Icon(Icons.star),
      const SizedBox(width: 8, height: 8),
      row
          ? const Expanded(child: Text('Takes the space left'))
          : const Text('Takes the space left'),
      const Text('9'),
    ];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 90,
            child: row ? Row(children: children) : Column(children: children),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => row = !row),
            child: Text(row ? 'Switch to Column' : 'Switch to Row'),
          ),
        ],
      ),
    );
  }
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: FilledButton(
      onPressed: () => setState(() => count++),
      child: Text('Tapped $count times'),
    ),
  );
}

class _Input extends StatefulWidget {
  const _Input();

  @override
  State<_Input> createState() => _InputState();
}

class _InputState extends State<_Input> {
  final name = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Your name'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Text('Hi ${name.text}'),
      ],
    ),
  );
}

class _Todo extends StatefulWidget {
  const _Todo();

  @override
  State<_Todo> createState() => _TodoState();
}

class _TodoState extends State<_Todo> {
  final todos = <String>['Learn widgets'];
  final text = TextEditingController();

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void add() {
    final value = text.text.trim();
    if (value.isEmpty) return;
    setState(() => todos.add(value));
    text.clear();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: text,
                decoration: const InputDecoration(hintText: 'New task'),
                onSubmitted: (_) => add(),
              ),
            ),
            IconButton(onPressed: add, icon: const Icon(Icons.add)),
          ],
        ),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: todos.length,
          itemBuilder: (context, index) => ListTile(
            title: Text(todos[index]),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => todos.removeAt(index)),
            ),
          ),
        ),
      ),
    ],
  );
}

class _Icons extends StatefulWidget {
  const _Icons();

  @override
  State<_Icons> createState() => _IconsState();
}

class _IconsState extends State<_Icons> {
  bool liked = true;
  bool shared = false;

  @override
  Widget build(BuildContext context) => Center(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          iconSize: 36,
          icon: Icon(
            liked ? Icons.favorite : Icons.favorite_border,
            color: Colors.red,
          ),
          onPressed: () => setState(() => liked = !liked),
        ),
        IconButton(
          icon: Icon(shared ? Icons.check : Icons.share),
          onPressed: () => setState(() => shared = !shared),
        ),
      ],
    ),
  );
}

class _Images extends StatefulWidget {
  const _Images();

  @override
  State<_Images> createState() => _ImagesState();
}

class _ImagesState extends State<_Images> {
  bool cover = true;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => setState(() => cover = !cover),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: Colors.black12,
          child: Image.network(
            'https://picsum.photos/400/240',
            width: 300,
            height: 160,
            fit: cover ? BoxFit.cover : BoxFit.contain,
            errorBuilder: (context, error, stack) => const SizedBox(
              width: 300,
              height: 160,
              child: Icon(Icons.image_outlined, size: 56, color: Colors.grey),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Navigation extends StatelessWidget {
  const _Navigation();

  @override
  Widget build(BuildContext context) => Center(
    child: ElevatedButton(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Second')),
            body: const Center(child: Text('Hi from page two')),
          ),
        ),
      ),
      child: const Text('Open'),
    ),
  );
}

class _Switches extends StatefulWidget {
  const _Switches();

  @override
  State<_Switches> createState() => _SwitchesState();
}

class _SwitchesState extends State<_Switches> {
  bool on = true;
  double size = 24;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Switch(value: on, onChanged: (v) => setState(() => on = v)),
      Slider(
        value: size,
        min: 12,
        max: 48,
        onChanged: (v) => setState(() => size = v),
      ),
      SizedBox(
        height: 56,
        child: Center(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: on ? 1 : 0,
            child: Text('Hello', style: TextStyle(fontSize: size)),
          ),
        ),
      ),
    ],
  );
}

class _Cards extends StatefulWidget {
  const _Cards();

  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  int? picked;

  @override
  Widget build(BuildContext context) {
    const rows = [
      (Icons.bolt, 'Hot reload', 'See changes in a moment'),
      (Icons.phone_iphone, 'Your phone', 'Runs the real app'),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (var i = 0; i < rows.length; i++)
          Card(
            color: picked == i ? Colors.blue.shade50 : null,
            child: ListTile(
              leading: Icon(rows[i].$1),
              title: Text(rows[i].$2),
              subtitle: Text(rows[i].$3),
              trailing: Icon(
                picked == i ? Icons.check_circle : Icons.chevron_right,
              ),
              onTap: () => setState(() => picked = picked == i ? null : i),
            ),
          ),
      ],
    );
  }
}

class _Animation extends StatefulWidget {
  const _Animation();

  @override
  State<_Animation> createState() => _AnimationState();
}

class _AnimationState extends State<_Animation> {
  bool big = false;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => setState(() => big = !big),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        width: big ? 220 : 100,
        height: 100,
        decoration: BoxDecoration(
          color: big ? Colors.teal : Colors.indigo,
          borderRadius: BorderRadius.circular(big ? 50 : 12),
        ),
      ),
    ),
  );
}

class _StackDemo extends StatefulWidget {
  const _StackDemo();

  @override
  State<_StackDemo> createState() => _StackDemoState();
}

class _StackDemoState extends State<_StackDemo> {
  bool liked = false;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 260,
      height: 150,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.indigo,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          const Positioned(
            left: 16,
            bottom: 16,
            child: Text(
              'Sunset',
              style: TextStyle(color: Colors.white, fontSize: 22),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              onPressed: () => setState(() => liked = !liked),
              icon: Icon(
                liked ? Icons.favorite : Icons.favorite_border,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _GridDemo extends StatefulWidget {
  const _GridDemo();

  @override
  State<_GridDemo> createState() => _GridDemoState();
}

class _GridDemoState extends State<_GridDemo> {
  int? picked;

  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 3,
    padding: const EdgeInsets.all(12),
    mainAxisSpacing: 8,
    crossAxisSpacing: 8,
    children: [
      for (var i = 0; i < 6; i++)
        GestureDetector(
          onTap: () => setState(() => picked = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: picked == i ? Colors.teal : Colors.blue.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                '${i + 1}',
                style: TextStyle(
                  fontSize: 22,
                  color: picked == i ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _Choices extends StatefulWidget {
  const _Choices();

  @override
  State<_Choices> createState() => _ChoicesState();
}

class _ChoicesState extends State<_Choices> {
  bool agree = false;
  String size = 'M';

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      CheckboxListTile(
        title: const Text('I agree'),
        value: agree,
        onChanged: (v) => setState(() => agree = v ?? false),
      ),
      Row(
        children: [
          const SizedBox(width: 16),
          const Text('Size'),
          const SizedBox(width: 16),
          DropdownButton<String>(
            value: size,
            items: [
              for (final v in const ['S', 'M', 'L'])
                DropdownMenuItem(value: v, child: Text(v)),
            ],
            onChanged: (v) => setState(() => size = v ?? size),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text(agree ? 'Ordered size $size' : 'Tick the box to order'),
      ),
    ],
  );
}

class _Tabs extends StatelessWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Column(
      children: [
        const TabBar(
          tabs: [
            Tab(text: 'Home'),
            Tab(text: 'Chat'),
            Tab(text: 'Me'),
          ],
        ),
        const Expanded(
          child: TabBarView(
            children: [
              Center(child: Icon(Icons.home, size: 48)),
              Center(child: Icon(Icons.chat_bubble, size: 48)),
              Center(child: Icon(Icons.person, size: 48)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Gestures extends StatefulWidget {
  const _Gestures();

  @override
  State<_Gestures> createState() => _GesturesState();
}

class _GesturesState extends State<_Gestures> {
  Offset pos = Offset.zero;
  String said = 'Drag, tap or long press the circle';

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        left: 12,
        top: 12,
        child: Text(said, style: const TextStyle(fontSize: 13)),
      ),
      Center(
        child: Transform.translate(
          offset: pos,
          child: GestureDetector(
            onTap: () => setState(() => said = 'Tapped'),
            onLongPress: () => setState(() => said = 'Long pressed'),
            onPanUpdate: (d) => setState(() {
              pos += d.delta;
              said = 'Dragging';
            }),
            child: const CircleAvatar(
              radius: 32,
              backgroundColor: Colors.deepPurple,
              child: Icon(Icons.pan_tool_alt, color: Colors.white),
            ),
          ),
        ),
      ),
    ],
  );
}
