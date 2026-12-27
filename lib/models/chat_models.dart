class ChatMessage {
  final String id;
  final String roomId;
  final String senderId;
  final String content;
  final String messageType;
  final bool isRead;
  final bool isUnsent;
  final DateTime createdAt;
  final String? replyToId;
  final String? replyToContent;
  final String? replyToSenderId;
  final String? replyToSenderName;
  final bool isForwarded;
  final bool isEdited;
  final bool isPinned;

  ChatMessage({
    required this.id,
    required this.roomId,
    required this.senderId,
    required this.content,
    required this.messageType,
    required this.isRead,
    this.isUnsent = false,
    required this.createdAt,
    this.replyToId,
    this.replyToContent,
    this.replyToSenderId,
    this.replyToSenderName,
    this.isForwarded = false,
    this.isEdited = false,
    this.isPinned = false,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id']?.toString() ?? '',
      roomId: json['room_id']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      messageType: json['message_type']?.toString() ?? 'text',
      isRead: json['is_read'] ?? false,
      isUnsent: json['is_unsent'] ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : DateTime.now(),
      replyToId: json['reply_to_id']?.toString(),
      replyToContent: json['reply_to_content']?.toString(),
      replyToSenderId: json['reply_to_sender_id']?.toString(),
      replyToSenderName: json['reply_to_sender_name']?.toString(),
      isForwarded: json['is_forwarded'] ?? false,
      isEdited: json['is_edited'] ?? false,
      isPinned: json['is_pinned'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'room_id': roomId,
      'sender_id': senderId,
      'content': content,
      'message_type': messageType,
      'is_unsent': isUnsent,
      'reply_to_id': replyToId,
      'reply_to_content': replyToContent,
      'reply_to_sender_id': replyToSenderId,
      'reply_to_sender_name': replyToSenderName,
      'is_forwarded': isForwarded,
      'is_edited': isEdited,
      'is_pinned': isPinned,
    };
  }

  ChatMessage copyWith({
    String? id,
    String? roomId,
    String? senderId,
    String? content,
    String? messageType,
    bool? isRead,
    bool? isUnsent,
    DateTime? createdAt,
    String? replyToId,
    String? replyToContent,
    String? replyToSenderId,
    String? replyToSenderName,
    bool? isForwarded,
    bool? isEdited,
    bool? isPinned,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      senderId: senderId ?? this.senderId,
      content: content ?? this.content,
      messageType: messageType ?? this.messageType,
      isRead: isRead ?? this.isRead,
      isUnsent: isUnsent ?? this.isUnsent,
      createdAt: createdAt ?? this.createdAt,
      replyToId: replyToId ?? this.replyToId,
      replyToContent: replyToContent ?? this.replyToContent,
      replyToSenderId: replyToSenderId ?? this.replyToSenderId,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
      isForwarded: isForwarded ?? this.isForwarded,
      isEdited: isEdited ?? this.isEdited,
      isPinned: isPinned ?? this.isPinned,
    );
  }

  bool isSentBy(String userId) => senderId == userId;
}

class ChatRoom {
  final String id;
  final String? name;
  final bool isGroup;
  final DateTime lastMessageAt;
  final ChatParticipant otherParticipant;
  final ChatMessage? lastMessage;
  final int unreadCount;
  final String? communityId;
  final bool isMuted;
  final bool isArchived;
  final bool isPinned;
  final String? themeColor;
  final String? defaultEmoji;

  ChatRoom({
    required this.id,
    this.name,
    required this.isGroup,
    required this.lastMessageAt,
    required this.otherParticipant,
    this.lastMessage,
    this.unreadCount = 0,
    this.communityId,
    this.isMuted = false,
    this.isArchived = false,
    this.isPinned = false,
    this.themeColor,
    this.defaultEmoji,
  });

  ChatRoom copyWith({
    String? id,
    String? name,
    bool? isGroup,
    DateTime? lastMessageAt,
    ChatParticipant? otherParticipant,
    ChatMessage? lastMessage,
    int? unreadCount,
    String? communityId,
    bool? isMuted,
    bool? isArchived,
    bool? isPinned,
    String? themeColor,
    String? defaultEmoji,
  }) {
    return ChatRoom(
      id: id ?? this.id,
      name: name ?? this.name,
      isGroup: isGroup ?? this.isGroup,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      otherParticipant: otherParticipant ?? this.otherParticipant,
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      communityId: communityId ?? this.communityId,
      isMuted: isMuted ?? this.isMuted,
      isArchived: isArchived ?? this.isArchived,
      isPinned: isPinned ?? this.isPinned,
      themeColor: themeColor ?? this.themeColor,
      defaultEmoji: defaultEmoji ?? this.defaultEmoji,
    );
  }
}

class ChatParticipant {
  final String id;
  final String username;
  final String? firstName;
  final String? lastName;
  final String? avatarUrl;
  final DateTime? lastSeenAt;
  final String? nickname;

  ChatParticipant({
    required this.id,
    required this.username,
    this.firstName,
    this.lastName,
    this.avatarUrl,
    this.lastSeenAt,
    this.nickname,
  });

  bool get isOnline {
    if (lastSeenAt == null) return false;
    // Consider online if seen in the last 2 minutes
    return DateTime.now().difference(lastSeenAt!).inMinutes < 2;
  }

  String get displayName {
    if (nickname != null && nickname!.isNotEmpty) return nickname!;
    
    final hasFirst = firstName != null && firstName!.isNotEmpty;
    final hasLast = lastName != null && lastName!.isNotEmpty;
    
    if (hasFirst && hasLast) return '$firstName $lastName';
    if (hasFirst) return firstName!;
    if (hasLast) return lastName!;
    
    return username.isNotEmpty ? username : 'User';
  }

  factory ChatParticipant.fromJson(Map<String, dynamic> json) {
    return ChatParticipant(
      id: json['id']?.toString() ?? '',
      username: json['username'] ?? '',
      firstName: json['first_name'],
      lastName: json['last_name'],
      avatarUrl: json['avatar_url'],
      lastSeenAt: json['last_seen_at'] != null
          ? DateTime.parse(json['last_seen_at'].toString())
          : null,
      nickname: json['nickname'],
    );
  }

  ChatParticipant copyWith({
    String? id,
    String? username,
    String? firstName,
    String? lastName,
    String? avatarUrl,
    DateTime? lastSeenAt,
    String? nickname,
  }) {
    return ChatParticipant(
      id: id ?? this.id,
      username: username ?? this.username,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      nickname: nickname ?? this.nickname,
    );
  }
}

class ChatMember {
  final ChatParticipant participant;
  final String role; // 'owner', 'admin', 'member'
  final DateTime joinedAt;

  ChatMember({
    required this.participant,
    required this.role,
    required this.joinedAt,
  });

  bool get isAdmin => role == 'admin' || role == 'owner';
  bool get isOwner => role == 'owner';

  factory ChatMember.fromJson(Map<String, dynamic> json) {
    return ChatMember(
      participant: ChatParticipant.fromJson(json['profiles'] ?? json),
      role: json['role'] ?? 'member',
      joinedAt: json['joined_at'] != null
          ? DateTime.parse(json['joined_at'].toString())
          : DateTime.now(),
    );
  }
}
