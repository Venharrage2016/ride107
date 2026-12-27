import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io';
import 'dart:async';
import '../../../models/chat_models.dart';
import '../../../services/account_repository.dart';
import '../../../screens/home/video_player_screen.dart';
import '../../../screens/home/chat_settings_screen.dart';
import '../../../screens/home/find_users_screen.dart';
import 'one_on_one_service.dart';
import '../shared/forward_dialog.dart';

class OneOnOneChatPage extends StatefulWidget {
  final String roomId;
  final ChatParticipant otherParticipant;

  const OneOnOneChatPage({
    super.key,
    required this.roomId,
    required this.otherParticipant,
  });

  @override
  State<OneOnOneChatPage> createState() => _OneOnOneChatPageState();
}

class _OneOnOneChatPageState extends State<OneOnOneChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _messageKeys = {};
  final FocusNode _focusNode = FocusNode();
  final ImagePicker _picker = ImagePicker();
  Timer? _typingTimer;
  ContactRelationship? _relationship;
  bool _isCheckingRelationship = false;
  Color _themeColor = const Color(0xFF86CE90);
  String _defaultEmoji = '👍';
  StreamSubscription? _chatRoomSubscription;
  ChatMessage? _replyMessage;
  ChatMessage? _editingMessage;

  @override
  void initState() {
    super.initState();
    final service = context.read<OneOnOneChatService>();
    service.setActiveRoom(widget.roomId);

    // Initialize theme/emoji
    try {
      final currentRoom = service.chatRooms.firstWhere((r) => r.id == widget.roomId);
      _updateThemeFromRoom(currentRoom);
    } catch (_) {}

    _chatRoomSubscription = service.chatRoomsStream.listen((rooms) {
      try {
        final room = rooms.firstWhere((r) => r.id == widget.roomId);
        if (mounted) {
          setState(() {
            _updateThemeFromRoom(room);
          });
        }
      } catch (_) {}
    });

    _checkRelationship();
  }

  void _updateThemeFromRoom(ChatRoom room) {
    if (room.themeColor != null) {
      _themeColor = Color(int.parse(room.themeColor!.replaceFirst('#', '0xFF')));
    }
    if (room.defaultEmoji != null) {
      _defaultEmoji = room.defaultEmoji!;
    }
  }

  Future<void> _checkRelationship() async {
    final service = context.read<OneOnOneChatService>();
    final repo = service.accountRepository;
    if (repo == null) return;

    setState(() => _isCheckingRelationship = true);
    try {
      final rel = await repo.getContactRelationship(widget.otherParticipant.id);
      if (mounted) {
        setState(() {
          _relationship = rel;
          _isCheckingRelationship = false;
        });
      }
    } catch (e) {
      debugPrint('Error checking relationship: $e');
      if (mounted) {
        setState(() => _isCheckingRelationship = false);
      }
    }
  }

  @override
  void dispose() {
    _chatRoomSubscription?.cancel();
    // Use a small delay or a reference to avoid context issues if needed,
    // but usually calling it here is fine if we have a reference to the service.
    _messageController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    final service = context.read<OneOnOneChatService>();

    if (_editingMessage != null) {
      if (text.isNotEmpty) {
        service.editMessage(widget.roomId, _editingMessage!.id, text);
        _messageController.clear();
        setState(() {
          _editingMessage = null;
        });
        _focusNode.unfocus();
      }
      return;
    }

    if (text.isEmpty && _replyMessage == null) {
      _sendLike();
      return;
    }

    service.setTypingStatus(widget.roomId, false);
    _typingTimer?.cancel();

    service.sendMessage(widget.roomId, text, replyTo: _replyMessage);
    _messageController.clear();
    setState(() {
      _replyMessage = null;
    });
    _scrollToBottom();
    _focusNode.requestFocus();
  }

  void _sendLike() {
    context.read<OneOnOneChatService>().sendMessage(
      widget.roomId,
      _defaultEmoji,
      type: 'like',
      replyTo: _replyMessage,
    );
    setState(() {
      _replyMessage = null;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _jumpToMessage(String messageId) {
    final key = _messageKeys[messageId];
    if (key != null && key.currentContext != null) {
      Scrollable.ensureVisible(
        key.currentContext!,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        alignment: 0.5,
      );
      // Optional: Highlight the message
    } else {
      _showErrorSnackBar('Message not found in current view');
    }
  }

  Future<void> _onPlusIconPressed() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.insert_drive_file_rounded, color: _themeColor),
              title: Text('Files', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(context);
                _pickFile();
              },
            ),
            ListTile(
              leading: Icon(Icons.photo_library_rounded, color: _themeColor),
              title: Text('Photo Gallery', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: Icon(Icons.video_library_rounded, color: _themeColor),
              title: Text('Video Gallery', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(context);
                _pickVideo(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: Icon(Icons.camera_alt_rounded, color: _themeColor),
              title: Text('Take Photo', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: Icon(Icons.videocam_rounded, color: _themeColor),
              title: Text('Record Video', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(context);
                _pickVideo(ImageSource.camera);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.pickFiles();
      if (result.isNotEmpty && result.first.path != null) {
        final file = result.first;
        await _showLoadingOverlay(asyncTask: () async {
          await context.read<OneOnOneChatService>().sendMessage(
            widget.roomId,
            file.name,
            type: 'file',
            filePath: file.path,
          );
        });
        _scrollToBottom();
      }
    } catch (e) {
      _showErrorSnackBar('Failed to send file: $e');
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(source: source);
      if (image != null) {
        await _showLoadingOverlay(asyncTask: () async {
          await context.read<OneOnOneChatService>().sendMessage(
            widget.roomId,
            'Image',
            type: 'image',
            filePath: image.path,
          );
        });
        _scrollToBottom();
      }
    } catch (e) {
      _showErrorSnackBar('Failed to send image: $e');
    }
  }

  Future<void> _pickVideo(ImageSource source) async {
    try {
      final XFile? video = await _picker.pickVideo(source: source);
      if (video != null) {
        await _showLoadingOverlay(asyncTask: () async {
          await context.read<OneOnOneChatService>().sendMessage(
            widget.roomId,
            'Video',
            type: 'video',
            filePath: video.path,
          );
        });
        _scrollToBottom();
      }
    } catch (e) {
      _showErrorSnackBar('Failed to send video: $e');
    }
  }

  Future<void> _showLoadingOverlay({required Future<void> Function() asyncTask}) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Center(
        child: CircularProgressIndicator(color: _themeColor),
      ),
    );
    try {
      await asyncTask();
    } finally {
      if (mounted) Navigator.pop(context);
    }
  }

  void _showForwardDialog(ChatMessage msg) {
    showDialog(
      context: context,
      builder: (context) => ForwardDialog(message: msg),
    );
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _formatTime(DateTime timestamp) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(timestamp.year, timestamp.month, timestamp.day);
    
    final hour = timestamp.hour > 12 ? timestamp.hour - 12 : (timestamp.hour == 0 ? 12 : timestamp.hour);
    final minute = timestamp.minute.toString().padLeft(2, '0');
    final period = timestamp.hour >= 12 ? 'PM' : 'AM';
    final timeStr = '$hour:$minute $period';

    if (date == today) {
      return timeStr;
    } else if (date == today.subtract(const Duration(days: 1))) {
      return 'Yesterday, $timeStr';
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year}, $timeStr';
    }
  }

  String _formatLastSeen(DateTime lastSeen) {
    final diff = DateTime.now().difference(lastSeen);
    if (diff.inMinutes < 1) return 'Active just now';
    if (diff.inMinutes < 60) return 'Active ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Active ${diff.inHours}h ago';
    return 'Active ${diff.inDays}d ago';
  }

  Widget _buildAvatarPlaceholder() {
    final String initial = widget.otherParticipant.displayName[0].toUpperCase();
    return Text(
      initial,
      style: GoogleFonts.manrope(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontSize: 14,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<OneOnOneChatService>();
    const Color chatBgColor = Color(0xFFF7F9F6);
    
    return Scaffold(
      backgroundColor: chatBgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        surfaceTintColor: Colors.white,
        leadingWidth: 40,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8.0),
          child: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF152C22), size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        titleSpacing: 8,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _themeColor,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: widget.otherParticipant.avatarUrl != null
                    ? Image.network(
                        widget.otherParticipant.avatarUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _buildAvatarPlaceholder(),
                      )
                    : _buildAvatarPlaceholder(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.otherParticipant.displayName,
                    style: GoogleFonts.manrope(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF152C22),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  StreamBuilder<Set<String>>(
                    stream: service.getTypingUsersStream(widget.roomId),
                    builder: (context, typingSnapshot) {
                      final isTyping = typingSnapshot.data?.contains(widget.otherParticipant.id) ?? false;
                      
                      if (isTyping) {
                        return Text(
                          'typing...',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: _themeColor,
                            fontWeight: FontWeight.w600,
                            fontStyle: FontStyle.italic,
                          ),
                        );
                      }

                      return Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: widget.otherParticipant.isOnline
                                  ? const Color(0xFF86CE90) 
                                  : const Color(0xFFBDC8C0),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            widget.otherParticipant.isOnline
                                ? 'Active now' 
                                : (widget.otherParticipant.lastSeenAt != null
                                    ? _formatLastSeen(widget.otherParticipant.lastSeenAt!)
                                    : 'Offline'),
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: const Color(0xFF75877C),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_outlined, color: Color(0xFF5E7065)),
            onPressed: () {
              if (service.accountRepository != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => FindUsersScreen(
                      accountRepository: service.accountRepository!,
                      roomId: widget.roomId,
                    ),
                  ),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.info_outline_rounded, color: Color(0xFF5E7065)),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => ChatSettingsScreen(
                    roomId: widget.roomId,
                    otherParticipant: widget.otherParticipant,
                    isGroup: false,
                    onJumpToMessage: _jumpToMessage,
                  ),
                ),
              );
              if (mounted) {
                _checkRelationship();
              }
            },
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(
            color: const Color(0xFFE5EBE6),
            height: 1.0,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: service.getMessagesStream(widget.roomId),
              initialData: service.getMessageCache(widget.roomId),
              builder: (context, snapshot) {
                final messages = snapshot.data ?? [];

                return Column(
                  children: [
                    if (_relationship != null && !_relationship!.isMutual)
                      _buildMutualRequirementBanner(),
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
                        itemCount: messages.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return StreamBuilder<Set<String>>(
                              stream: service.getTypingUsersStream(widget.roomId),
                              builder: (context, typingSnapshot) {
                                final isTyping = typingSnapshot.data?.contains(widget.otherParticipant.id) ?? false;
                                if (!isTyping) return const SizedBox.shrink();
                                
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12.0),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 24,
                                        height: 24,
                                        margin: const EdgeInsets.only(right: 8),
                                        decoration: BoxDecoration(
                                          color: _themeColor.withOpacity(0.1),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          widget.otherParticipant.displayName[0].toUpperCase(),
                                          style: GoogleFonts.manrope(
                                            color: _themeColor,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(color: const Color(0xFFE8EDE9)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: List.generate(3, (i) => 
                                            Container(
                                              width: 4,
                                              height: 4,
                                              margin: const EdgeInsets.symmetric(horizontal: 1),
                                              decoration: BoxDecoration(
                                                color: _themeColor,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          }

                          final msg = messages[index - 1];
                          final isSentByMe = msg.senderId == service.currentUser?.id;
                          final timeStr = _formatTime(msg.createdAt);
                          
                          _messageKeys[msg.id] ??= GlobalKey();

                          bool showTime = false;
                          if (index == messages.length) {
                            showTime = true;
                          } else if (_formatTime(messages[index].createdAt) != timeStr) {
                            showTime = true;
                          }

                          return Column(
                            key: _messageKeys[msg.id],
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (showTime) _buildTimestamp(timeStr),
                              GestureDetector(
                                onLongPress: () => _showMessageOptions(msg),
                                child: msg.isUnsent 
                                    ? _buildMessageBubble(msg, isSentByMe, isUnsent: true)
                                    : msg.messageType == 'like'
                                        ? _buildLikeMessage(msg, isSentByMe)
                                        : msg.messageType == 'image'
                                            ? _buildImageMessage(msg, isSentByMe)
                                            : msg.messageType == 'video'
                                                ? _buildVideoMessage(msg, isSentByMe)
                                                : msg.messageType == 'file'
                                                    ? _buildFileMessage(msg, isSentByMe)
                                                    : _buildMessageBubble(msg, isSentByMe),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Future<void> _showMessageOptions(ChatMessage msg) async {
    final service = context.read<OneOnOneChatService>();
    final isSentByMe = msg.senderId == service.currentUser?.id;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Message Options',
                style: GoogleFonts.manrope(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF152C22),
                ),
              ),
            ),
            if (!msg.isUnsent) ...[
              ListTile(
                leading: Icon(Icons.reply_rounded, color: _themeColor),
                title: Text('Reply', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _replyMessage = msg;
                  });
                  _focusNode.requestFocus();
                },
              ),
              ListTile(
                leading: Icon(Icons.forward_rounded, color: _themeColor),
                title: Text('Forward', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(context);
                  _showForwardDialog(msg);
                },
              ),
              if (isSentByMe && msg.messageType == 'text')
                ListTile(
                  leading: Icon(Icons.edit_rounded, color: _themeColor),
                  title: Text('Edit', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() {
                      _editingMessage = msg;
                      _replyMessage = null;
                      _messageController.text = msg.content;
                    });
                    _focusNode.requestFocus();
                  },
                ),
              ListTile(
                leading: Icon(msg.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded, color: _themeColor),
                title: Text(msg.isPinned ? 'Unpin' : 'Pin', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(context);
                  service.pinMessage(widget.roomId, msg.id, !msg.isPinned);
                },
              ),
            ],
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
              title: Text('Delete for Me', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
              onTap: () async {
                Navigator.pop(context);
                try {
                  await service.deleteMessageForMe(widget.roomId, msg.id);
                } catch (e) {
                  _showErrorSnackBar('Failed to delete: $e');
                }
              },
            ),
            if (isSentByMe && !msg.isUnsent)
              ListTile(
                leading: const Icon(Icons.undo_rounded, color: Colors.redAccent),
                title: Text('Unsend', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
                onTap: () async {
                  Navigator.pop(context);
                  try {
                    await service.deleteMessageForEveryone(widget.roomId, msg.id);
                  } catch (e) {
                    _showErrorSnackBar('Failed to unsend: $e');
                  }
                },
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildLikeMessage(ChatMessage msg, bool isSent) {
    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (msg.isForwarded) _buildForwardedLabel(),
          if (msg.replyToId != null) _buildReplyPreview(msg, isSent),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: msg.content == '👍'
                ? Icon(
                    Icons.thumb_up_alt_rounded,
                    color: const Color(0xFFFBC02D),
                    size: 36,
                    shadows: [
                      Shadow(
                        color: Colors.black.withOpacity(0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  )
                : Text(
                    msg.content,
                    style: const TextStyle(fontSize: 36),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoMessage(ChatMessage msg, bool isSent) {
    final url = msg.content;
    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (msg.isForwarded) _buildForwardedLabel(),
          if (msg.replyToId != null) _buildReplyPreview(msg, isSent),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => VideoPlayerScreen(url: url),
                    ),
                  );
                },
                child: Container(
                  width: 240,
                  height: 160,
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    border: Border.all(color: const Color(0xFFE8EDE9)),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 64),
                      Positioned(
                        bottom: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'VIDEO',
                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileMessage(ChatMessage msg, bool isSent) {
    final url = msg.content;
    final fileName = url.split('/').last.split('?').first;
    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (msg.isForwarded) _buildForwardedLabel(),
          if (msg.replyToId != null) _buildReplyPreview(msg, isSent),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: GestureDetector(
              onTap: () async {
                final uri = Uri.parse(url);
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isSent ? _themeColor.withOpacity(0.1) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE8EDE9)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.insert_drive_file_rounded, color: _themeColor, size: 24),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            fileName,
                            style: GoogleFonts.manrope(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF152C22),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Tap to open',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: const Color(0xFF75877C),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageMessage(ChatMessage msg, bool isSent) {
    final url = msg.content;
    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (msg.isForwarded) _buildForwardedLabel(),
          if (msg.replyToId != null) _buildReplyPreview(msg, isSent),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: 240,
                constraints: const BoxConstraints(maxHeight: 320),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF5EF),
                  border: Border.all(color: const Color(0xFFE8EDE9)),
                ),
                child: Image.network(
                  url,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20.0),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _themeColor,
                        ),
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.broken_image_rounded, color: _themeColor, size: 48),
                          const SizedBox(height: 8),
                          const Text('Failed to load image', style: TextStyle(fontSize: 12)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplyPreview(ChatMessage msg, bool isSent) {
    return GestureDetector(
      onTap: () => _jumpToMessage(msg.replyToId!),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4, left: 32, right: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSent ? _themeColor.withOpacity(0.1) : Colors.grey.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border(
            left: BorderSide(color: _themeColor, width: 4),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              msg.replyToSenderName ?? 'Message',
              style: GoogleFonts.manrope(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: _themeColor,
              ),
            ),
            Text(
              msg.replyToContent ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF5E7065),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForwardedLabel() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, left: 4, right: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.forward_rounded, size: 12, color: Colors.grey[600]),
          const SizedBox(width: 4),
          Text(
            'Forwarded',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontStyle: FontStyle.italic,
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimestamp(String time) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16.0),
      child: Center(
        child: Text(
          time,
          style: GoogleFonts.inter(
            fontSize: 12,
            color: const Color(0xFF75877C),
          ),
        ),
      ),
    );
  }

  Widget _buildSmallAvatarPlaceholder() {
    final String initial = widget.otherParticipant.displayName[0].toUpperCase();
    return Text(
      initial,
      style: GoogleFonts.manrope(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage msg, bool isSent, {bool isUnsent = false}) {
    final screenWidth = MediaQuery.of(context).size.width;
    final double effectiveMaxWidth = screenWidth > 600 ? 500 : screenWidth * 0.8;

    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isSent) ...[
              Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(bottom: 2, right: 8),
                decoration: BoxDecoration(
                  color: _themeColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: widget.otherParticipant.avatarUrl != null
                      ? Image.network(
                          widget.otherParticipant.avatarUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _buildSmallAvatarPlaceholder(),
                        )
                      : _buildSmallAvatarPlaceholder(),
                ),
              ),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment: isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (msg.isForwarded) _buildForwardedLabel(),
                  if (msg.replyToId != null) _buildReplyPreview(msg, isSent),
                  Container(
                    constraints: BoxConstraints(
                      maxWidth: effectiveMaxWidth,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: isUnsent
                          ? (isSent ? const Color(0xFFE8EDE9) : Colors.white)
                          : (isSent ? _themeColor : Colors.white),
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(22),
                        topRight: const Radius.circular(22),
                        bottomLeft: Radius.circular(isSent ? 22 : 6),
                        bottomRight: Radius.circular(isSent ? 6 : 22),
                      ),
                      border: Border.all(
                        color: isUnsent ? const Color(0xFFE8EDE9) : (isSent ? _themeColor : const Color(0xFFE8EDE9)),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          msg.content,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            color: isUnsent
                                ? const Color(0xFF8A998E)
                                : (isSent ? Colors.white : const Color(0xFF152C22)),
                            height: 1.5,
                            fontStyle: isUnsent ? FontStyle.italic : FontStyle.normal,
                          ),
                        ),
                        if (msg.isPinned && !isUnsent)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.push_pin_rounded,
                                  size: 12,
                                  color: isSent ? Colors.white.withOpacity(0.7) : _themeColor.withOpacity(0.7),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Pinned',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    color: isSent ? Colors.white.withOpacity(0.7) : _themeColor.withOpacity(0.7),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (msg.isEdited && !isUnsent)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Edited',
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                color: isSent ? Colors.white.withOpacity(0.7) : const Color(0xFF75877C),
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (isSent) const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildMutualRequirementBanner() {
    final service = context.read<OneOnOneChatService>();
    
    if (_relationship?.iBlockedThem == true) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        color: Colors.red.shade50,
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.block, color: Colors.red),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'You have blocked this user.',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: Colors.red.shade900,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  try {
                    await service.unblockUser(widget.otherParticipant.id);
                    _checkRelationship();
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed: $e')),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Unblock'),
              ),
            ),
          ],
        ),
      );
    }

    if (_relationship?.theyBlockedMe == true) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        color: Colors.grey.shade200,
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: Colors.grey),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'You cannot message this user.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    String message = 'You must be mutual contacts to message.';
    String actionText = 'Add Contact';
    bool showAction = true;

    if (_relationship!.iAddedThem && !_relationship!.theyAddedMe) {
      message = 'Waiting for ${_relationship!.theyAddedMe ? "confirmation" : "them to add you back"}.';
      actionText = 'Request Pending';
      showAction = false;
    } else if (_relationship!.theyAddedMe && !_relationship!.iAddedThem) {
      message = '${widget.otherParticipant.firstName ?? "User"} has added you.';
      actionText = 'Confirm';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: const Color(0xFFFFF9C4), // Light yellow
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline, color: Color(0xFFF57F17)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: const Color(0xFF5D4037),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (showAction) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  try {
                    await service.accountRepository!.addContact(widget.otherParticipant.id);
                    _checkRelationship();
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed: $e')),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _themeColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(actionText),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    final service = context.read<OneOnOneChatService>();
    final bool isBlocked = _relationship?.iBlockedThem == true || _relationship?.theyBlockedMe == true;
    final bool isMutual = (_relationship?.isMutual ?? true) && !isBlocked;
    final bool hasText = _messageController.text.trim().isNotEmpty;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12.0),
      decoration: BoxDecoration(
        color: isMutual ? Colors.white : Colors.grey.shade50,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Opacity(
          opacity: isMutual ? 1.0 : 0.5,
          child: IgnorePointer(
            ignoring: !isMutual,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_replyMessage != null) _buildReplyInputPreview(),
                if (_editingMessage != null) _buildEditInputPreview(),
                Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.add_circle_outline_rounded, color: _themeColor, size: 28),
                      onPressed: _onPlusIconPressed,
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F9F6),
                          borderRadius: BorderRadius.circular(24.0),
                          border: Border.all(color: const Color(0xFFE4ECE5)),
                        ),
                        child: TextField(
                          controller: _messageController,
                          focusNode: _focusNode,
                          onChanged: (val) {
                            setState(() {});
                            service.setTypingStatus(widget.roomId, true);
                            _typingTimer?.cancel();
                            _typingTimer = Timer(const Duration(seconds: 2), () {
                              service.setTypingStatus(widget.roomId, false);
                            });
                          },
                          onSubmitted: (_) => _sendMessage(),
                          textInputAction: TextInputAction.send,
                          maxLines: null,
                          style: GoogleFonts.inter(fontSize: 14),
                          decoration: InputDecoration(
                            hintText: isBlocked ? 'Unblock to message' : (isMutual ? 'Message...' : 'Mutual contact required'),
                            hintStyle: GoogleFonts.inter(
                              color: const Color(0xFF8A998E),
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedScale(
                      scale: hasText || _replyMessage != null || _editingMessage != null ? 1.0 : 0.9,
                      duration: const Duration(milliseconds: 200),
                      child: IconButton(
                        onPressed: _sendMessage,
                        icon: hasText || _replyMessage != null || _editingMessage != null
                          ? Icon(_editingMessage != null ? Icons.check_circle_rounded : Icons.send_rounded, color: _themeColor, size: 26)
                          : (_defaultEmoji == '👍' 
                              ? const Icon(Icons.thumb_up_alt_rounded, color: Color(0xFFFBC02D), size: 26)
                              : Text(_defaultEmoji, style: const TextStyle(fontSize: 26))),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditInputPreview() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9F6),
        borderRadius: BorderRadius.circular(12),
        border: Border(
          left: BorderSide(color: _themeColor, width: 4),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.edit_rounded, size: 16, color: _themeColor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Editing Message',
                  style: GoogleFonts.manrope(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _themeColor,
                  ),
                ),
                Text(
                  _editingMessage!.content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF5E7065),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: () {
              setState(() {
                _editingMessage = null;
                _messageController.clear();
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildReplyInputPreview() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9F6),
        borderRadius: BorderRadius.circular(12),
        border: Border(
          left: BorderSide(color: _themeColor, width: 4),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Replying to ${_replyMessage!.senderId == context.read<OneOnOneChatService>().currentUser?.id ? "yourself" : (widget.otherParticipant.displayName)}',
                  style: GoogleFonts.manrope(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _themeColor,
                  ),
                ),
                Text(
                  _replyMessage!.content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF5E7065),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: () {
              setState(() {
                _replyMessage = null;
              });
            },
          ),
        ],
      ),
    );
  }
}
