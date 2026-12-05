import 'package:equatable/equatable.dart';

/// بيانات إشعار رسالة. الإشعار عام بلا محتوى (الرسائل مشفّرة)، وفيه معرّف المحادثة فقط.
class PushPayload extends Equatable {
  const PushPayload(this.conversationId);

  final String conversationId;

  static final _idPattern = RegExp(r'^[A-Za-z0-9_\-]{1,200}$');

  /// يعيد null لأي بيانات غير صالحة (نوع آخر، معرّف مفقود أو فيه محارف مسارات).
  /// التحقق ضروري: المعرّف يدخل في مسار التنقل.
  static PushPayload? parse(Map<String, dynamic> data) {
    final type = data['type'];
    if (type != null && type != 'message') return null;
    final id = data['conversationId'];
    if (id is! String || !_idPattern.hasMatch(id)) return null;
    return PushPayload(id);
  }

  @override
  List<Object?> get props => [conversationId];
}
