import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../models/chat_models.dart';
// import '../../services/chat_service.dart'; // Removed legacy
import '../../modules/chat/one_on_one/one_on_one_service.dart';
import '../../modules/chat/group/group_chat_service.dart';
import '../../modules/chat/community/community_chat_service.dart';
import '../../modules/chat/one_on_one/one_on_one_page.dart';
import '../../modules/chat/group/group_chat_page.dart';
import '../../modules/chat/community/community_chat_page.dart';

class ChatManagementScreen extends StatefulWidget {
  final bool showArchived;

  const ChatManagementScreen({super.key, this.showArchived = true});

  @override
  State<ChatManagementScreen> createState() => _ChatManagementScreenState();
}

class _ChatManagementScreenState extends State<ChatManagementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  // final ChatService _chatService = ChatService(); // Removed legacy
  List<ChatParticipant> _blockedUsers = [];
  bool _isLoadingBlocked = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (!widget.showArchived) {
      _tabController.index = 1;
    }
    _loadBlockedUsers();
  }

  Future<void> _loadBlockedUsers() async {
    setState(() => _isLoadingBlocked = true);
    // Blocked users are usually 1-on-1 concerns
    final users = await context.read<OneOnOneChatService>().getBlockedUsers();
    if (mounted) {
      setState(() {
        _blockedUsers = users;
        _isLoadingBlocked = false;
      });
    }
  }

  Future<void> _unarchiveChat(ChatRoom room) async {
    await _getModularService(room).archiveChat(room.id, false);
    setState(() {});
  }

  Future<void> _unblockUser(String userId) async {
    await context.read<OneOnOneChatService>().unblockUser(userId);
    _loadBlockedUsers();
  }

  dynamic _getModularService(ChatRoom room) {
    if (room.communityId != null) {
      return context.read<CommunityChatService>();
    } else if (room.isGroup) {
      return context.read<GroupChatService>();
    } else {
      return context.read<OneOnOneChatService>();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text('Manage Chats',
            style: GoogleFonts.manrope(
                color: Colors.black, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.black, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF184938),
          unselectedLabelColor: Colors.grey,
          indicatorColor: const Color(0xFF184938),
          tabs: const [
            Tab(text: 'Archived'),
            Tab(text: 'Blocked'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildArchivedList(),
          _buildBlockedList(),
        ],
      ),
    );
  }

  Widget _buildArchivedList() {
    final oneOnOneService = context.watch<OneOnOneChatService>();
    final groupService = context.watch<GroupChatService>();
    final communityService = context.watch<CommunityChatService>();

    final archivedRooms = [
      ...oneOnOneService.chatRooms.where((r) => r.isArchived),
      ...groupService.chatRooms.where((r) => r.isArchived),
      ...communityService.chatRooms.where((r) => r.isArchived),
    ];

    if (archivedRooms.isEmpty) {
      return _buildEmptyState(Icons.archive_outlined, 'No archived chats');
    }

    return ListView.builder(
      itemCount: archivedRooms.length,
      itemBuilder: (context, index) {
        final room = archivedRooms[index];
        final name = room.name ?? room.otherParticipant.displayName;
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: const Color(0xFF184938),
            child: Text(name[0].toUpperCase(),
                style: const TextStyle(color: Colors.white)),
          ),
          title: Text(name,
              style: GoogleFonts.manrope(fontWeight: FontWeight.bold)),
          subtitle: const Text('Archived'),
          trailing: TextButton(
            onPressed: () => _unarchiveChat(room),
            child: const Text('Unarchive',
                style: TextStyle(color: Color(0xFF184938))),
          ),
          onTap: () {
            Widget page;
            if (room.communityId != null) {
              page = CommunityChatPage(roomId: room.id, name: name);
            } else if (room.isGroup) {
              page = GroupChatPage(roomId: room.id, name: name);
            } else {
              page = OneOnOneChatPage(
                  roomId: room.id, otherParticipant: room.otherParticipant);
            }
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => page),
            );
          },
        );
      },
    );
  }

  Widget _buildBlockedList() {
    if (_isLoadingBlocked) {
      return const Center(
          child: CircularProgressIndicator(color: Color(0xFF184938)));
    }

    if (_blockedUsers.isEmpty) {
      return _buildEmptyState(Icons.block_flipped, 'No blocked users');
    }

    return ListView.builder(
      itemCount: _blockedUsers.length,
      itemBuilder: (context, index) {
        final user = _blockedUsers[index];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: Colors.grey[200],
            child: Text(user.displayName[0].toUpperCase(),
                style: const TextStyle(color: Colors.black54)),
          ),
          title: Text(user.displayName,
              style: GoogleFonts.manrope(fontWeight: FontWeight.bold)),
          subtitle: Text('@${user.username}'),
          trailing: OutlinedButton(
            onPressed: () => _unblockUser(user.id),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.redAccent),
            ),
            child: const Text('Unblock',
                style: TextStyle(color: Colors.redAccent)),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(IconData icon, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            message,
            style: GoogleFonts.manrope(
              fontSize: 16,
              color: Colors.grey,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
