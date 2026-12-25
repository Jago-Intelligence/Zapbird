import 'package:flutter/material.dart';

Widget _live(
  Widget Function(BuildContext context, void Function(VoidCallback) set) b,
) => StatefulBuilder(builder: b);

Widget _box(Color c, [double s = 36, Widget? child]) => Container(
  width: s,
  height: s,
  decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8)),
  child: child,
);

/// Demos for the extra lessons. Each is built once, and keeps its own values.
final Map<String, Widget Function()> moreLessonDemos = {
  'align': () {
    var a = MainAxisAlignment.start;
    return _live(
      (c, set) => Column(
        children: [
          DropdownButton<MainAxisAlignment>(
            value: a,
            items: [
              for (final v in [
                MainAxisAlignment.start,
                MainAxisAlignment.center,
                MainAxisAlignment.end,
                MainAxisAlignment.spaceBetween,
                MainAxisAlignment.spaceEvenly,
              ])
                DropdownMenuItem(value: v, child: Text(v.name)),
            ],
            onChanged: (v) => set(() => a = v ?? a),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: a,
              children: [
                _box(Colors.indigo),
                _box(Colors.teal),
                _box(Colors.orange),
              ],
            ),
          ),
        ],
      ),
    );
  },
  'padding': () {
    var p = 16.0;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            color: Colors.indigo.shade100,
            padding: EdgeInsets.all(p),
            child: Container(
              color: Colors.indigo,
              padding: const EdgeInsets.all(12),
              child: const Text(
                'Padded',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
          Slider(value: p, max: 40, onChanged: (v) => set(() => p = v)),
        ],
      ),
    );
  },
  'spacer': () {
    var two = false;
    return _live(
      (c, set) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                const Text('Left'),
                const Spacer(),
                if (two) const Text('Middle'),
                if (two) const Spacer(),
                const Text('Right'),
              ],
            ),
            TextButton(
              onPressed: () => set(() => two = !two),
              child: Text(two ? 'Remove middle' : 'Add a middle'),
            ),
          ],
        ),
      ),
    );
  },
  'alignw': () {
    var i = 0;
    const spots = [
      Alignment.topLeft,
      Alignment.topRight,
      Alignment.bottomRight,
      Alignment.bottomLeft,
      Alignment.center,
    ];
    return _live(
      (c, set) => Center(
        child: GestureDetector(
          onTap: () => set(() => i = (i + 1) % spots.length),
          child: Container(
            width: 220,
            height: 160,
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 300),
              alignment: spots[i],
              child: _box(Colors.indigo, 44),
            ),
          ),
        ),
      ),
    );
  },
  'opacity': () {
    var v = .6;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Opacity(opacity: v, child: _box(Colors.indigo, 90)),
          Slider(value: v, onChanged: (x) => set(() => v = x)),
        ],
      ),
    );
  },
  'transform': () {
    var r = .3;
    var s = 1.0;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Transform.rotate(
            angle: r,
            child: Transform.scale(scale: s, child: _box(Colors.teal, 80)),
          ),
          Slider(value: r, max: 6.28, onChanged: (x) => set(() => r = x)),
          Slider(
            value: s,
            min: .5,
            max: 1.5,
            onChanged: (x) => set(() => s = x),
          ),
        ],
      ),
    );
  },
  'clip': () {
    var r = 20.0;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(r),
            child: Container(
              width: 120,
              height: 120,
              color: Colors.orange,
              child: const Icon(Icons.sunny, size: 60, color: Colors.white),
            ),
          ),
          Slider(value: r, max: 60, onChanged: (x) => set(() => r = x)),
        ],
      ),
    );
  },
  'gradient': () {
    var i = 0;
    const sets = [
      [Colors.indigo, Colors.purple],
      [Colors.orange, Colors.pink],
      [Colors.teal, Colors.lightBlue],
    ];
    return _live(
      (c, set) => Center(
        child: GestureDetector(
          onTap: () => set(() => i = (i + 1) % sets.length),
          child: Container(
            width: 240,
            height: 130,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: sets[i]),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Text(
              'Tap me',
              style: TextStyle(color: Colors.white, fontSize: 22),
            ),
          ),
        ),
      ),
    );
  },
  'shadow': () {
    var b = 12.0;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 110,
            height: 80,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: b,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Slider(value: b, max: 30, onChanged: (x) => set(() => b = x)),
        ],
      ),
    );
  },
  'border': () {
    var on = true;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 140,
            height: 80,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.indigo, width: on ? 4 : 0),
            ),
          ),
          Switch(value: on, onChanged: (v) => set(() => on = v)),
        ],
      ),
    );
  },
  'textstyle': () {
    var bold = true;
    var italic = false;
    var spacing = 1.0;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Zapbird',
            style: TextStyle(
              fontSize: 34,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              fontStyle: italic ? FontStyle.italic : FontStyle.normal,
              letterSpacing: spacing,
            ),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Bold'),
            value: bold,
            onChanged: (v) => set(() => bold = v),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Italic'),
            value: italic,
            onChanged: (v) => set(() => italic = v),
          ),
          Slider(
            value: spacing,
            max: 10,
            onChanged: (v) => set(() => spacing = v),
          ),
        ],
      ),
    );
  },
  'richtext': () => const Center(
    child: Text.rich(
      TextSpan(
        style: TextStyle(fontSize: 22),
        children: [
          TextSpan(text: 'Hot '),
          TextSpan(
            text: 'reload',
            style: TextStyle(
              color: Colors.deepOrange,
              fontWeight: FontWeight.bold,
            ),
          ),
          TextSpan(text: ' is '),
          TextSpan(
            text: 'fast',
            style: TextStyle(
              color: Colors.teal,
              decoration: TextDecoration.underline,
            ),
          ),
        ],
      ),
    ),
  ),
  'overflow': () {
    var one = true;
    return _live(
      (c, set) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Flutter draws every pixel itself, so the same code looks the '
              'same on iPhone and Android. Long text can be cut short.',
              maxLines: one ? 1 : null,
              overflow: TextOverflow.ellipsis,
            ),
            TextButton(
              onPressed: () => set(() => one = !one),
              child: Text(one ? 'Show all' : 'Show one line'),
            ),
          ],
        ),
      ),
    );
  },
  'buttons': () {
    var last = 'Tap a button';
    return _live(
      (c, set) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: () => set(() => last = 'Elevated'),
                  child: const Text('Elevated'),
                ),
                FilledButton(
                  onPressed: () => set(() => last = 'Filled'),
                  child: const Text('Filled'),
                ),
                OutlinedButton(
                  onPressed: () => set(() => last = 'Outlined'),
                  child: const Text('Outlined'),
                ),
                TextButton(
                  onPressed: () => set(() => last = 'Text'),
                  child: const Text('Text'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(last),
          ],
        ),
      ),
    );
  },
  'fab': () {
    var n = 0;
    return _live(
      (c, set) => Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: Text('$n', style: const TextStyle(fontSize: 48))),
        floatingActionButton: FloatingActionButton(
          onPressed: () => set(() => n++),
          child: const Icon(Icons.add),
        ),
      ),
    );
  },
  'chips': () {
    final on = <String>{'Flutter'};
    return _live(
      (c, set) => Center(
        child: Wrap(
          spacing: 8,
          children: [
            for (final t in ['Flutter', 'Dart', 'iOS', 'Android'])
              FilterChip(
                label: Text(t),
                selected: on.contains(t),
                onSelected: (v) => set(() => v ? on.add(t) : on.remove(t)),
              ),
          ],
        ),
      ),
    );
  },
  'snackbar': () => Builder(
    builder: (context) => Center(
      child: FilledButton(
        onPressed: () => ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Saved!'))),
        child: const Text('Show message'),
      ),
    ),
  ),
  'dialog': () => Builder(
    builder: (context) => Center(
      child: FilledButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Delete?'),
            content: const Text('This cannot be undone.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Delete'),
              ),
            ],
          ),
        ),
        child: const Text('Open dialog'),
      ),
    ),
  ),
  'sheet': () => Builder(
    builder: (context) => Center(
      child: FilledButton(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          builder: (_) => const SizedBox(
            height: 140,
            child: Center(child: Text('Hello from a bottom sheet')),
          ),
        ),
        child: const Text('Open sheet'),
      ),
    ),
  ),
  'date': () {
    DateTime? d;
    return _live(
      (c, set) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton(
              onPressed: () async {
                final x = await showDatePicker(
                  context: c,
                  initialDate: DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (x != null) set(() => d = x);
              },
              child: const Text('Pick a date'),
            ),
            const SizedBox(height: 12),
            Text(
              d == null
                  ? 'No date yet'
                  : '${d!.year}-${d!.month.toString().padLeft(2, '0')}-'
                        '${d!.day.toString().padLeft(2, '0')}',
            ),
          ],
        ),
      ),
    );
  },
  'popup': () {
    var pick = 'Nothing yet';
    return _live(
      (c, set) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PopupMenuButton<String>(
              onSelected: (v) => set(() => pick = v),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'Edit', child: Text('Edit')),
                PopupMenuItem(value: 'Share', child: Text('Share')),
                PopupMenuItem(value: 'Delete', child: Text('Delete')),
              ],
            ),
            Text('Picked: $pick'),
          ],
        ),
      ),
    );
  },
  'segmented': () {
    var v = 1;
    return _live(
      (c, set) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Day')),
                ButtonSegment(value: 1, label: Text('Week')),
                ButtonSegment(value: 2, label: Text('Month')),
              ],
              selected: {v},
              onSelectionChanged: (s) => set(() => v = s.first),
            ),
            const SizedBox(height: 16),
            Text(['Today', 'This week', 'This month'][v]),
          ],
        ),
      ),
    );
  },
  'expansion': () => ListView(
    children: const [
      ExpansionTile(
        title: Text('What is hot reload?'),
        children: [ListTile(title: Text('Code changes show up in a moment.'))],
      ),
      ExpansionTile(
        title: Text('Does it keep my state?'),
        children: [ListTile(title: Text('Yes, usually.'))],
      ),
    ],
  ),
  'drawer': () => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: const Text('Menu demo')),
    drawer: const Drawer(
      child: SafeArea(
        child: Column(
          children: [
            ListTile(leading: Icon(Icons.home), title: Text('Home')),
            ListTile(leading: Icon(Icons.settings), title: Text('Settings')),
          ],
        ),
      ),
    ),
    body: const Center(child: Text('Tap the menu icon')),
  ),
  'navbar': () {
    var i = 0;
    return _live(
      (c, set) => Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Text(
            ['Home', 'Search', 'Profile'][i],
            style: const TextStyle(fontSize: 28),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: i,
          onDestinationSelected: (v) => set(() => i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
            NavigationDestination(icon: Icon(Icons.person), label: 'Profile'),
          ],
        ),
      ),
    );
  },
  'pageview': () => PageView(
    children: [
      for (final c in [Colors.indigo, Colors.teal, Colors.orange])
        Container(
          color: c,
          alignment: Alignment.center,
          child: const Text(
            'Swipe sideways',
            style: TextStyle(color: Colors.white, fontSize: 22),
          ),
        ),
    ],
  ),
  'separated': () => ListView.separated(
    itemCount: 8,
    separatorBuilder: (_, _) => const Divider(height: 1),
    itemBuilder: (_, i) => ListTile(
      leading: CircleAvatar(child: Text('${i + 1}')),
      title: Text('Row ${i + 1}'),
    ),
  ),
  'dismissible': () {
    final items = ['Mail', 'Photos', 'Notes', 'Music'];
    return _live(
      (c, set) => ListView(
        children: [
          for (final t in items)
            Dismissible(
              key: ValueKey(t),
              background: Container(color: Colors.red),
              onDismissed: (_) => set(() => items.remove(t)),
              child: ListTile(title: Text(t), subtitle: const Text('Swipe me')),
            ),
        ],
      ),
    );
  },
  'reorder': () {
    final items = ['One', 'Two', 'Three', 'Four'];
    return _live(
      (c, set) => ReorderableListView(
        onReorder: (a, b) => set(() {
          if (b > a) b--;
          items.insert(b, items.removeAt(a));
        }),
        children: [
          for (final t in items)
            ListTile(
              key: ValueKey(t),
              title: Text(t),
              trailing: const Icon(Icons.drag_handle),
            ),
        ],
      ),
    );
  },
  'inkwell': () {
    var taps = 0;
    return _live(
      (c, set) => Center(
        child: Material(
          color: Colors.indigo.shade50,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => set(() => taps++),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Text('Tapped $taps times'),
            ),
          ),
        ),
      ),
    );
  },
  'switcher': () {
    var n = 0;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, a) =>
                ScaleTransition(scale: a, child: child),
            child: Text(
              '$n',
              key: ValueKey(n),
              style: const TextStyle(fontSize: 64),
            ),
          ),
          FilledButton(
            onPressed: () => set(() => n++),
            child: const Text('Next'),
          ),
        ],
      ),
    );
  },
  'tween': () {
    var end = 0.0;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: end),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeInOutCubic,
            builder: (context, v, _) => Transform.translate(
              offset: Offset(v, 0),
              child: _box(Colors.indigo, 50),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => set(() => end = end == 0 ? 120 : 0),
            child: const Text('Slide'),
          ),
        ],
      ),
    );
  },
  'rotation': () => const SpinDemo(),
  'future': () => const _FutureDemo(),
  'form': () => const _FormDemo(),
  'theme': () {
    var dark = false;
    return _live(
      (c, set) => Theme(
        data: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.indigo,
          brightness: dark ? Brightness.dark : Brightness.light,
        ),
        child: Builder(
          builder: (context) => ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dark ? 'Dark theme' : 'Light theme',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Switch(value: dark, onChanged: (v) => set(() => dark = v)),
                  FilledButton(onPressed: () {}, child: const Text('Button')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  },
  'layoutbuilder': () {
    var w = 260.0;
    return _live(
      (c, set) => Column(
        children: [
          Slider(
            value: w,
            min: 120,
            max: 300,
            onChanged: (v) => set(() => w = v),
          ),
          Expanded(
            child: Center(
              child: SizedBox(
                width: w,
                child: LayoutBuilder(
                  builder: (context, box) => Container(
                    height: 90,
                    alignment: Alignment.center,
                    color: box.maxWidth > 200
                        ? Colors.teal.shade100
                        : Colors.orange.shade100,
                    child: Text(
                      box.maxWidth > 200 ? 'Wide layout' : 'Narrow layout',
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  },
  'wrap': () => Padding(
    padding: const EdgeInsets.all(16),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in [
          'Flutter',
          'Dart',
          'Widgets',
          'Hot reload',
          'State',
          'Layout',
          'Animation',
          'Gestures',
        ])
          Chip(label: Text(t)),
      ],
    ),
  ),
  'hscroll': () => Center(
    child: SizedBox(
      height: 110,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(12),
        children: [
          for (final c in Colors.primaries.take(8))
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: _box(c, 86),
            ),
        ],
      ),
    ),
  ),
  'progress': () {
    var v = .4;
    return _live(
      (c, set) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LinearProgressIndicator(value: v),
            const SizedBox(height: 20),
            CircularProgressIndicator(value: v),
            Slider(value: v, onChanged: (x) => set(() => v = x)),
          ],
        ),
      ),
    );
  },
  'visibility': () {
    var show = true;
    return _live(
      (c, set) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Visibility(
            visible: show,
            child: const Icon(
              Icons.rocket_launch,
              size: 64,
              color: Colors.indigo,
            ),
          ),
          if (!show) const SizedBox(height: 64),
          Switch(value: show, onChanged: (v) => set(() => show = v)),
        ],
      ),
    );
  },
  'settings': () {
    var wifi = true;
    var dark = false;
    return _live(
      (c, set) => ListView(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.wifi),
            title: const Text('Wi-Fi'),
            value: wifi,
            onChanged: (v) => set(() => wifi = v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.dark_mode),
            title: const Text('Dark mode'),
            value: dark,
            onChanged: (v) => set(() => dark = v),
          ),
        ],
      ),
    );
  },
  'password': () {
    var hide = true;
    return _live(
      (c, set) => Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: TextField(
            obscureText: hide,
            decoration: InputDecoration(
              labelText: 'Password',
              suffixIcon: IconButton(
                icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
                onPressed: () => set(() => hide = !hide),
              ),
            ),
          ),
        ),
      ),
    );
  },
  'filter': () {
    const all = ['Apple', 'Banana', 'Cherry', 'Grape', 'Mango', 'Orange'];
    var q = '';
    return _live((c, set) {
      final shown = [
        for (final f in all)
          if (f.toLowerCase().contains(q.toLowerCase())) f,
      ];
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search fruit',
              ),
              onChanged: (v) => set(() => q = v),
            ),
          ),
          Expanded(
            child: ListView(
              children: [for (final f in shown) ListTile(title: Text(f))],
            ),
          ),
        ],
      );
    });
  },
};

class _FutureDemo extends StatefulWidget {
  const _FutureDemo();

  @override
  State<_FutureDemo> createState() => _FutureDemoState();
}

class _FutureDemoState extends State<_FutureDemo> {
  late Future<String> data = _load();

  Future<String> _load() =>
      Future.delayed(const Duration(seconds: 1), () => 'Loaded!');

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FutureBuilder<String>(
          future: data,
          builder: (context, snap) => snap.hasData
              ? Text(snap.data!, style: const TextStyle(fontSize: 28))
              : const CircularProgressIndicator(),
        ),
        const SizedBox(height: 20),
        TextButton(
          onPressed: () => setState(() => data = _load()),
          child: const Text('Load again'),
        ),
      ],
    ),
  );
}

class _FormDemo extends StatefulWidget {
  const _FormDemo();

  @override
  State<_FormDemo> createState() => _FormDemoState();
}

class _FormDemoState extends State<_FormDemo> {
  final key = GlobalKey<FormState>();
  String note = '';

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Form(
      key: key,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextFormField(
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (v) =>
                v != null && v.contains('@') ? null : 'Enter a valid email',
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => setState(
              () => note = key.currentState!.validate() ? 'Looks good' : '',
            ),
            child: const Text('Submit'),
          ),
          Text(note),
        ],
      ),
    ),
  );
}

/// A demo that spins an icon with an AnimationController.
class SpinDemo extends StatefulWidget {
  const SpinDemo({super.key});

  @override
  State<SpinDemo> createState() => _SpinDemoState();
}

class _SpinDemoState extends State<SpinDemo>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        RotationTransition(
          turns: controller,
          child: const Icon(Icons.settings, size: 72, color: Colors.indigo),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () =>
              controller.isAnimating ? controller.stop() : controller.repeat(),
          child: const Text('Start / stop'),
        ),
      ],
    ),
  );
}
