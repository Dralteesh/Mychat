import '../../domain/entities/conversation.dart';

/// أقصى عدد للمحادثات المثبّتة.
const maxPinnedChats = 3;

/// القائمة الرئيسية: غير المؤرشفة، المثبّتة أولًا (الأحدث تثبيتًا أولًا)، ثم بقية الترتيب كما وصل (الأحدث نشاطًا).
List<Conversation> mainChatList(List<Conversation> all) {
  final active = all.where((c) => !c.isArchived).toList();
  final pinned = active.where((c) => c.isPinned).toList()..sort((a, b) => b.pinnedAt!.compareTo(a.pinnedAt!));
  final rest = active.where((c) => !c.isPinned);
  return [...pinned, ...rest];
}

/// المؤرشفة فقط، بترتيبها الأصلي.
List<Conversation> archivedChatList(List<Conversation> all) => all.where((c) => c.isArchived).toList();

/// هل يمكن تثبيت محادثة أخرى؟ (المؤرشفة لا تُحتسب لأنها لا تظهر في القائمة الرئيسية.)
bool canPinAnother(List<Conversation> all) => all.where((c) => c.isPinned && !c.isArchived).length < maxPinnedChats;

/// نصوص التثبيت والأرشفة (تُنقل إلى arb لاحقًا).
class ChatOrganizeStrings {
  const ChatOrganizeStrings._(this.ar);
  factory ChatOrganizeStrings.of(String languageCode) => ChatOrganizeStrings._(languageCode == 'ar');
  final bool ar;

  String get pin => ar ? 'تثبيت' : 'Pin';
  String get unpin => ar ? 'إلغاء التثبيت' : 'Unpin';
  String get archive => ar ? 'أرشفة' : 'Archive';
  String get unarchive => ar ? 'إلغاء الأرشفة' : 'Unarchive';
  String get archivedTitle => ar ? 'المؤرشفة' : 'Archived';
  String archivedCount(int n) => ar ? 'المؤرشفة ($n)' : 'Archived ($n)';
  String get noArchived => ar ? 'لا محادثات مؤرشفة' : 'No archived chats';
  String get pinLimit => ar ? 'يمكن تثبيت $maxPinnedChats محادثات كحد أقصى' : 'You can pin up to $maxPinnedChats chats';
  String get archivedDone => ar ? 'أُرشفت المحادثة' : 'Chat archived';
  String get undo => ar ? 'تراجع' : 'Undo';
}
