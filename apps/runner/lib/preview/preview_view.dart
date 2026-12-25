import 'package:flutter/material.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

class PreviewView extends StatelessWidget {
  const PreviewView({required this.root, super.key});
  final PreviewNode root;
  @override
  Widget build(BuildContext context) => switch (root.type) {
    'Text' => Text(root.text!),
    'Center' => Center(child: PreviewView(root: root.child!)),
    _ => const SizedBox.shrink(),
  };
}
