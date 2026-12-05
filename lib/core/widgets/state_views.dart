import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'app_button.dart';
import 'ui_strings.dart';

/// حالة فارغة: أيقونة + عنوان + رسالة اختيارية + زر اختياري.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Gaps.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 64, color: t.colorScheme.onSurfaceVariant)),
            const SizedBox(height: Gaps.lg),
            Text(title, style: t.textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: Gaps.sm),
              Text(message!, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Gaps.xl),
              AppButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

/// حالة خطأ مع «إعادة المحاولة».
class AppErrorState extends StatelessWidget {
  const AppErrorState({super.key, this.message, this.onRetry, this.retryLabel});

  final String? message;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    final s = UiStrings.of(context);
    return AppEmptyState(
      icon: Icons.error_outline,
      title: message ?? s.somethingWrong,
      actionLabel: onRetry == null ? null : (retryLabel ?? s.retry),
      onAction: onRetry,
    );
  }
}

/// مستطيل نابض للتحميل (Skeleton). يتوقف النبض إن فعّل المستخدم «تقليل الحركة».
class AppSkeleton extends StatefulWidget {
  const AppSkeleton({super.key, this.width, this.height = 14, this.radius = Corners.sm, this.circle = false});

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  State<AppSkeleton> createState() => _AppSkeletonState();
}

class _AppSkeletonState extends State<AppSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      _c.stop();
      _started = false;
    } else if (!_started) {
      _c.repeat(reverse: true);
      _started = true;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.onSurface;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Container(
          width: widget.circle ? widget.height : widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: base.withAlpha(20 + (_c.value * 25).round()),
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

/// قائمة هياكل (صورة دائرية + سطران) لشاشات القوائم أثناء التحميل.
class AppSkeletonList extends StatelessWidget {
  const AppSkeletonList({super.key, this.count = 8});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = UiStrings.of(context).loading;
    return Semantics(
      label: label,
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        itemBuilder: (_, __) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: Gaps.lg, vertical: Gaps.md),
          child: Row(
            children: [
              AppSkeleton(circle: true, height: 48),
              SizedBox(width: Gaps.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSkeleton(width: 140, height: 14),
                    SizedBox(height: Gaps.sm),
                    AppSkeleton(height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
