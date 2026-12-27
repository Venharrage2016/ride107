import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../models/chat_models.dart';
import '../../../models/local_account.dart';
import '../../../services/account_repository.dart';

class OneOnOneChatService extends ChangeNotifier {
  final SupabaseClient client;
  LocalAccount? _currentUser;
  AccountRepository? _accountRepository;
  String? _activeRoomId;

  OneOnOneChatService({
    required this.client,
    this._accountRepository,
  });

  LocalAccount? get currentUser => _currentUser;
  AccountRepository? get accountRepository => _accountRepository;

  void setAccountRepository(AccountRepository repo) {
    _accountRepository = repo;
  }

  final StreamController<List<ChatRoom>> _chatRoomsController =
      StreamController<List<ChatRoom>>.broadcast();

  Stream<List<ChatRoom>> get chatRoomsStream => _chatRoomsController.stream;

  RealtimeChannel? _roomsChannel;
  RealtimeChannel? _messagesChannel;
  RealtimeChannel? _participantsChannel;
  RealtimeChannel? _profilesChannel;

  final Map<String, ChatRoom> _rooms = {};
  final Map<String, List<ChatMessage>> _messagesCache = {};
  final Map<String, StreamController<List<ChatMessage>>>
      _messageStreamControllers = {};
  final Map<String, StreamController<Set<String>>> _typingStreamControllers = {};
  final Map<String, Set<String>> _typingUsers = {};
  final Map<String, RealtimeChannel> _presenceChannels = {};
  bool _isFetchingRooms = false;
  final Set<String> _fetchingRoomsMessages = {};

  List<ChatRoom> get chatRooms {
    final list = _rooms.values.toList();
    list.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.lastMessageAt.compareTo(a.lastMessageAt);
    });
    return list;
  }

  void setCurrentUser(LocalAccount? user) {
    if (_currentUser?.id != user?.id) {
      _currentUser = user;
      _clearLocalData();
      if (user != null) {
        _fetchInitialRooms(user.id);
        _subscribeToData(user.id);
      }
    }
  }

  void _clearLocalData() {
    _rooms.clear();
    _messagesCache.clear();
    _roomsChannel?.unsubscribe();
    _messagesChannel?.unsubscribe();
    _participantsChannel?.unsubscribe();
    _profilesChannel?.unsubscribe();

    for (final channel in _presenceChannels.values) {
      channel.unsubscribe();
    }
    _presenceChannels.clear();

    for (final controller in _messageStreamControllers.values) {
      controller.close();
    }
    _messageStreamControllers.clear();
    for (final controller in _typingStreamControllers.values) {
      controller.close();
    }
    _typingStreamControllers.clear();
    _typingUsers.clear();
    _notify();
  }

  Future<void> _fetchInitialRooms(String userId) async {
    if (_isFetchingRooms) return;
    _isFetchingRooms = true;

    try {
      // 1-on-1: is_group = false AND community_id IS NULL
      final participantData = await client
          .from('chat_participants')
          .select('room_id, is_muted, is_archived, is_pinned, nickname, chat_rooms!inner(*)')
          .eq('user_id', userId)
          .eq('chat_rooms.is_group', false)
          .isFilter('chat_rooms.community_id', null);
      
      if (participantData.isEmpty) {
        _rooms.clear();
        _notify();
        return;
      }

      final List<String> roomIds = participantData.map((item) => item['room_id'].toString()).toList();
      final Map<String, dynamic> userSettings = {
        for (var p in participantData) p['room_id'].toString(): p
      };

      // Fetch other participants for 1-on-1
      final othersData = await client
          .from('chat_participants')
          .select('room_id, user_id, nickname, profiles(*)')
          .inFilter('room_id', roomIds)
          .neq('user_id', userId);

      final Map<String, ChatParticipant> otherParticipantsMap = {};
      for (final item in othersData) {
        final rId = item['room_id'].toString();
        final profileMap = item['profiles'];
        if (profileMap != null) {
          final participant = ChatParticipant.fromJson(Map<String, dynamic>.from(profileMap));
          otherParticipantsMap[rId] = participant.copyWith(nickname: item['nickname']);
        }
      }

      // Fetch unread counts
      final Map<String, int> unreadCounts = {};
      final unreadResponse = await client
          .from('messages')
          .select('room_id')
          .eq('is_read', false)
          .neq('sender_id', userId)
          .inFilter('room_id', roomIds);
      
      for (final item in unreadResponse) {
        final rid = item['room_id'].toString();
        unreadCounts[rid] = (unreadCounts[rid] ?? 0) + 1;
      }

      // Construct room objects
      for (final item in participantData) {
        final roomId = item['room_id'].toString();
        final roomData = item['chat_rooms'];
        
        final lastMsgRes = await client
            .from('messages')
            .select()
            .eq('room_id', roomId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        
        final lastMessage = lastMsgRes != null ? ChatMessage.fromJson(lastMsgRes) : null;
        final settings = userSettings[roomId];

        _rooms[roomId] = ChatRoom(
          id: roomId,
          isGroup: false,
          lastMessageAt: roomData['last_message_at'] != null
              ? DateTime.parse(roomData['last_message_at'].toString())
              : (lastMessage?.createdAt ?? DateTime.parse(roomData['created_at'])),
          otherParticipant: otherParticipantsMap[roomId] ?? ChatParticipant(id: 'unknown', username: 'User'),
          lastMessage: lastMessage,
          unreadCount: unreadCounts[roomId] ?? 0,
          isMuted: settings?['is_muted'] ?? false,
          isArchived: settings?['is_archived'] ?? false,
          isPinned: settings?['is_pinned'] ?? false,
          themeColor: roomData['theme_color'],
          defaultEmoji: roomData['default_emoji'],
        );
      }
      
      _notify();
    } catch (e) {
      debugPrint('Error fetching 1-on-1 rooms: $e');
    } finally {
      _isFetchingRooms = false;
    }
  }

  void _subscribeToData(String userId) {
    _roomsChannel = client.channel('1on1_rooms')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_rooms',
          callback: (payload) => _handleRoomChange(payload, userId),
        ).subscribe();

    _messagesChannel = client.channel('1on1_messages')
        .onPostgresChanges(
          event: PostgresChangeEvent.all, // Changed from insert to all to handle edits
          schema: 'public',
          table: 'messages',
          callback: (payload) {
            if (payload.eventType == PostgresChangeEvent.insert) {
              _handleNewMessage(payload.newRecord, userId);
            } else if (payload.eventType == PostgresChangeEvent.update) {
              _handleUpdateMessage(payload.newRecord, userId);
            }
          },
        ).subscribe();
  }

  void _handleUpdateMessage(Map<String, dynamic> data, String userId) {
    final msg = ChatMessage.fromJson(data);
    if (_rooms.containsKey(msg.roomId)) {
      final room = _rooms[msg.roomId]!;
      if (room.lastMessage?.id == msg.id) {
        _rooms[msg.roomId] = room.copyWith(lastMessage: msg);
      }
      
      if (_messageStreamControllers.containsKey(msg.roomId)) {
        final cache = _messagesCache[msg.roomId] ?? [];
        final index = cache.indexWhere((m) => m.id == msg.id);
        if (index != -1) {
          cache[index] = msg;
          _messageStreamControllers[msg.roomId]?.add(List<ChatMessage>.from(cache));
        }
      }
      _notify();
    }
  }

  void _handleRoomChange(PostgresChangePayload payload, String userId) {
    if (payload.newRecord['is_group'] == true || payload.newRecord['community_id'] != null) return;
    _fetchInitialRooms(userId);
  }

  void _handleNewMessage(Map<String, dynamic> data, String userId) {
    final msg = ChatMessage.fromJson(data);
    if (_rooms.containsKey(msg.roomId)) {
      final room = _rooms[msg.roomId]!;
      final isFromMe = msg.senderId == userId;
      
      _rooms[msg.roomId] = room.copyWith(
        lastMessageAt: msg.createdAt,
        lastMessage: msg,
        unreadCount: !isFromMe && _activeRoomId != msg.roomId ? room.unreadCount + 1 : room.unreadCount,
      );
      
      if (_messageStreamControllers.containsKey(msg.roomId)) {
        final cache = _messagesCache[msg.roomId] ?? [];
        if (!cache.any((m) => m.id == msg.id)) {
          // Remove optimistic duplicate if it exists
          cache.removeWhere((m) => m.id.startsWith('temp_') && 
              m.senderId == msg.senderId && m.content == msg.content);
          
          cache.insert(0, msg);
          cache.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          _messagesCache[msg.roomId] = cache;
          _messageStreamControllers[msg.roomId]?.add(List<ChatMessage>.from(cache));
        }
      }
      _notify();
    }
  }

  List<ChatMessage> getMessageCache(String roomId) => _messagesCache[roomId] ?? [];

  Stream<List<ChatMessage>> getMessagesStream(String roomId) {
    final controller = _messageStreamControllers.putIfAbsent(
        roomId, () => StreamController<List<ChatMessage>>.broadcast());

    // Emit cached messages immediately if available
    final cached = _messagesCache[roomId];
    if (cached != null) {
      Future.microtask(() {
        if (!controller.isClosed) {
          controller.add(List<ChatMessage>.from(cached));
        }
      });
    }

    // Always trigger a fresh fetch to ensure we have the latest
    _fetchMessages(roomId);

    return controller.stream;
  }

  Future<void> _fetchMessages(String roomId) async {
    if (_fetchingRoomsMessages.contains(roomId)) return;
    _fetchingRoomsMessages.add(roomId);

    try {
      final response = await client
          .from('messages')
          .select()
          .eq('room_id', roomId)
          .order('created_at', ascending: false);
      
      final msgs = (response as List).map((m) => ChatMessage.fromJson(m)).toList();
      _messagesCache[roomId] = msgs;
      
      if (_messageStreamControllers.containsKey(roomId)) {
        _messageStreamControllers[roomId]?.add(msgs);
      }
    } catch (e) {
      debugPrint('Error fetching 1-on-1 messages: $e');
    } finally {
      _fetchingRoomsMessages.remove(roomId);
    }
  }

  Future<void> sendMessage(String roomId, String content,
      {String type = 'text',
      String? filePath,
      ChatMessage? replyTo,
      bool isForwarded = false}) async {
    final String? myId = _currentUser?.id;
    if (myId == null) return;

    String finalContent = content;
    
    if ((type == 'image' || type == 'video' || type == 'file') && filePath != null) {
      try {
        final file = File(filePath);
        final extension = filePath.split('.').last;
        final fileName = '${DateTime.now().millisecondsSinceEpoch}.$extension';
        final storagePath = '$myId/$roomId/$fileName';
        
        await client.storage.from('chat-attachments').upload(
          storagePath,
          file,
          fileOptions: const FileOptions(cacheControl: '3600', upsert: false),
        );
        
        finalContent = client.storage.from('chat-attachments').getPublicUrl(storagePath);
      } catch (e) {
        debugPrint('Error uploading chat attachment: $e');
        rethrow;
      }
    }

    final optimisticMsg = ChatMessage(
      id: 'temp_${DateTime.now().millisecondsSinceEpoch}',
      roomId: roomId,
      senderId: myId,
      content: finalContent,
      messageType: type,
      isRead: true,
      createdAt: DateTime.now(),
      replyToId: replyTo?.id,
      replyToContent: replyTo?.content,
      replyToSenderId: replyTo?.senderId,
      replyToSenderName: replyTo?.senderId == myId ? 'You' : null, // Handle name elsewhere if needed
      isForwarded: isForwarded,
    );

    final room = _rooms[roomId];
    if (room != null) {
      _rooms[roomId] = room.copyWith(
        lastMessageAt: DateTime.now(),
        lastMessage: optimisticMsg,
      );
    }

    _messagesCache[roomId] ??= [];
    _messagesCache[roomId]!.insert(0, optimisticMsg);
    _messageStreamControllers[roomId]?.add(List<ChatMessage>.from(_messagesCache[roomId]!));

    _notify();

    try {
      final Map<String, dynamic> msgData = {
        'room_id': roomId,
        'sender_id': myId,
        'content': finalContent,
        'message_type': type,
        'is_read': false,
        'is_unsent': false,
        'reply_to_id': replyTo?.id,
        'reply_to_content': replyTo?.content,
        'reply_to_sender_id': replyTo?.senderId,
        'reply_to_sender_name': replyTo != null ? await _getSenderName(replyTo.senderId) : null,
        'is_forwarded': isForwarded,
      };

      final response = await client.from('messages').insert(msgData).select().single();
      
      final index = _messagesCache[roomId]?.indexWhere((m) => m.id == optimisticMsg.id) ?? -1;
      if (index != -1) {
        _messagesCache[roomId]![index] = ChatMessage.fromJson(response);
        _messageStreamControllers[roomId]?.add(List<ChatMessage>.from(_messagesCache[roomId]!));
      }
    } catch (e) {
      debugPrint('Error saving message to database: $e');
      _messagesCache[roomId]?.removeWhere((m) => m.id == optimisticMsg.id);
      _messageStreamControllers[roomId]?.add(List<ChatMessage>.from(_messagesCache[roomId]!));
      _notify();
      rethrow;
    }
  }

  Future<String?> _getSenderName(String userId) async {
    if (userId == _currentUser?.id) return 'You';
    try {
      final res = await client.from('profiles').select('first_name, last_name, username').eq('id', userId).maybeSingle();
      if (res != null) {
        final firstName = res['first_name'] as String?;
        final lastName = res['last_name'] as String?;
        final username = res['username'] as String?;
        if (firstName != null && lastName != null) return '$firstName $lastName';
        if (firstName != null) return firstName;
        return username ?? 'User';
      }
    } catch (e) {
      debugPrint('Error getting sender name: $e');
    }
    return null;
  }

  Future<String> getOrCreate1on1Chat(String otherUserId) async {
    try {
      final response = await client.rpc('get_or_create_1on1_chat', params: {
        'other_user_id': otherUserId,
      });

      final String roomId = response.toString();
      if (!_rooms.containsKey(roomId)) {
        if (_currentUser != null) {
          await _fetchInitialRooms(_currentUser!.id);
        }
      }
      return roomId;
    } catch (e) {
      debugPrint('Error in getOrCreate1on1Chat: $e');
      rethrow;
    }
  }

  Future<void> muteChat(String roomId, bool muted) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      await client
          .from('chat_participants')
          .update({'is_muted': muted})
          .eq('room_id', roomId)
          .eq('user_id', myId);

      final room = _rooms[roomId];
      if (room != null) {
        _rooms[roomId] = room.copyWith(isMuted: muted);
        _notify();
      }
    } catch (e) {
      debugPrint('Error muting chat: $e');
      rethrow;
    }
  }

  Future<void> archiveChat(String roomId, bool archived) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      await client
          .from('chat_participants')
          .update({'is_archived': archived})
          .eq('room_id', roomId)
          .eq('user_id', myId);

      final room = _rooms[roomId];
      if (room != null) {
        _rooms[roomId] = room.copyWith(isArchived: archived);
        _notify();
      }
    } catch (e) {
      debugPrint('Error archiving chat: $e');
      rethrow;
    }
  }

  Future<void> pinChat(String roomId, bool pinned) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      await client
          .from('chat_participants')
          .update({'is_pinned': pinned})
          .eq('room_id', roomId)
          .eq('user_id', myId);

      final room = _rooms[roomId];
      if (room != null) {
        _rooms[roomId] = room.copyWith(isPinned: pinned);
        _notify();
      }
    } catch (e) {
      debugPrint('Error pinning chat: $e');
      rethrow;
    }
  }

  Future<void> setNickname(String roomId, String userId, String? nickname) async {
    try {
      await client
          .from('chat_participants')
          .update({'nickname': nickname})
          .eq('room_id', roomId)
          .eq('user_id', userId);

      final room = _rooms[roomId];
      if (room != null && room.otherParticipant.id == userId) {
        _rooms[roomId] = room.copyWith(
          otherParticipant: room.otherParticipant.copyWith(nickname: nickname),
        );
        _notify();
      }
    } catch (e) {
      debugPrint('Error setting nickname: $e');
      rethrow;
    }
  }

  Future<void> updateChatTheme(String roomId, String colorHex) async {
    try {
      await client
          .from('chat_rooms')
          .update({'theme_color': colorHex})
          .eq('id', roomId);

      final room = _rooms[roomId];
      if (room != null) {
        _rooms[roomId] = room.copyWith(themeColor: colorHex);
        _notify();
      }
    } catch (e) {
      debugPrint('Error updating chat theme: $e');
      rethrow;
    }
  }

  Future<void> updateChatEmoji(String roomId, String emoji) async {
    try {
      await client
          .from('chat_rooms')
          .update({'default_emoji': emoji})
          .eq('id', roomId);

      final room = _rooms[roomId];
      if (room != null) {
        _rooms[roomId] = room.copyWith(defaultEmoji: emoji);
        _notify();
      }
    } catch (e) {
      debugPrint('Error updating chat emoji: $e');
      rethrow;
    }
  }

  Future<void> blockUser(String userId) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      await client.from('blocked_users').insert({
        'blocker_id': myId,
        'blocked_id': userId,
      });
      
      if (_currentUser != null) await _fetchInitialRooms(_currentUser!.id);
      _notify();
    } catch (e) {
      debugPrint('Error blocking user: $e');
      rethrow;
    }
  }

  Future<void> unblockUser(String userId) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      await client
          .from('blocked_users')
          .delete()
          .eq('blocker_id', myId)
          .eq('blocked_id', userId);
      
      if (_currentUser != null) await _fetchInitialRooms(_currentUser!.id);
    } catch (e) {
      debugPrint('Error unblocking user: $e');
      rethrow;
    }
  }

  Future<List<ChatParticipant>> getBlockedUsers() async {
    try {
      final response = await client
          .from('blocked_users')
          .select('blocked:profiles!blocked_id(*)')
          .eq('blocker_id', client.auth.currentUser!.id);

      final List<dynamic> data = response;
      return data
          .map((item) => ChatParticipant.fromJson(item['blocked'] as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error fetching blocked users: $e');
      return [];
    }
  }

  Future<List<ChatMessage>> getSharedMedia(String roomId) async {
    try {
      final response = await client
          .from('messages')
          .select()
          .eq('room_id', roomId)
          .inFilter('message_type', ['image', 'video'])
          .eq('is_unsent', false)
          .order('created_at', ascending: false);

      final List<dynamic> data = response;
      return data.map((m) => ChatMessage.fromJson(m as Map<String, dynamic>)).toList();
    } catch (e) {
      debugPrint('Error fetching shared media: $e');
      return [];
    }
  }

  Future<void> deleteChat(String roomId) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      await client.rpc('delete_chat_for_me', params: {
        'p_room_id': roomId,
      });

      _rooms.remove(roomId);
      _notify();
    } catch (e) {
      debugPrint('Error deleting chat: $e');
      rethrow;
    }
  }

  Future<void> editMessage(String roomId, String messageId, String newContent) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      final response = await client
          .from('messages')
          .update({
            'content': newContent,
            'is_edited': true,
          })
          .eq('id', messageId)
          .eq('sender_id', myId)
          .select()
          .single();

      final updatedMsg = ChatMessage.fromJson(response);
      
      if (_messagesCache.containsKey(roomId)) {
        final index = _messagesCache[roomId]!.indexWhere((m) => m.id == messageId);
        if (index != -1) {
          _messagesCache[roomId]![index] = updatedMsg;
          _messageStreamControllers[roomId]?.add(List<ChatMessage>.from(_messagesCache[roomId]!));
        }
      }

      final room = _rooms[roomId];
      if (room?.lastMessage?.id == messageId) {
        _rooms[roomId] = room!.copyWith(lastMessage: updatedMsg);
      }
      _notify();
    } catch (e) {
      debugPrint('Error editing message: $e');
      rethrow;
    }
  }

  Future<void> pinMessage(String roomId, String messageId, bool isPinned) async {
    try {
      final response = await client
          .from('messages')
          .update({'is_pinned': isPinned})
          .eq('id', messageId)
          .select()
          .single();

      final updatedMsg = ChatMessage.fromJson(response);
      _updateMessageInCache(roomId, updatedMsg);
    } catch (e) {
      debugPrint('Error pinning message: $e');
      rethrow;
    }
  }

  void _updateMessageInCache(String roomId, ChatMessage updatedMsg) {
    if (_messagesCache.containsKey(roomId)) {
      final index = _messagesCache[roomId]!.indexWhere((m) => m.id == updatedMsg.id);
      if (index != -1) {
        _messagesCache[roomId]![index] = updatedMsg;
        _messageStreamControllers[roomId]?.add(List<ChatMessage>.from(_messagesCache[roomId]!));
      }
    }

    final room = _rooms[roomId];
    if (room?.lastMessage?.id == updatedMsg.id) {
      _rooms[roomId] = room!.copyWith(lastMessage: updatedMsg);
    }
    _notify();
  }

  Future<List<ChatMessage>> getPinnedMessages(String roomId) async {
    try {
      final response = await client
          .from('messages')
          .select()
          .eq('room_id', roomId)
          .eq('is_pinned', true)
          .order('created_at', ascending: false);

      final List<dynamic> data = response;
      return data.map((m) => ChatMessage.fromJson(m as Map<String, dynamic>)).toList();
    } catch (e) {
      debugPrint('Error fetching pinned messages: $e');
      return [];
    }
  }

  Future<void> deleteMessage(String roomId, String messageId) async {
    await deleteMessageForEveryone(roomId, messageId);
  }

  Future<void> deleteMessageForMe(String roomId, String messageId) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      await client.from('message_deletions').insert({
        'message_id': messageId,
        'user_id': myId,
      });

      if (_messagesCache.containsKey(roomId)) {
        _messagesCache[roomId]!.removeWhere((m) => m.id == messageId);
        _messageStreamControllers[roomId]?.add(List<ChatMessage>.from(_messagesCache[roomId]!));
      }

      final room = _rooms[roomId];
      if (room?.lastMessage?.id == messageId) {
        final newLastMsg = await client
            .from('messages')
            .select()
            .eq('room_id', roomId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        
        if (newLastMsg != null) {
          _rooms[roomId] = room!.copyWith(lastMessage: ChatMessage.fromJson(newLastMsg));
        } else {
          _rooms[roomId] = room!.copyWith(lastMessage: null);
        }
      }
      _notify();
    } catch (e) {
      debugPrint('Error in deleteMessageForMe: $e');
      rethrow;
    }
  }

  Future<void> deleteMessageForEveryone(String roomId, String messageId) async {
    final myId = _currentUser?.id;
    if (myId == null) return;

    try {
      await client
          .from('messages')
          .update({
            'content': 'This message was unsent',
            'message_type': 'text',
            'is_unsent': true,
          })
          .eq('id', messageId)
          .eq('sender_id', myId);
    } catch (e) {
      debugPrint('Error in deleteMessageForEveryone: $e');
      rethrow;
    }
  }

  // Typing indicators
  void _subscribeToRoomPresence(String roomId) {
    final String? myId = _currentUser?.id;
    if (myId == null) return;

    if (_presenceChannels.containsKey(roomId)) return;

    final channel = client.channel('room_presence:$roomId');
    _presenceChannels[roomId] = channel;
    
    channel.onPresenceSync((_) {
      final presenceState = channel.presenceState();
      final Set<String> typing = {};
      
      for (final state in presenceState) {
        for (final presence in state.presences) {
          final map = presence.payload;
          if (map['is_typing'] == true && map['user_id'] != myId) {
            typing.add(map['user_id'].toString());
          }
        }
      }

      _typingUsers[roomId] = typing;
      _typingStreamControllers[roomId]?.add(typing);
    }).subscribe();
  }

  void setTypingStatus(String roomId, bool isTyping) {
    final String? myId = _currentUser?.id;
    if (myId == null) return;

    client.channel('room_presence:$roomId').track({
      'user_id': myId,
      'is_typing': isTyping,
    });
  }

  Stream<Set<String>> getTypingUsersStream(String roomId) {
    if (!_typingStreamControllers.containsKey(roomId)) {
      _typingStreamControllers[roomId] = StreamController<Set<String>>.broadcast();
    }
    _subscribeToRoomPresence(roomId);
    return _typingStreamControllers[roomId]!.stream;
  }

  void setActiveRoom(String? roomId) {
    _activeRoomId = roomId;
    if (roomId != null) {
      markAsRead(roomId);
      _subscribeToRoomPresence(roomId);
    }
  }

  void markAsRead(String roomId) {
    final myId = _currentUser?.id;
    if (myId == null) return;

    client.from('messages').update({'is_read': true})
        .eq('room_id', roomId)
        .neq('sender_id', myId)
        .eq('is_read', false);
    
    final room = _rooms[roomId];
    if (room != null && room.unreadCount > 0) {
      _rooms[roomId] = room.copyWith(unreadCount: 0);
      _notify();
    }
  }

  void _notify() {
    notifyListeners();
    if (!_chatRoomsController.isClosed) {
      _chatRoomsController.add(chatRooms);
    }
  }
}
