import 'package:flutter_test/flutter_test.dart';
import 'package:ridewise/models/chat_models.dart';

void main() {
  group('ChatMember Model Tests', () {
    test('ChatMember.fromJson should correctly parse owner role', () {
      final json = {
        'role': 'owner',
        'joined_at': '2023-10-01T12:00:00Z',
        'profiles': {
          'id': 'user123',
          'username': 'johndoe',
          'first_name': 'John',
          'last_name': 'Doe',
          'avatar_url': 'https://example.com/avatar.png',
        }
      };

      final member = ChatMember.fromJson(json);

      expect(member.participant.id, 'user123');
      expect(member.role, 'owner');
      expect(member.isOwner, isTrue);
      expect(member.isAdmin, isTrue);
      expect(member.joinedAt, DateTime.parse('2023-10-01T12:00:00Z'));
    });

    test('ChatMember.fromJson should correctly parse admin role', () {
      final json = {
        'role': 'admin',
        'joined_at': '2023-10-01T12:00:00Z',
        'profiles': {
          'id': 'admin456',
          'username': 'adminuser',
        }
      };

      final member = ChatMember.fromJson(json);

      expect(member.role, 'admin');
      expect(member.isOwner, isFalse);
      expect(member.isAdmin, isTrue);
    });

    test('ChatMember.fromJson should default to member role', () {
      final json = {
        'joined_at': '2023-10-01T12:00:00Z',
        'profiles': {
          'id': 'member789',
          'username': 'regularuser',
        }
      };

      final member = ChatMember.fromJson(json);

      expect(member.role, 'member');
      expect(member.isOwner, isFalse);
      expect(member.isAdmin, isFalse);
    });

    test('ChatMember.isAdmin should return true for owner and admin', () {
      final owner = ChatMember(
        participant: ChatParticipant(id: '1', username: 'u1'),
        role: 'owner',
        joinedAt: DateTime.now(),
      );
      final admin = ChatMember(
        participant: ChatParticipant(id: '2', username: 'u2'),
        role: 'admin',
        joinedAt: DateTime.now(),
      );
      final member = ChatMember(
        participant: ChatParticipant(id: '3', username: 'u3'),
        role: 'member',
        joinedAt: DateTime.now(),
      );

      expect(owner.isAdmin, isTrue);
      expect(admin.isAdmin, isTrue);
      expect(member.isAdmin, isFalse);
    });
  });
}
