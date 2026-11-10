import 'package:flutter/material.dart';

import '../../../theme/qoima_design.dart';

/// Импорт пен интеграция экрандарының ортақ бөлшектері.

class IntgNotice extends StatelessWidget {
  final String text;
  final String tone; // amber|blue
  const IntgNotice({super.key, required this.text, this.tone = 'amber'});

  @override
  Widget build(BuildContext context) {
    final amber = tone == 'amber';
    final fg = amber ? cAmberInk : cBlueInk;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: amber ? cAmberTint : cBlueTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded, size: 16, color: fg),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: manrope(12, FontWeight.w600, color: fg, height: 1.4)),
        ),
      ]),
    );
  }
}

/// Қарапайым ашылмалы тізім (кілт → көрсетілетін мәтін).
class IntgDropdown<T> extends StatelessWidget {
  final T? value;
  final Map<T, String> items;
  final String? hint;
  final bool clearable;
  final ValueChanged<T?>? onChanged;
  const IntgDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.clearable = false,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: cSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: value != null ? cGreen : cLine),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T?>(
            value: value,
            isExpanded: true,
            dropdownColor: cSurface,
            icon: Icon(Icons.expand_more_rounded, color: cInk3),
            hint: Text(hint ?? '',
                style: manrope(13, FontWeight.w600, color: cInk3)),
            style: manrope(13, FontWeight.w600, color: cInk),
            items: [
              if (clearable)
                DropdownMenuItem<T?>(
                  value: null,
                  child: Text(hint ?? '—',
                      style: manrope(13, FontWeight.w600, color: cInk3)),
                ),
              for (final e in items.entries)
                DropdownMenuItem<T?>(
                  value: e.key,
                  child: Text(e.value,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      );
}

class IntgToggle extends StatelessWidget {
  final bool value;
  final String title;
  final String subtitle;
  final ValueChanged<bool>? onChanged;
  const IntgToggle({
    super.key,
    required this.value,
    required this.title,
    required this.subtitle,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(children: [
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: manrope(13.5, FontWeight.w700, color: cInk)),
                  Text(subtitle,
                      style: manrope(11.5, FontWeight.w500,
                          color: cInk3, height: 1.35)),
                ]),
          ),
          const SizedBox(width: 10),
          Switch.adaptive(
            value: value,
            activeTrackColor: cGreen,
            onChanged: onChanged,
          ),
        ]),
      );
}
