import 'package:flutter/material.dart';

class RunnerDestination {
  const RunnerDestination(this.label, this.icon);

  final String label;
  final IconData icon;
}

const runnerDestinations = [
  RunnerDestination('Home', Icons.home_outlined),
  RunnerDestination('Learn', Icons.menu_book_outlined),
  RunnerDestination('Diagnostics', Icons.monitor_heart_outlined),
  RunnerDestination('Settings', Icons.tune_outlined),
];
