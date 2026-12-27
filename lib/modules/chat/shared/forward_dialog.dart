import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'chat_models.dart';
import '../one_on_one/one_on_one_service.dart';
import '../group/group_chat_service.dart';
import '../community/community_chat_service.dart';

class ForwardDialog extends StatefulWidget {
  final ChatMessage message;

  const ForwardDialog({super.key, required this.message});

  @override
  State<ForwardDialog> createState() => _ForwardDialogState();
}

class _ForwardDialogState extends State<ForwardDialog> {
  final Set<String> _selectedRoomIds = {};
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final oneOnOneService = context.watch<OneOnOneChatService>();
    final groupService = context.watch<GroupChatService>();
    final communityService = context.watch<CommunityChatService>();

    final List<ChatRoom> allRooms = [
      ...oneOnOneService.chatRooms,
      ...groupService.chatRooms,
      ...communityService.chatRooms,
    ];

    // Filter out duplicates if any and apply search
    final filteredRooms = allRooms.where((room) {
      final name = room.isGroup ? (room.name ?? 'Group') : room.otherParticipant.displayName;
      return name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Forward Message',
              style: GoogleFonts.manrope(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF152C22),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search chats...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: const Color(0xFFF7F9F6),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: filteredRooms.length,
                itemBuilder: (context, index) {
                  final room = filteredRooms[index];
                  final isSelected = _selectedRoomIds.contains(room.id);
                  final name = room.isGroup ? (room.name ?? 'Group') : room.otherParticipant.displayName;

                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF86CE90).withOpacity(0.2),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: GoogleFonts.manrope(
                          color: const Color(0xFF184938),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    title: Text(
                      name,
                      style: GoogleFonts.manrope(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF152C22),
                      ),
                    ),
                    subtitle: Text(
                      room.communityId != null ? 'Community' : (room.isGroup ? 'Group' : '1-on-1'),
                      style: GoogleFonts.inter(fontSize: 12, color: Colors.grey),
                    ),
                    trailing: Checkbox(
                      value: isSelected,
                      onChanged: (val) {
                        setState(() {
                          if (val == true) {
                            _selectedRoomIds.add(room.id);
                          } else {
                            _selectedRoomIds.remove(room.id);
                          }
                        });
                      },
                      activeColor: const Color(0xFF86CE90),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    ),
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selectedRoomIds.remove(room.id);
                        } else {
                          _selectedRoomIds.add(room.id);
                        }
                      });
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'Cancel',
                    style: GoogleFonts.manrope(
                      color: Colors.grey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _selectedRoomIds.isEmpty
                      ? null
                      : () => _handleForward(context, allRooms),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF86CE90),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: Text(
                    'Forward (${_selectedRoomIds.length})',
                    style: GoogleFonts.manrope(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleForward(BuildContext context, List<ChatRoom> allRooms) async {
    final oneOnOneService = context.read<OneOnOneChatService>();
    final groupService = context.read<GroupChatService>();
    final communityService = context.read<CommunityChatService>();

    Navigator.pop(context); // Close dialog

    int successCount = 0;
    for (final roomId in _selectedRoomIds) {
      try {
        final room = allRooms.firstWhere((r) => r.id == roomId);
        
        if (room.communityId != null) {
          await communityService.sendMessage(
            roomId,
            widget.message.content,
            type: widget.message.messageType,
            isForwarded: true,
          );
        } else if (room.isGroup) {
          await groupService.sendMessage(
            roomId,
            widget.message.content,
            type: widget.message.messageType,
            isForwarded: true,
          );
        } else {
          await oneOnOneService.sendMessage(
            roomId,
            widget.message.content,
            type: widget.message.messageType,
            isForwarded: true,
          );
        }
        successCount++;
      } catch (e) {
        debugPrint('Error forwarding to $roomId: $e');
      }
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Forwarded to $successCount chat(s)'),
          backgroundColor: const Color(0xFF184938),
        ),
      );
    }
  }
}
