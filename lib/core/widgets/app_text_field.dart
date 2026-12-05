import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import 'ui_strings.dart';

/// حقل إدخال موحّد: تسمية، نص مساعد، خطأ، عدّاد أحرف اختياري، وزر مسح.
/// النصوص تُمرَّر من المستدعي (لا نصوص ثابتة هنا).
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.helper,
    this.errorText,
    this.prefixIcon,
    this.maxLength,
    this.showCounter = false,
    this.clearable = false,
    this.clearTooltip,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.minLines = 1,
    this.maxLines = 1,
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;
  final String? helper;

  /// عند عدم null يُعرض بلون الخطأ ويحلّ محلّ [helper].
  final String? errorText;
  final IconData? prefixIcon;
  final int? maxLength;
  final bool showCounter;

  /// يظهر زر مسح عندما يكون الحقل غير فارغ.
  final bool clearable;
  final String? clearTooltip;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final int minLines;
  final int maxLines;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _hidden = widget.obscure;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(covariant AppTextField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    super.dispose();
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  Widget? _suffix() {
    final items = <Widget>[];
    if (widget.obscure) {
      items.add(IconButton(
        tooltip: _hidden ? UiStrings.of(context).showPassword : UiStrings.of(context).hidePassword,
        icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _hidden = !_hidden),
      ));
    }
    if (widget.clearable && widget.enabled && widget.controller.text.isNotEmpty) {
      items.add(IconButton(
        tooltip: widget.clearTooltip,
        icon: const Icon(Icons.close),
        onPressed: () {
          widget.controller.clear();
          widget.onChanged?.call('');
        },
      ));
    }
    if (items.isEmpty) return null;
    return Row(mainAxisSize: MainAxisSize.min, children: items);
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final len = widget.controller.text.characters.length;
    return TextField(
      controller: widget.controller,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      obscureText: _hidden,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      minLines: widget.obscure ? 1 : widget.minLines,
      maxLines: widget.obscure ? 1 : widget.maxLines,
      inputFormatters: [
        if (widget.maxLength != null) LengthLimitingTextInputFormatter(widget.maxLength),
        ...?widget.inputFormatters,
      ],
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        helperText: hasError ? null : widget.helper,
        errorText: hasError ? widget.errorText : null,
        errorMaxLines: 3,
        helperMaxLines: 3,
        prefixIcon: widget.prefixIcon == null ? null : Icon(widget.prefixIcon),
        suffixIcon: _suffix(),
        counterText: widget.showCounter && widget.maxLength != null ? '$len/${widget.maxLength}' : '',
      ),
    );
  }
}
