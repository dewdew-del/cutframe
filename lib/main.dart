import 'package:flutter/material.dart';

import 'ui/theme.dart';

// Temporary start screen; the real app is wired in Task 4 of the plan.
void main() => runApp(
  MaterialApp(
    title: 'CutFrame',
    debugShowCheckedModeBanner: false,
    theme: cutFrameTheme,
    home: const Scaffold(body: Center(child: Text('CutFrame'))),
  ),
);
