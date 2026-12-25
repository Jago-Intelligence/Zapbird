/// What the playground starts with, and what Reload puts back.
const playgroundStart = '''
import 'package:flutter/material.dart';

// Change anything below and watch the preview.
Widget build() => Scaffold(
  backgroundColor: Colors.white,
  body: Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.rocket_launch, size: 64, color: Colors.blue),
        SizedBox(height: 16),
        Text(
          'Welcome to your playground!',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 8),
        Text('Try changing the colour or the text.'),
      ],
    ),
  ),
);
''';
