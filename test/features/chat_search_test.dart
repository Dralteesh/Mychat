import 'package:flutter_test/flutter_test.dart';
import 'package:mychat/domain/entities/conversation.dart';
import 'package:mychat/features/chats/chat_search.dart';

ChatSearchEntry e(String id, String name, {String phone = '', String preview = ''}) => ChatSearchEntry(
      conversation: Conversation(id: id, kind: ConversationKind.direct, memberIds: const ['a', 'b']),
      name: name,
      phone: phone,
      preview: preview,
    );

List<String> ids(List<ChatSearchEntry> l) => [for (final x in l) x.conversation.id];

void main() {
  group('normalizeSearch', () {
    test('تشكيل وتطويل وهمزات وياء وتاء مربوطة', () {
      expect(normalizeSearch('أَحْمَد'), normalizeSearch('احمد'));
      expect(normalizeSearch('إيمان'), normalizeSearch('ايمان'));
      expect(normalizeSearch('مصطفى'), normalizeSearch('مصطفي'));
      expect(normalizeSearch('فاطمة'), normalizeSearch('فاطمه'));
      expect(normalizeSearch('مـحـمـد'), 'محمد');
    });
    test('الأرقام الهندية والفارسية إلى لاتينية، والحروف اللاتينية صغيرة', () {
      expect(normalizeSearch('٠٥٠١۲۳'), '050123');
      expect(normalizeSearch('ALI'), 'ali');
    });
  });

  group('searchChats', () {
    final all = [
      e('1', 'Sara Ali', phone: '+966 50 111 2222', preview: 'see you tomorrow'),
      e('2', 'أحمد', phone: '+963 944 555 666', preview: 'مرحبا'),
      e('3', 'Ali Hassan', phone: '+20 100 000 1111', preview: 'ok'),
      e('4', 'فريق العمل', preview: 'اجتماع غدًا مع أحمد'),
    ];

    test('استعلام فارغ يعيد الكل بترتيبه', () {
      expect(ids(searchChats(all, '')), ['1', '2', '3', '4']);
      expect(ids(searchChats(all, '   ')), ['1', '2', '3', '4']);
    });

    test('الاسم يبدأ بالكلمة قبل من يحتويها', () {
      expect(ids(searchChats(all, 'ali')), ['3', '1']);
    });

    test('بحث عربي يتجاوز الهمزة والتشكيل ويصل لنص الرسالة أيضًا', () {
      expect(ids(searchChats(all, 'احمد')), ['2', '4']);
      expect(ids(searchChats(all, 'أَحمد')), ['2', '4']);
    });

    test('البحث بالرقم مع مسافات وأرقام هندية', () {
      expect(ids(searchChats(all, '944')), ['2']);
      expect(ids(searchChats(all, '٩٤٤')), ['2']);
      expect(ids(searchChats(all, '1112222')), ['1']);
      expect(ids(searchChats(all, '111')), ['1', '3']);
    });

    test('كل الكلمات مطلوبة', () {
      expect(ids(searchChats(all, 'sara ali')), ['1']);
      expect(ids(searchChats(all, 'sara hassan')), isEmpty);
    });

    test('الأرقام لا تطابق نصًا حرفيًا في الاسم بالخطأ', () {
      expect(ids(searchChats(all, '2222')), ['1']);
    });

    test('لا نتائج', () {
      expect(searchChats(all, 'zzz'), isEmpty);
    });
  });
}
