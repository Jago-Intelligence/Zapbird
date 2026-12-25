import 'package:flutter/material.dart';
import 'lesson.dart';

/// More lessons. Each one has a working demo of the same name.
final extraLessons = <Lesson>[
  Lesson(
    id: 'align',
    title: 'Alignment',
    summary: 'Spread widgets with mainAxisAlignment.',
    icon: Icons.align_horizontal_left_rounded,
    blocks: [
      LessonText(
        'Row and Column place their children with mainAxisAlignment along their direction. Pick start, center, end or the space options.',
      ),
      LessonCode(r'''
Row(
  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
  children: [box1, box2, box3],
)'''),
      LessonPreview('align'),
      LessonTip('Choose spaceBetween to push the first and last to the edges.'),
    ],
  ),
  Lesson(
    id: 'padding',
    title: 'Padding',
    summary: 'Add breathing room inside a box.',
    icon: Icons.padding_rounded,
    blocks: [
      LessonText(
        'Padding adds empty space around a child. EdgeInsets.all uses the same on every side; symmetric and only target some sides.',
      ),
      LessonCode(r'''
Container(
  padding: const EdgeInsets.all(16),
  child: const Text('Padded'),
)'''),
      LessonPreview('padding'),
      LessonTip(
        'Use EdgeInsets.symmetric(horizontal: 24) for side space only.',
      ),
    ],
  ),
  Lesson(
    id: 'spacer',
    title: 'Spacer',
    summary: 'Push widgets apart in a Row.',
    icon: Icons.space_bar_rounded,
    blocks: [
      LessonText(
        'Spacer is an empty Expanded. Put one between two widgets and it pushes them to opposite ends. Two spacers share the room equally.',
      ),
      LessonCode(r'''
Row(
  children: const [
    Text('Left'),
    Spacer(),
    Text('Right'),
  ],
)'''),
      LessonPreview('spacer'),
      LessonTip('Give a Spacer flex: 2 to make it twice as large.'),
    ],
  ),
  Lesson(
    id: 'alignw',
    title: 'Align',
    summary: 'Place one child inside a box.',
    icon: Icons.open_with_rounded,
    blocks: [
      LessonText(
        'Align puts its child at a spot in the space it is given, such as topLeft or bottomRight. AnimatedAlign glides between spots.',
      ),
      LessonCode(r'''
SizedBox(
  width: 220,
  height: 160,
  child: Align(
    alignment: Alignment.bottomRight,
    child: Icon(Icons.star),
  ),
)'''),
      LessonPreview('alignw'),
      LessonTip('Use Alignment(0.5, -0.5) for a spot between the edges.'),
    ],
  ),
  Lesson(
    id: 'opacity',
    title: 'Opacity',
    summary: 'Fade a widget in and out.',
    icon: Icons.opacity_rounded,
    blocks: [
      LessonText(
        'Opacity makes its child see-through, from 0 (gone) to 1 (solid). For a smooth change use AnimatedOpacity.',
      ),
      LessonCode(r'''
Opacity(
  opacity: 0.5,
  child: Container(width: 90, height: 90, color: Colors.indigo),
)'''),
      LessonPreview('opacity'),
      LessonTip('Set opacity to 0 and the widget still takes up its space.'),
    ],
  ),
  Lesson(
    id: 'transform',
    title: 'Rotate & Scale',
    summary: 'Turn and resize anything.',
    icon: Icons.rotate_right_rounded,
    blocks: [
      LessonText(
        'Transform.rotate turns a widget by an angle in radians and Transform.scale makes it bigger or smaller. Layout space stays the same.',
      ),
      LessonCode(r'''
Transform.rotate(
  angle: 0.3,
  child: Transform.scale(
    scale: 1.2,
    child: const FlutterLogo(size: 80),
  ),
)'''),
      LessonPreview('transform'),
      LessonTip('A full turn is about 6.28 radians.'),
    ],
  ),
  Lesson(
    id: 'clip',
    title: 'Clipping',
    summary: 'Round the corners of a child.',
    icon: Icons.crop_rounded,
    blocks: [
      LessonText(
        'ClipRRect cuts its child to rounded corners, which is how pictures get soft edges. ClipOval makes a circle.',
      ),
      LessonCode(r'''
ClipRRect(
  borderRadius: BorderRadius.circular(20),
  child: Container(width: 120, height: 120, color: Colors.orange),
)'''),
      LessonPreview('clip'),
      LessonTip('Try ClipOval for a perfect circle.'),
    ],
  ),
  Lesson(
    id: 'gradient',
    title: 'Gradients',
    summary: 'Blend colours across a box.',
    icon: Icons.gradient_rounded,
    blocks: [
      LessonText(
        'A BoxDecoration can use a LinearGradient instead of one colour. List the colours and set begin and end for the direction.',
      ),
      LessonCode(r'''
Container(
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      colors: [Colors.indigo, Colors.purple],
    ),
    borderRadius: BorderRadius.circular(18),
  ),
)'''),
      LessonPreview('gradient'),
      LessonTip('Add begin: Alignment.topLeft and end: Alignment.bottomRight.'),
    ],
  ),
  Lesson(
    id: 'shadow',
    title: 'Shadows',
    summary: 'Lift a box off the page.',
    icon: Icons.layers_rounded,
    blocks: [
      LessonText(
        'BoxShadow in a BoxDecoration draws a soft shadow. blurRadius softens it and offset moves it down or sideways.',
      ),
      LessonCode(r'''
Container(
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(14),
    boxShadow: [
      BoxShadow(blurRadius: 12, offset: Offset(0, 6)),
    ],
  ),
)'''),
      LessonPreview('shadow'),
      LessonTip('A low opacity black looks more natural than a solid one.'),
    ],
  ),
  Lesson(
    id: 'border',
    title: 'Borders',
    summary: 'Outline a box.',
    icon: Icons.border_style_rounded,
    blocks: [
      LessonText(
        'Border.all draws a line round a BoxDecoration. Set its color and width. AnimatedContainer can animate the change.',
      ),
      LessonCode(r'''
Container(
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: Colors.indigo, width: 4),
  ),
)'''),
      LessonPreview('border'),
      LessonTip('Use Border(bottom: BorderSide(...)) for one side only.'),
    ],
  ),
  Lesson(
    id: 'textstyle',
    title: 'Text styles',
    summary: 'Bold, italic and spacing.',
    icon: Icons.text_fields_rounded,
    blocks: [
      LessonText(
        'TextStyle changes how text looks: fontSize, fontWeight, fontStyle and letterSpacing. Set it on a Text or for a whole subtree.',
      ),
      LessonCode(r'''
Text(
  'Zapbird',
  style: TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.bold,
    letterSpacing: 2,
  ),
)'''),
      LessonPreview('textstyle'),
      LessonTip('FontWeight.w300 is light and w800 is extra bold.'),
    ],
  ),
  Lesson(
    id: 'richtext',
    title: 'Rich text',
    summary: 'Mix styles in one line.',
    icon: Icons.format_color_text_rounded,
    blocks: [
      LessonText(
        'Text.rich takes TextSpans, so one sentence can have different colours, weights and underlines.',
      ),
      LessonCode(r'''
Text.rich(
  TextSpan(
    children: [
      TextSpan(text: 'Hot '),
      TextSpan(
        text: 'reload',
        style: TextStyle(color: Colors.deepOrange),
      ),
    ],
  ),
)'''),
      LessonPreview('richtext'),
      LessonTip('Add a TapGestureRecognizer to make a span tappable.'),
    ],
  ),
  Lesson(
    id: 'overflow',
    title: 'Long text',
    summary: 'Cut text short with an ellipsis.',
    icon: Icons.short_text_rounded,
    blocks: [
      LessonText(
        'maxLines limits how many lines show and overflow: TextOverflow.ellipsis adds the three dots when text is cut.',
      ),
      LessonCode(r'''
Text(
  longText,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
)'''),
      LessonPreview('overflow'),
      LessonTip('Use softWrap: false to keep text on one line.'),
    ],
  ),
  Lesson(
    id: 'buttons',
    title: 'Button types',
    summary: 'Four kinds of buttons.',
    icon: Icons.smart_button_rounded,
    blocks: [
      LessonText(
        'Flutter has ElevatedButton, FilledButton, OutlinedButton and TextButton. They differ in weight, from strongest to quietest.',
      ),
      LessonCode(r'''
Wrap(
  spacing: 8,
  children: [
    ElevatedButton(onPressed: () {}, child: Text('Elevated')),
    FilledButton(onPressed: () {}, child: Text('Filled')),
    OutlinedButton(onPressed: () {}, child: Text('Outlined')),
    TextButton(onPressed: () {}, child: Text('Text')),
  ],
)'''),
      LessonPreview('buttons'),
      LessonTip('Set onPressed to null to disable a button.'),
    ],
  ),
  Lesson(
    id: 'fab',
    title: 'Floating button',
    summary: 'The round action button.',
    icon: Icons.add_circle_outline_rounded,
    blocks: [
      LessonText(
        'A Scaffold can show a FloatingActionButton in a corner. It suits the main action of a screen.',
      ),
      LessonCode(r'''
Scaffold(
  body: Center(child: Text('$n')),
  floatingActionButton: FloatingActionButton(
    onPressed: () => setState(() => n++),
    child: const Icon(Icons.add),
  ),
)'''),
      LessonPreview('fab'),
      LessonTip('FloatingActionButton.extended adds a label next to the icon.'),
    ],
  ),
  Lesson(
    id: 'chips',
    title: 'Chips',
    summary: 'Small tags you can select.',
    icon: Icons.label_outline_rounded,
    blocks: [
      LessonText(
        'FilterChip toggles on and off, perfect for tags and filters. Keep the chosen ones in a Set.',
      ),
      LessonCode(r'''
FilterChip(
  label: const Text('Flutter'),
  selected: chosen.contains('Flutter'),
  onSelected: (v) => setState(() {
    v ? chosen.add('Flutter') : chosen.remove('Flutter');
  }),
)'''),
      LessonPreview('chips'),
      LessonTip('Use ChoiceChip when only one can be picked.'),
    ],
  ),
  Lesson(
    id: 'snackbar',
    title: 'Snack bars',
    summary: 'A short message at the bottom.',
    icon: Icons.chat_bubble_outline_rounded,
    blocks: [
      LessonText(
        'ScaffoldMessenger shows a SnackBar, a small message that goes away by itself. Good for confirming an action.',
      ),
      LessonCode(r'''
ScaffoldMessenger.of(context).showSnackBar(
  const SnackBar(content: Text('Saved!')),
);'''),
      LessonPreview('snackbar'),
      LessonTip('Add an action: SnackBarAction(...) to offer Undo.'),
    ],
  ),
  Lesson(
    id: 'dialog',
    title: 'Dialogs',
    summary: 'Ask before something important.',
    icon: Icons.announcement_outlined,
    blocks: [
      LessonText(
        'showDialog opens an AlertDialog over the screen. Close it with Navigator.pop.',
      ),
      LessonCode(r'''
showDialog(
  context: context,
  builder: (_) => AlertDialog(
    title: const Text('Delete?'),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  ),
);'''),
      LessonPreview('dialog'),
      LessonTip('showDialog returns a Future with what you pass to pop.'),
    ],
  ),
  Lesson(
    id: 'sheet',
    title: 'Bottom sheets',
    summary: 'A panel that slides up.',
    icon: Icons.vertical_align_top_rounded,
    blocks: [
      LessonText(
        'showModalBottomSheet slides a panel up from the bottom and dims the screen behind it.',
      ),
      LessonCode(r'''
showModalBottomSheet(
  context: context,
  builder: (_) => const SizedBox(
    height: 140,
    child: Center(child: Text('Hello')),
  ),
);'''),
      LessonPreview('sheet'),
      LessonTip('Set isScrollControlled: true for tall sheets.'),
    ],
  ),
  Lesson(
    id: 'date',
    title: 'Date picker',
    summary: 'Let people choose a date.',
    icon: Icons.calendar_month_rounded,
    blocks: [
      LessonText(
        'showDatePicker opens a calendar and returns the chosen date, or null if cancelled. Use await to wait for it.',
      ),
      LessonCode(r'''
final picked = await showDatePicker(
  context: context,
  initialDate: DateTime.now(),
  firstDate: DateTime(2020),
  lastDate: DateTime(2100),
);'''),
      LessonPreview('date'),
      LessonTip('Check picked != null before using it.'),
    ],
  ),
  Lesson(
    id: 'popup',
    title: 'Popup menu',
    summary: 'A small menu of actions.',
    icon: Icons.more_vert_rounded,
    blocks: [
      LessonText(
        'PopupMenuButton shows a list of items when tapped. onSelected receives the value of the one chosen.',
      ),
      LessonCode(r'''
PopupMenuButton<String>(
  onSelected: (v) => print(v),
  itemBuilder: (_) => const [
    PopupMenuItem(value: 'Edit', child: Text('Edit')),
    PopupMenuItem(value: 'Delete', child: Text('Delete')),
  ],
)'''),
      LessonPreview('popup'),
      LessonTip('It shows the three dots icon by default.'),
    ],
  ),
  Lesson(
    id: 'segmented',
    title: 'Segmented button',
    summary: 'Pick one option from a few.',
    icon: Icons.view_week_rounded,
    blocks: [
      LessonText(
        'SegmentedButton shows two to five options side by side. selected is a set, so read the first item for one choice.',
      ),
      LessonCode(r'''
SegmentedButton<int>(
  segments: const [
    ButtonSegment(value: 0, label: Text('Day')),
    ButtonSegment(value: 1, label: Text('Week')),
  ],
  selected: {v},
  onSelectionChanged: (s) => setState(() => v = s.first),
)'''),
      LessonPreview('segmented'),
      LessonTip('Use multiSelectionEnabled: true to allow several.'),
    ],
  ),
  Lesson(
    id: 'expansion',
    title: 'Expandable rows',
    summary: 'Show more when tapped.',
    icon: Icons.unfold_more_rounded,
    blocks: [
      LessonText(
        'ExpansionTile hides its children until you tap the title. Great for questions and answers.',
      ),
      LessonCode(r'''
ExpansionTile(
  title: Text('What is hot reload?'),
  children: [
    ListTile(title: Text('Code changes show up in a moment.')),
  ],
)'''),
      LessonPreview('expansion'),
      LessonTip('Set initiallyExpanded: true to start open.'),
    ],
  ),
  Lesson(
    id: 'drawer',
    title: 'Drawer',
    summary: 'A side menu.',
    icon: Icons.menu_rounded,
    blocks: [
      LessonText(
        'Give a Scaffold a drawer and it adds the menu icon to the app bar. Swiping from the edge opens it too.',
      ),
      LessonCode(r'''
Scaffold(
  appBar: AppBar(title: const Text('Menu demo')),
  drawer: const Drawer(
    child: ListTile(title: Text('Home')),
  ),
)'''),
      LessonPreview('drawer'),
      LessonTip('Close it from code with Navigator.pop(context).'),
    ],
  ),
  Lesson(
    id: 'navbar',
    title: 'Navigation bar',
    summary: 'Tabs at the bottom.',
    icon: Icons.dock_rounded,
    blocks: [
      LessonText(
        'NavigationBar shows two to five destinations. Keep the selected index in state and show the matching page.',
      ),
      LessonCode(r'''
NavigationBar(
  selectedIndex: i,
  onDestinationSelected: (v) => setState(() => i = v),
  destinations: const [
    NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
    NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
  ],
)'''),
      LessonPreview('navbar'),
      LessonTip('Put it in Scaffold.bottomNavigationBar.'),
    ],
  ),
  Lesson(
    id: 'pageview',
    title: 'Swipe pages',
    summary: 'Swipe between full pages.',
    icon: Icons.view_carousel_rounded,
    blocks: [
      LessonText(
        'PageView shows one child at a time and lets you swipe sideways between them. It is the base of onboarding screens.',
      ),
      LessonCode(r'''
PageView(
  children: [
    Container(color: Colors.indigo),
    Container(color: Colors.teal),
    Container(color: Colors.orange),
  ],
)'''),
      LessonPreview('pageview'),
      LessonTip('Give it a PageController to jump to a page from code.'),
    ],
  ),
  Lesson(
    id: 'separated',
    title: 'Lists with dividers',
    summary: 'Lines between rows.',
    icon: Icons.format_list_bulleted_rounded,
    blocks: [
      LessonText(
        'ListView.separated builds a long list and draws a separator between rows, so you do not add dividers yourself.',
      ),
      LessonCode(r'''
ListView.separated(
  itemCount: 8,
  separatorBuilder: (_, __) => const Divider(height: 1),
  itemBuilder: (_, i) => ListTile(title: Text('Row ${i + 1}')),
)'''),
      LessonPreview('separated'),
      LessonTip('The separator is not drawn after the last row.'),
    ],
  ),
  Lesson(
    id: 'dismissible',
    title: 'Swipe to delete',
    summary: 'Slide a row away.',
    icon: Icons.swipe_left_alt_rounded,
    blocks: [
      LessonText(
        'Dismissible lets a row be swiped off. Give it a unique key and remove the item in onDismissed.',
      ),
      LessonCode(r'''
Dismissible(
  key: ValueKey(item),
  background: Container(color: Colors.red),
  onDismissed: (_) => setState(() => items.remove(item)),
  child: ListTile(title: Text(item)),
)'''),
      LessonPreview('dismissible'),
      LessonTip('The key must be unique, or Flutter loses track of rows.'),
    ],
  ),
  Lesson(
    id: 'reorder',
    title: 'Reorder a list',
    summary: 'Drag rows into a new order.',
    icon: Icons.swap_vert_rounded,
    blocks: [
      LessonText(
        'ReorderableListView lets people press and drag rows. In onReorder, move the item in your list.',
      ),
      LessonCode(r'''
ReorderableListView(
  onReorder: (a, b) => setState(() {
    if (b > a) b--;
    items.insert(b, items.removeAt(a));
  }),
  children: [
    for (final t in items) ListTile(key: ValueKey(t), title: Text(t)),
  ],
)'''),
      LessonPreview('reorder'),
      LessonTip('Every child needs a key.'),
    ],
  ),
  Lesson(
    id: 'inkwell',
    title: 'Ripple taps',
    summary: 'Make anything tappable with a ripple.',
    icon: Icons.touch_app_rounded,
    blocks: [
      LessonText(
        'InkWell adds a tap and the Material ripple to any widget. It needs a Material ancestor, like a Card or Material.',
      ),
      LessonCode(r'''
Material(
  color: Colors.indigo.shade50,
  borderRadius: BorderRadius.circular(16),
  child: InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () => setState(() => taps++),
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Text('Tapped $taps times'),
    ),
  ),
)'''),
      LessonPreview('inkwell'),
      LessonTip('Match the InkWell borderRadius to the shape.'),
    ],
  ),
  Lesson(
    id: 'switcher',
    title: 'Animated switcher',
    summary: 'Fade or scale between two widgets.',
    icon: Icons.swap_horiz_rounded,
    blocks: [
      LessonText(
        'AnimatedSwitcher animates when its child changes. Give each child a different key so Flutter sees them as new.',
      ),
      LessonCode(r'''
AnimatedSwitcher(
  duration: const Duration(milliseconds: 300),
  child: Text(
    '$n',
    key: ValueKey(n),
    style: const TextStyle(fontSize: 64),
  ),
)'''),
      LessonPreview('switcher'),
      LessonTip('Use transitionBuilder to scale or slide instead of fade.'),
    ],
  ),
  Lesson(
    id: 'tween',
    title: 'Tween animation',
    summary: 'Animate any number.',
    icon: Icons.moving_rounded,
    blocks: [
      LessonText(
        'TweenAnimationBuilder animates between values on its own. Change the end value and it glides there.',
      ),
      LessonCode(r'''
TweenAnimationBuilder<double>(
  tween: Tween(begin: 0, end: end),
  duration: const Duration(milliseconds: 800),
  builder: (context, v, _) => Transform.translate(
    offset: Offset(v, 0),
    child: const FlutterLogo(size: 50),
  ),
)'''),
      LessonPreview('tween'),
      LessonTip('Add curve: Curves.bounceOut for a bounce.'),
    ],
  ),
  Lesson(
    id: 'rotation',
    title: 'Animation controller',
    summary: 'Run an animation you control.',
    icon: Icons.sync_rounded,
    blocks: [
      LessonText(
        'An AnimationController drives an animation over time. Add SingleTickerProviderStateMixin, then repeat or stop it.',
      ),
      LessonCode(r'''
late final controller = AnimationController(
  vsync: this,
  duration: const Duration(seconds: 2),
)..repeat();

RotationTransition(
  turns: controller,
  child: const Icon(Icons.settings, size: 72),
)'''),
      LessonPreview('rotation'),
      LessonTip('Always call controller.dispose() in dispose().'),
    ],
  ),
  Lesson(
    id: 'future',
    title: 'Loading data',
    summary: 'Show a spinner, then the result.',
    icon: Icons.hourglass_bottom_rounded,
    blocks: [
      LessonText(
        'A Future is a value that arrives later. FutureBuilder shows a spinner until it is ready, then builds with the data.',
      ),
      LessonCode(r'''
FutureBuilder<String>(
  future: load(),
  builder: (context, snap) => snap.hasData
      ? Text(snap.data!)
      : const CircularProgressIndicator(),
)'''),
      LessonPreview('future'),
      LessonTip('Check snap.hasError to show a message when it fails.'),
    ],
  ),
  Lesson(
    id: 'form',
    title: 'Form checks',
    summary: 'Validate what people type.',
    icon: Icons.fact_check_rounded,
    blocks: [
      LessonText(
        'A Form with TextFormField fields can validate. Each validator returns an error text, or null when the value is fine.',
      ),
      LessonCode(r'''
final key = GlobalKey<FormState>();

Form(
  key: key,
  child: TextFormField(
    validator: (v) =>
        v != null && v.contains('@') ? null : 'Enter a valid email',
  ),
)

key.currentState!.validate();'''),
      LessonPreview('form'),
      LessonTip('validate() returns true only if every field passes.'),
    ],
  ),
  Lesson(
    id: 'theme',
    title: 'Light and dark',
    summary: 'Change the look of a whole app.',
    icon: Icons.dark_mode_rounded,
    blocks: [
      LessonText(
        'A ThemeData sets colours and text styles for everything below it. Use brightness: Brightness.dark for a dark look.',
      ),
      LessonCode(r'''
MaterialApp(
  theme: ThemeData(colorSchemeSeed: Colors.indigo),
  darkTheme: ThemeData(
    colorSchemeSeed: Colors.indigo,
    brightness: Brightness.dark,
  ),
)'''),
      LessonPreview('theme'),
      LessonTip('ThemeMode.system follows the phone setting.'),
    ],
  ),
  Lesson(
    id: 'layoutbuilder',
    title: 'Responsive layout',
    summary: 'Change layout by available width.',
    icon: Icons.devices_rounded,
    blocks: [
      LessonText(
        'LayoutBuilder tells you how much room a widget has. Show one layout when it is wide and another when it is narrow.',
      ),
      LessonCode(r'''
LayoutBuilder(
  builder: (context, box) => Text(
    box.maxWidth > 200 ? 'Wide layout' : 'Narrow layout',
  ),
)'''),
      LessonPreview('layoutbuilder'),
      LessonTip('MediaQuery.sizeOf(context) gives the whole screen size.'),
    ],
  ),
  Lesson(
    id: 'wrap',
    title: 'Wrap',
    summary: 'Flow widgets onto new lines.',
    icon: Icons.wrap_text_rounded,
    blocks: [
      LessonText(
        'Wrap places children in a row and starts a new line when it runs out of room. Ideal for tags and chips.',
      ),
      LessonCode(r'''
Wrap(
  spacing: 8,
  runSpacing: 8,
  children: [
    for (final t in tags) Chip(label: Text(t)),
  ],
)'''),
      LessonPreview('wrap'),
      LessonTip('Unlike Row, Wrap never overflows the edge.'),
    ],
  ),
  Lesson(
    id: 'hscroll',
    title: 'Horizontal lists',
    summary: 'Scroll sideways.',
    icon: Icons.swipe_rounded,
    blocks: [
      LessonText(
        'Set scrollDirection: Axis.horizontal on a ListView to scroll sideways. Give it a fixed height.',
      ),
      LessonCode(r'''
SizedBox(
  height: 110,
  child: ListView(
    scrollDirection: Axis.horizontal,
    children: [for (final c in colors) Box(c)],
  ),
)'''),
      LessonPreview('hscroll'),
      LessonTip(
        'Without a fixed height it fails, since the height is unbounded.',
      ),
    ],
  ),
  Lesson(
    id: 'progress',
    title: 'Progress',
    summary: 'Show how far along something is.',
    icon: Icons.donut_large_rounded,
    blocks: [
      LessonText(
        'LinearProgressIndicator and CircularProgressIndicator take a value from 0 to 1. Leave it out for an endless spinner.',
      ),
      LessonCode(r'''
LinearProgressIndicator(value: 0.4)
CircularProgressIndicator(value: 0.4)'''),
      LessonPreview('progress'),
      LessonTip('value: null means unknown progress, so it keeps spinning.'),
    ],
  ),
  Lesson(
    id: 'visibility',
    title: 'Show and hide',
    summary: 'Toggle a widget on or off.',
    icon: Icons.visibility_rounded,
    blocks: [
      LessonText(
        'Visibility hides a child. By default the space is released too, and maintainSize keeps it.',
      ),
      LessonCode(r'''
Visibility(
  visible: show,
  child: const Icon(Icons.rocket_launch, size: 64),
)'''),
      LessonPreview('visibility'),
      LessonTip(
        'You can also write if (show) Widget() inside a children list.',
      ),
    ],
  ),
  Lesson(
    id: 'settings',
    title: 'Settings rows',
    summary: 'Switches in a list.',
    icon: Icons.toggle_on_rounded,
    blocks: [
      LessonText(
        'SwitchListTile joins a label, an icon and a switch in one tappable row. It is the usual look for settings.',
      ),
      LessonCode(r'''
SwitchListTile(
  secondary: const Icon(Icons.wifi),
  title: const Text('Wi-Fi'),
  value: wifi,
  onChanged: (v) => setState(() => wifi = v),
)'''),
      LessonPreview('settings'),
      LessonTip('The whole row is tappable, not only the switch.'),
    ],
  ),
  Lesson(
    id: 'password',
    title: 'Password field',
    summary: 'Hide the characters.',
    icon: Icons.password_rounded,
    blocks: [
      LessonText(
        'obscureText: true hides what is typed. A suffixIcon button can toggle it so people can check their typing.',
      ),
      LessonCode(r'''
TextField(
  obscureText: hide,
  decoration: InputDecoration(
    labelText: 'Password',
    suffixIcon: IconButton(
      icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
      onPressed: () => setState(() => hide = !hide),
    ),
  ),
)'''),
      LessonPreview('password'),
      LessonTip('Never print or store a password in plain text.'),
    ],
  ),
  Lesson(
    id: 'filter',
    title: 'Search a list',
    summary: 'Filter rows while typing.',
    icon: Icons.search_rounded,
    blocks: [
      LessonText(
        'Keep the typed text in a variable and build the list from the items that match. setState rebuilds it on each key.',
      ),
      LessonCode(r'''
final shown = [
  for (final f in all)
    if (f.toLowerCase().contains(q.toLowerCase())) f,
];

TextField(onChanged: (v) => setState(() => q = v))'''),
      LessonPreview('filter'),
      LessonTip('Lower-case both sides so capitals do not matter.'),
    ],
  ),
];
