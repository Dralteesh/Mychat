import '../../domain/entities/conversation.dart';

/// يوحّد النص للبحث: حروف صغيرة، بلا تشكيل ولا تطويل، توحيد الألف والياء والتاء المربوطة،
/// وتحويل الأرقام الهندية (٠-٩ و۰-۹) إلى لاتينية.
String normalizeSearch(String input) {
  final b = StringBuffer();
  for (final r in input.toLowerCase().runes) {
    if ((r >= 0x064B && r <= 0x065F) || r == 0x0670 || r == 0x0640) continue; // تشكيل، ألف خنجرية، تطويل
    if (r >= 0x0660 && r <= 0x0669) {
      b.writeCharCode(0x30 + (r - 0x0660));
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.writeCharCode(0x30 + (r - 0x06F0));
    } else if (r == 0x0623 || r == 0x0625 || r == 0x0622 || r == 0x0671) {
      b.writeCharCode(0x0627); // أ إ آ ٱ → ا
    } else if (r == 0x0649 || r == 0x06CC) {
      b.writeCharCode(0x064A); // ى ی → ي
    } else if (r == 0x0629) {
      b.writeCharCode(0x0647); // ة → ه
    } else if (r == 0x06A9) {
      b.writeCharCode(0x0643); // ک → ك
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}

String _digitsOnly(String s) => normalizeSearch(s).replaceAll(RegExp(r'[^0-9]'), '');

/// صف قابل للبحث: المحادثة مع الاسم المعروض والهاتف ونص آخر رسالة.
class ChatSearchEntry {
  const ChatSearchEntry({required this.conversation, required this.name, this.phone = '', this.preview = ''});

  final Conversation conversation;
  final String name;
  final String phone;
  final String preview;
}

/// يبحث في الاسم والهاتف وآخر رسالة. كل كلمة في الاستعلام يجب أن توجد في مكان ما.
/// الترتيب: الاسم يبدأ بالكلمة الأولى، ثم الاسم يحتويها، ثم الباقي؛ والترتيب الأصلي ثابت داخل كل رتبة.
List<ChatSearchEntry> searchChats(List<ChatSearchEntry> entries, String query) {
  final tokens = normalizeSearch(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty) return entries;

  final ranked = <(int rank, int index, ChatSearchEntry e)>[];
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    final name = normalizeSearch(e.name);
    final preview = normalizeSearch(e.preview);
    final phone = _digitsOnly(e.phone);

    bool has(String t) {
      if (name.contains(t) || preview.contains(t)) return true;
      final isDigits = RegExp(r'^[0-9]+$').hasMatch(t);
      return isDigits && phone.contains(t);
    }

    if (!tokens.every(has)) continue;
    final rank = name.startsWith(tokens.first)
        ? 0
        : tokens.every(name.contains)
            ? 1
            : 2;
    ranked.add((rank, i, e));
  }
  ranked.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final r in ranked) r.$3];
}

class ChatSearchStrings {
  const ChatSearchStrings._(this.ar);
  factory ChatSearchStrings.of(String languageCode) => ChatSearchStrings._(languageCode == 'ar');
  final bool ar;

  String get hint => ar ? 'ابحث بالاسم أو الرقم أو الرسالة' : 'Search name, number or message';
  String get search => ar ? 'بحث' : 'Search';
  String get close => ar ? 'إغلاق البحث' : 'Close search';
  String get clear => ar ? 'مسح' : 'Clear';
  String get noResults => ar ? 'لا نتائج مطابقة' : 'No matching chats';
  String get draft => ar ? 'مسودة: ' : 'Draft: ';
}
