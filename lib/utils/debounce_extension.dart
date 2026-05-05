import 'dart:async';
import 'package:flutter/material.dart';

extension DebounceOnTextEditingController on TextEditingController {
  void debounce({
    required Duration duration,
    required void Function(String value) onChanged,
  }) {
    Timer? timer;
    addListener(() {
      if (timer?.isActive ?? false) timer?.cancel();
      timer = Timer(duration, () => onChanged(text));
    });
  }
}
