import 'package:flutter/foundation.dart';
import 'package:ridewise/modules/chat/community/community_chat_service.dart';
import 'package:ridewise/models/chat_models.dart';
import 'package:ridewise/models/local_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockCommunityChatService extends ChangeNotifier implements CommunityChatService {
  @override
  List<ChatRoom> get chatRooms => [];

  @override
  Stream<List<ChatRoom>> get chatRoomsStream => const Stream.empty();

  @override
  Future<void> refreshChatRooms() async {}

  @override
  void setActiveRoom(String? roomId) {}

  @override
  void setCurrentUser(LocalAccount? user) {}

  @override
  SupabaseClient get client => throw UnimplementedError();
  
  @override
  void markAsRead(String roomId) {}
  
  @override
  void setTypingStatus(String roomId, bool isTyping) {}
  
  @override
  Stream<Set<String>> getTypingUsersStream(String roomId) => const Stream.empty();
  
  @override
  Future<void> sendMessage(
    String roomId,
    String content, {
    String type = 'text',
    String? filePath,
    ChatMessage? replyTo,
    bool isForwarded = false,
  }) async {}

  @override
  Future<void> editMessage(String roomId, String messageId, String newContent) async {}

  @override
  Future<void> pinMessage(String roomId, String messageId, bool isPinned) async {}

  @override
  Future<List<ChatMessage>> getPinnedMessages(String roomId) async => [];

  @override
  List<ChatMessage> getMessageCache(String roomId) => [];
  
  @override
  Stream<List<ChatMessage>> getMessagesStream(String roomId) => const Stream.empty();
  
  @override
  Future<void> archiveChat(String roomId, bool archived) async {}
  
  @override
  Future<List<ChatMessage>> getSharedMedia(String roomId) async => [];
  
  @override
  Future<void> muteChat(String roomId, bool muted) async {}
  
  @override
  Future<void> pinChat(String roomId, bool pinned) async {}
  
  @override
  Future<void> updateChatEmoji(String roomId, String emoji) async {}
  
  @override
  Future<void> updateChatTheme(String roomId, String colorHex) async {}

  @override
  Future<void> deleteMessageForEveryone(String roomId, String messageId) async {}

  @override
  Future<void> deleteChat(String roomId) async {}

  @override
  Future<void> deleteMessage(String roomId, String messageId) async {}

  @override
  Future<void> deleteMessageForMe(String roomId, String messageId) async {}

  @override
  Future<List<ChatMember>> getRoomMembers(String roomId) async => [];

  @override
  Future<void> removeMember(String roomId, String userId) async {}

  @override
  Future<void> updateMemberRole(String roomId, String userId, String role) async {}
}
