import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/repositories/user_directory.dart';
import '../../domain/validators/input_validators.dart';
import '../../services/sync/chat_service.dart';
import 'chat_providers.dart';

enum NewChatError { invalidPhone, notFound, self, network, unavailable }

class NewChatState extends Equatable {
  const NewChatState({this.busy = false, this.error});

  final bool busy;
  final NewChatError? error;

  @override
  List<Object?> get props => [busy, error];
}

/// بحث عن مستخدم برقم هاتفه وفتح محادثة فردية معه.
class NewChatController extends StateNotifier<NewChatState> {
  NewChatController({required UserDirectory? directory, required ChatService? chats, required String? myUid})
      : _directory = directory,
        _chats = chats,
        _myUid = myUid,
        super(const NewChatState());

  final UserDirectory? _directory;
  final ChatService? _chats;
  final String? _myUid;

  /// يعيد معرّف المحادثة عند النجاح.
  Future<String?> start(String rawPhone) async {
    if (state.busy) return null;
    final phone = InputValidators.normalizePhone(rawPhone);
    if (phone == null) {
      state = const NewChatState(error: NewChatError.invalidPhone);
      return null;
    }
    final directory = _directory;
    final chats = _chats;
    if (directory == null || chats == null || _myUid == null) {
      state = const NewChatState(error: NewChatError.unavailable);
      return null;
    }

    state = const NewChatState(busy: true);
    try {
      final user = await directory.findByPhone(phone);
      if (!mounted) return null;
      if (user == null || user.publicKey.isEmpty) {
        state = const NewChatState(error: NewChatError.notFound);
        return null;
      }
      if (user.uid == _myUid) {
        state = const NewChatState(error: NewChatError.self);
        return null;
      }
      final id = await chats.openDirect(user);
      if (mounted) state = const NewChatState();
      return id;
    } catch (_) {
      if (mounted) state = const NewChatState(error: NewChatError.network);
      return null;
    }
  }
}

final newChatControllerProvider = StateNotifierProvider.autoDispose<NewChatController, NewChatState>((ref) {
  final enabled = ref.watch(syncEngineProvider) != null;
  return NewChatController(
    directory: enabled ? ref.watch(userDirectoryProvider) : null,
    chats: ref.watch(chatServiceProvider),
    myUid: ref.watch(myUidProvider),
  );
});
