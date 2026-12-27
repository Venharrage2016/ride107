import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/chat_models.dart';
import '../../modules/chat/group/group_chat_service.dart';
import '../../modules/chat/community/community_chat_service.dart';
import '../../services/account_repository.dart';
import '../profile_screen.dart';

class ChatMembersScreen extends StatefulWidget {
  final String roomId;
  final bool isGroup;
  final String? communityId;

  const ChatMembersScreen({
    super.key,
    required this.roomId,
    this.isGroup = false,
    this.communityId,
  });

  @override
  State<ChatMembersScreen> createState() => _ChatMembersScreenState();
}

class _ChatMembersScreenState extends State<ChatMembersScreen> {
  List<ChatMember> _members = [];
  bool _isLoading = true;
  String? _currentUserId;
  ChatMember? _myMemberRecord;

  @override
  void initState() {
    super.initState();
    _currentUserId = Supabase.instance.client.auth.currentUser?.id;
    _fetchMembers();
    _subscribeToMemberChanges();
  }

  Future<void> _fetchMembers() async {
    try {
      List<ChatMember> members;
      if (widget.communityId != null) {
        members = await context.read<CommunityChatService>().getRoomMembers(widget.roomId);
      } else {
        members = await context.read<GroupChatService>().getRoomMembers(widget.roomId);
      }
      
      setState(() {
        _members = members;
        _myMemberRecord = members.firstWhere((m) => m.participant.id == _currentUserId, orElse: () => members.first);
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error fetching members: $e');
      setState(() => _isLoading = false);
    }
  }

  void _subscribeToMemberChanges() {
    Supabase.instance.client
        .channel('public:chat_participants:room=${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_participants',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: widget.roomId,
          ),
          callback: (payload) {
            _fetchMembers();
          },
        )
        .subscribe();
  }

  bool get _iAmAdmin => _myMemberRecord?.isAdmin ?? false;

  void _showMemberOptions(ChatMember member) {
    if (member.participant.id == _currentUserId) return;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('View Profile'),
              onTap: () async {
                Navigator.pop(context);
                final repo = context.read<AccountRepository>();
                final account = await repo.fetchAccountById(member.participant.id);
                if (account != null && mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ProfileScreen(account: account, repository: repo),
                    ),
                  );
                }
              },
            ),
            if (_iAmAdmin) ...[
              if (member.role == 'member')
                ListTile(
                  leading: const Icon(Icons.admin_panel_settings_outlined),
                  title: const Text('Make Admin'),
                  onTap: () => _updateRole(member, 'admin'),
                )
              else if (member.role == 'admin' && _myMemberRecord?.role == 'owner')
                ListTile(
                  leading: const Icon(Icons.remove_moderator_outlined),
                  title: const Text('Dismiss as Admin'),
                  onTap: () => _updateRole(member, 'member'),
                ),
              ListTile(
                leading: const Icon(Icons.person_remove_outlined, color: Colors.red),
                title: const Text('Remove from Group', style: TextStyle(color: Colors.red)),
                onTap: () => _removeMember(member),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _updateRole(ChatMember member, String newRole) async {
    Navigator.pop(context);
    try {
      if (widget.communityId != null) {
        await context.read<CommunityChatService>().updateMemberRole(widget.roomId, member.participant.id, newRole);
      } else {
        await context.read<GroupChatService>().updateMemberRole(widget.roomId, member.participant.id, newRole);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${member.participant.displayName} is now ${newRole == 'admin' ? 'an admin' : 'a member'}')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update role'), backgroundColor: Colors.redAccent),
      );
    }
  }

  Future<void> _removeMember(ChatMember member) async {
    Navigator.pop(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Member'),
        content: Text('Are you sure you want to remove ${member.participant.displayName} from this group?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        if (widget.communityId != null) {
          await context.read<CommunityChatService>().removeMember(widget.roomId, member.participant.id);
        } else {
          await context.read<GroupChatService>().removeMember(widget.roomId, member.participant.id);
        }
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to remove member'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9F6),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text('Members', style: GoogleFonts.manrope(color: Colors.black, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: _members.length,
              itemBuilder: (context, index) {
                final member = _members[index];
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF184938),
                    backgroundImage: member.participant.avatarUrl != null 
                        ? NetworkImage(member.participant.avatarUrl!) 
                        : null,
                    child: member.participant.avatarUrl == null
                        ? Text(member.participant.displayName[0].toUpperCase(), 
                            style: const TextStyle(color: Colors.white))
                        : null,
                  ),
                  title: Text(
                    member.participant.displayName,
                    style: GoogleFonts.manrope(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    member.participant.id == _currentUserId ? 'You' : member.participant.username,
                    style: GoogleFonts.inter(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (member.isAdmin)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF184938).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            member.isOwner ? 'OWNER' : 'ADMIN',
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF184938),
                            ),
                          ),
                        ),
                      if (member.participant.id != _currentUserId)
                        const Icon(Icons.more_vert, color: Colors.grey),
                    ],
                  ),
                  onTap: () => _showMemberOptions(member),
                );
              },
            ),
    );
  }
}
