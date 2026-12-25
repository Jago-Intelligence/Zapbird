import 'package:flutter/material.dart';
import 'lesson.dart';
import 'lessons_more.dart';

const _save = LessonTip(
  'Paste this into lib/main.dart in your project and save. '
  'The phone updates in a moment.',
);

const _coreLessons = [
  Lesson(
    id: 'widgets',
    title: 'Widgets & Text',
    summary: 'A screen is a tree of widgets.',
    icon: Icons.widgets_outlined,
    blocks: [
      LessonText(
        'Everything on screen is a widget. Text shows words, Center puts '
        'its child in the middle and Scaffold gives a page its basic '
        'layout. build returns the widgets for a screen.',
      ),
      LessonCode(r'''
void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(body: Center(child: Text('Hello'))),
    );
  }
}'''),
      LessonPreview('widgets'),
      _save,
    ],
  ),
  Lesson(
    id: 'styling',
    title: 'Styling',
    summary: 'Colors, padding and rounded corners.',
    icon: Icons.brush_outlined,
    blocks: [
      LessonText(
        'Style text with TextStyle and boxes with BoxDecoration. Sizes are '
        'logical pixels, so they look the same on every phone.',
      ),
      LessonCode(r'''
Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: Colors.indigo,
    borderRadius: BorderRadius.circular(16),
  ),
  child: const Text(
    'Styled',
    style: TextStyle(color: Colors.white, fontSize: 24),
  ),
)'''),
      LessonPreview('styling'),
      LessonTip('Try fontSize 40, or fontWeight: FontWeight.bold.'),
    ],
  ),
  Lesson(
    id: 'layout',
    title: 'Layout',
    summary: 'Row, Column and Expanded.',
    icon: Icons.view_column_outlined,
    blocks: [
      LessonText(
        'Row lines widgets up sideways and Column stacks them. Expanded '
        'gives a child the space that is left over.',
      ),
      LessonCode(r'''
Row(
  children: [
    const Icon(Icons.star),
    const SizedBox(width: 8),
    const Expanded(child: Text('Takes the space left')),
    const Text('9'),
  ],
)'''),
      LessonPreview('layout'),
      LessonTip('Swap Row for Column to see the same widgets stacked.'),
    ],
  ),
  Lesson(
    id: 'state',
    title: 'Buttons & State',
    summary: 'Make the screen change when you tap.',
    icon: Icons.touch_app_outlined,
    blocks: [
      LessonText(
        'A StatefulWidget keeps values that change. Call setState after '
        'changing one and Flutter builds the screen again.',
      ),
      LessonCode(r'''
class Counter extends StatefulWidget {
  const Counter({super.key});

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: () => setState(() => count++),
      child: Text('Tapped $count times'),
    );
  }
}'''),
      LessonPreview('state'),
      LessonTip('Tap a few times, then change the label and save.'),
    ],
  ),
  Lesson(
    id: 'input',
    title: 'TextField',
    summary: 'Read what someone types.',
    icon: Icons.keyboard_outlined,
    blocks: [
      LessonText(
        'A TextEditingController holds the text of a TextField. Read it '
        'with controller.text, or listen with onChanged.',
      ),
      LessonCode(r'''
final name = TextEditingController();

Column(
  children: [
    TextField(
      controller: name,
      decoration: const InputDecoration(labelText: 'Your name'),
      onChanged: (_) => setState(() {}),
    ),
    Text('Hi ${name.text}'),
  ],
)'''),
      LessonPreview('input'),
      LessonTip('Dispose the controller in dispose() when you are done.'),
    ],
  ),
  Lesson(
    id: 'todo',
    title: 'Mini Todo List',
    summary: 'Put it together with a list.',
    icon: Icons.checklist_rounded,
    blocks: [
      LessonText(
        'ListView.builder builds only the rows on screen, so it stays fast '
        'with long lists. Change the list inside setState.',
      ),
      LessonCode(r'''
final todos = <String>['Learn widgets'];

ListView.builder(
  itemCount: todos.length,
  itemBuilder: (context, index) => ListTile(
    title: Text(todos[index]),
    trailing: IconButton(
      icon: const Icon(Icons.delete_outline),
      onPressed: () => setState(() => todos.removeAt(index)),
    ),
  ),
)'''),
      LessonPreview('todo'),
      LessonTip('Add a TextField and a button that calls todos.add.'),
    ],
  ),
  Lesson(
    id: 'icons',
    title: 'Icons',
    summary: 'Thousands of icons are built in.',
    icon: Icons.star_outline_rounded,
    blocks: [
      LessonText(
        'Icons.name gives an icon you can size and color. IconButton makes '
        'one tappable.',
      ),
      LessonCode(r'''
Row(
  children: [
    const Icon(Icons.favorite, color: Colors.red, size: 32),
    IconButton(
      icon: const Icon(Icons.share),
      onPressed: () {},
    ),
  ],
)'''),
      LessonPreview('icons'),
      LessonTip('Browse the names in your editor by typing Icons.'),
    ],
  ),
  Lesson(
    id: 'images',
    title: 'Images',
    summary: 'Show pictures from the web or your app.',
    icon: Icons.image_outlined,
    blocks: [
      LessonText(
        'Image.network loads a picture from a web address. ClipRRect rounds '
        'its corners and BoxFit decides how it fills the space.',
      ),
      LessonCode(r'''
ClipRRect(
  borderRadius: BorderRadius.circular(16),
  child: Image.network(
    'https://picsum.photos/400/240',
    width: 300,
    height: 180,
    fit: BoxFit.cover,
  ),
)'''),
      LessonPreview('images'),
      LessonTip('Try BoxFit.contain to see the whole picture.'),
    ],
  ),
  Lesson(
    id: 'navigation',
    title: 'Navigation',
    summary: 'Move between two screens.',
    icon: Icons.alt_route_rounded,
    blocks: [
      LessonText(
        'Navigator.push opens a new screen on top and Navigator.pop goes '
        'back. A screen is just another widget.',
      ),
      LessonCode(r'''
ElevatedButton(
  onPressed: () => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Second')),
        body: const Center(child: Text('Hi from page two')),
      ),
    ),
  ),
  child: const Text('Open'),
)'''),
      LessonPreview('navigation'),
      LessonTip('The back arrow in the app bar appears on its own.'),
    ],
  ),
  Lesson(
    id: 'switches',
    title: 'Switches & Sliders',
    summary: 'Let people choose a value.',
    icon: Icons.tune_rounded,
    blocks: [
      LessonText(
        'Switch gives on or off and Slider gives a number in a range. '
        'Both call onChanged with the new value, which you keep in state.',
      ),
      LessonCode(r'''
bool on = true;
double size = 24;

Column(
  children: [
    Switch(value: on, onChanged: (v) => setState(() => on = v)),
    Slider(
      value: size,
      min: 12,
      max: 48,
      onChanged: (v) => setState(() => size = v),
    ),
    Text('Hello', style: TextStyle(fontSize: size)),
  ],
)'''),
      LessonPreview('switches'),
      LessonTip('Use the switch to show or hide the Text.'),
    ],
  ),
  Lesson(
    id: 'cards',
    title: 'Cards & Lists',
    summary: 'Group content into tidy rows.',
    icon: Icons.view_agenda_outlined,
    blocks: [
      LessonText(
        'Card gives a raised, rounded box. ListTile lays out an icon, a '
        'title and a subtitle for you.',
      ),
      LessonCode(r'''
ListView(
  padding: const EdgeInsets.all(16),
  children: const [
    Card(
      child: ListTile(
        leading: Icon(Icons.bolt),
        title: Text('Hot reload'),
        subtitle: Text('See changes in a moment'),
      ),
    ),
    Card(
      child: ListTile(
        leading: Icon(Icons.phone_iphone),
        title: Text('Your phone'),
        subtitle: Text('Runs the real app'),
      ),
    ),
  ],
)'''),
      LessonPreview('cards'),
      LessonTip('Add trailing: Icon(Icons.chevron_right) to a ListTile.'),
    ],
  ),
  Lesson(
    id: 'animation',
    title: 'Animations',
    summary: 'Make changes glide instead of jump.',
    icon: Icons.animation_rounded,
    blocks: [
      LessonText(
        'AnimatedContainer animates between old and new values for you. '
        'Change a property inside setState and give it a duration.',
      ),
      LessonCode(r'''
bool big = false;

GestureDetector(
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
)'''),
      LessonPreview('animation'),
      LessonTip('Tap the box. Try a longer duration, like 1200 ms.'),
    ],
  ),
  Lesson(
    id: 'stack',
    title: 'Stack',
    summary: 'Put widgets on top of each other.',
    icon: Icons.layers_outlined,
    blocks: [
      LessonText(
        'Stack draws its children one over another. Positioned places a '
        'child by its distance from an edge, like a badge on a photo.',
      ),
      LessonCode(r'''
SizedBox(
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
        child: Text('Sunset', style: TextStyle(color: Colors.white)),
      ),
    ],
  ),
)'''),
      LessonPreview('stack'),
      LessonTip('Change bottom: 16 to top: 16 and watch the text jump.'),
    ],
  ),
  Lesson(
    id: 'grid',
    title: 'Grids',
    summary: 'Lay items out in rows and columns.',
    icon: Icons.grid_view_rounded,
    blocks: [
      LessonText(
        'GridView.count makes a grid with a fixed number of columns. Each '
        'child fills one cell.',
      ),
      LessonCode(r'''
GridView.count(
  crossAxisCount: 3,
  padding: const EdgeInsets.all(12),
  mainAxisSpacing: 8,
  crossAxisSpacing: 8,
  children: [
    for (var i = 1; i <= 6; i++)
      Container(
        decoration: BoxDecoration(
          color: Colors.blue.shade100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(child: Text('$i')),
      ),
  ],
)'''),
      LessonPreview('grid'),
      LessonTip('Set crossAxisCount to 2 for bigger cells.'),
    ],
  ),
  Lesson(
    id: 'choices',
    title: 'Checkboxes & Menus',
    summary: 'Tick boxes and pick from a list.',
    icon: Icons.checklist_rtl_rounded,
    blocks: [
      LessonText(
        'CheckboxListTile gives a labelled tick box. DropdownButton opens a '
        'menu of items. Both report the new value in onChanged.',
      ),
      LessonCode(r'''
bool agree = false;
String size = 'M';

Column(
  children: [
    CheckboxListTile(
      title: const Text('I agree'),
      value: agree,
      onChanged: (v) => setState(() => agree = v ?? false),
    ),
    DropdownButton<String>(
      value: size,
      items: [
        for (final v in ['S', 'M', 'L'])
          DropdownMenuItem(value: v, child: Text(v)),
      ],
      onChanged: (v) => setState(() => size = v ?? size),
    ),
  ],
)'''),
      LessonPreview('choices'),
      LessonTip('Add a fourth size, XL, to the list.'),
    ],
  ),
  Lesson(
    id: 'tabs',
    title: 'Tabs',
    summary: 'Switch between views with a tab bar.',
    icon: Icons.tab_rounded,
    blocks: [
      LessonText(
        'DefaultTabController connects a TabBar to a TabBarView. Swipe the '
        'view or tap a tab to move between them.',
      ),
      LessonCode(r'''
DefaultTabController(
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
)'''),
      LessonPreview('tabs'),
      LessonTip('The length must match the number of tabs and views.'),
    ],
  ),
  Lesson(
    id: 'gestures',
    title: 'Gestures',
    summary: 'Respond to taps, long presses and drags.',
    icon: Icons.pan_tool_alt_outlined,
    blocks: [
      LessonText(
        'GestureDetector wraps any widget and listens for touches. onPanUpdate '
        'reports how far a finger moved, so you can drag things around.',
      ),
      LessonCode(r'''
Offset pos = Offset.zero;

Transform.translate(
  offset: pos,
  child: GestureDetector(
    onTap: () => print('Tapped'),
    onLongPress: () => print('Long pressed'),
    onPanUpdate: (d) => setState(() => pos += d.delta),
    child: const CircleAvatar(radius: 32),
  ),
)'''),
      LessonPreview('gestures'),
      LessonTip('Add onDoubleTap to react to a double tap too.'),
    ],
  ),
];

/// Every lesson, in the order they are shown.
final lessons = <Lesson>[..._coreLessons, ...extraLessons];
