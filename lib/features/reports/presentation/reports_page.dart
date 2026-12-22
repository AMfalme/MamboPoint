import 'package:flutter/material.dart';

/// Reports page.
///
/// Reachable from the sidebar via [AppDestination.reports].
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Reports',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: false,
      ),
      body: const Center(
        child: Text('Reports'),
      ),
    );
  }
}
