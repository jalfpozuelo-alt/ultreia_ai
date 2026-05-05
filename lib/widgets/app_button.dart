import 'package:flutter/material.dart';

class AppButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final Duration debounceTime;
  final Color? color;
  final double? width;

  const AppButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.debounceTime = const Duration(milliseconds: 1000),
    this.color,
    this.width,
  });

  @override
  State<AppButton> createState() => _AppButtonStyle();
}

class _AppButtonStyle extends State<AppButton> {
  bool _isProcessing = false;

  void _handleTap() async {
    if (_isProcessing || widget.onPressed == null) return;

    if (mounted) setState(() => _isProcessing = true);

    widget.onPressed!();

    // Bloqueo de seguridad para evitar dobles toques
    await Future.delayed(widget.debounceTime);

    if (mounted) {
      setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color azulOficial = Color(0xFF041E42);
    const Color amarilloOficial = Color(0xFFFFCD00);

    return SizedBox(
      width: widget.width ?? double.infinity,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: widget.color ?? azulOficial,
          foregroundColor:
              widget.color == null ? amarilloOficial : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          elevation: 2,
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        onPressed: _isProcessing ? null : _handleTap,
        child: _isProcessing
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: amarilloOficial))
            : widget.child,
      ),
    );
  }
}
