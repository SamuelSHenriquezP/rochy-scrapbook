import 'package:flutter/material.dart';

class MediaEditorSurface extends StatelessWidget {
  const MediaEditorSurface(
      {super.key, required this.accent, required this.child});

  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.dark(
      primary: accent,
      secondary: const Color(0xFFE7C7B4),
      surface: const Color(0xFF17181B),
    );
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: colors,
        brightness: Brightness.dark,
        iconTheme: IconThemeData(color: colors.onSurface),
      ),
      child: Material(
        color: const Color(0xFF17181B),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: colors.onSurface),
          child: LayoutBuilder(builder: (context, constraints) {
            if (constraints.maxHeight >= 520) return child;
            return SingleChildScrollView(
                child: SizedBox(height: 560, child: child));
          }),
        ),
      ),
    );
  }
}
