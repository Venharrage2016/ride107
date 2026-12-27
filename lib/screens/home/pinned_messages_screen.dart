import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../models/chat_models.dart';
import '../../modules/chat/one_on_one/one_on_one_service.dart';
import '../../modules/chat/group/group_chat_service.dart';
import '../../modules/chat/community/community_chat_service.dart';

class PinnedMessagesScreen extends StatefulWidget {
  final String roomId;
  final bool isGroup;
  final String? communityId;
  final Function(String messageId)? onJumpToMessage;

  const PinnedMessagesScreen({
    super.key,
    required this.roomId,
    this.isGroup = false,
    this.communityId,
    this.onJumpToMessage,
  });

  @override
  State<PinnedMessagesScreen> createState() => _PinnedMessagesScreenState();
}

class _PinnedMessagesScreenState extends State<PinnedMessagesScreen> {
  List<ChatMessage> _pinnedMessages = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPinnedMessages();
  }

  Future<void> _loadPinnedMessages() async {
    List<ChatMessage> pinned = [];
    try {
      if (widget.communityId != null) {
        pinned = await context.read<CommunityChatService>().getPinnedMessages(widget.roomId);
      } else if (widget.isGroup) {
        pinned = await context.read<GroupChatService>().getPinnedMessages(widget.roomId);
      } else {
        pinned = await context.read<OneOnOneChatService>().getPinnedMessages(widget.roomId);
      }
    } catch (e) {
      debugPrint('Error loading pinned messages: $e');
    }

    if (mounted) {
      setState(() {
        _pinnedMessages = pinned;
        _isLoading = false;
      });
    }
  }

  Future<void> _unpinMessage(ChatMessage msg) async {
    try {
      if (widget.communityId != null) {
        await context.read<CommunityChatService>().pinMessage(widget.roomId, msg.id, false);
      } else if (widget.isGroup) {
        await context.read<GroupChatService>().pinMessage(widget.roomId, msg.id, false);
      } else {
        await context.read<OneOnOneChatService>().pinMessage(widget.roomId, msg.id, false);
      }
      setState(() {
        _pinnedMessages.removeWhere((m) => m.id == msg.id);
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to unpin message')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9F6),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text('Pinned Messages',
            style: GoogleFonts.manrope(
                color: Colors.black, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.black, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF184938)))
          : _pinnedMessages.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: _pinnedMessages.length,
                  itemBuilder: (context, index) {
                    final msg = _pinnedMessages[index];
                    return _buildPinnedMessageTile(msg);
                  },
                ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.push_pin_outlined, size: 64, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            'No pinned messages yet',
            style: GoogleFonts.manrope(
              fontSize: 16,
              color: Colors.grey,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Long press any message to pin it to the top of this list.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 14,
                color: Colors.grey[500],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPinnedMessageTile(ChatMessage msg) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            if (widget.onJumpToMessage != null) {
              Navigator.pop(context);
              widget.onJumpToMessage!(msg.id);
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.push_pin_rounded, size: 14, color: Colors.redAccent.withOpacity(0.7)),
                    const SizedBox(width: 8),
                    Text(
                      'Pinned',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.redAccent.withOpacity(0.7),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: Colors.grey),
                      onPressed: () => _unpinMessage(msg),
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  msg.content,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    color: const Color(0xFF152C22),
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatDate(msg.createdAt),
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.grey,
                      ),
                    ),
                    Text(
                      'Jump to message',
                      style: GoogleFonts.manrope(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF184938),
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

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}
