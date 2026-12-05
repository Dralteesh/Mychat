import 'package:equatable/equatable.dart';

/// جهاز مسجّل لاستقبال الإشعارات الدفعية. المعرّف ثابت لكل تثبيت، والرمز يتجدد.
class DeviceRegistration extends Equatable {
  const DeviceRegistration({required this.id, required this.token, required this.platform});

  final String id;

  /// رمز FCM.
  final String token;

  /// android | ios
  final String platform;

  @override
  List<Object?> get props => [id, token, platform];
}
