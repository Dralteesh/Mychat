/// فشل خطوة أو أكثر من مسح بيانات الجهاز. بقية الخطوات نُفِّذت.
class LocalWipeException implements Exception {
  const LocalWipeException(this.failedSteps);

  final List<String> failedSteps;

  @override
  String toString() => 'LocalWipeException(${failedSteps.join(', ')})';
}

/// يمسح بيانات هذا الجهاز المحلية: قاعدة البيانات والمفاتيح والوسائط وعلامات الملف الشخصي.
/// الخطوات مستقلة: فشل إحداها لا يمنع الباقي، ثم يُبلَّغ بما فشل.
/// لا يمس السحابة؛ الرسائل المخزّنة هناك مشفّرة بمفتاح الهوية المحذوف فلا تُقرأ بعد ذلك.
class LocalDataWiper {
  LocalDataWiper({
    required Future<void> Function() clearDatabase,
    required Future<void> Function() clearKeys,
    required Future<void> Function() clearFiles,
    required Future<void> Function() clearPrefs,
  }) : _steps = {
          'database': clearDatabase,
          'keys': clearKeys,
          'files': clearFiles,
          'prefs': clearPrefs,
        };

  final Map<String, Future<void> Function()> _steps;

  Future<void> wipe() async {
    final failed = <String>[];
    for (final entry in _steps.entries) {
      try {
        await entry.value();
      } catch (_) {
        failed.add(entry.key);
      }
    }
    if (failed.isNotEmpty) throw LocalWipeException(failed);
  }
}
