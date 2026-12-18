import 'package:flutter/material.dart';
import '../services/api_client.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    required this.apiClient,
    required this.isAuthenticated,
  });

  final ApiClient apiClient;
  final bool isAuthenticated;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  bool _readyToPlay = true;
  final _usernameCtrl = TextEditingController();
  List<Map<String, dynamic>> _friends = [
    {
      'user_id': 'f1',
      'username': 'eren_wr',
      'status': 'accepted',
      'active_game': 'Wild Rift',
      'is_available': true,
    },
    {
      'user_id': 'f2',
      'username': 'mert_pubg',
      'status': 'accepted',
      'active_game': null,
      'is_available': false,
    },
  ];

  @override
  void initState() {
    super.initState();
    if (widget.isAuthenticated) {
      _loadFriends();
    }
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    try {
      final res = await widget.apiClient.get('/api/friends');
      final list = (res['friends'] as List<dynamic>?) ?? [];
      if (!mounted) return;
      setState(() {
        _friends = list.cast<Map<String, dynamic>>();
      });
    } catch (_) {}
  }

  Future<void> _toggleAvailability(bool value) async {
    setState(() => _readyToPlay = value);
    if (!widget.isAuthenticated) return;
    try {
      await widget.apiClient.patch('/api/auth/availability', {'isAvailable': value});
    } catch (_) {}
  }

  Future<void> _sendFriendRequest() async {
    final username = _usernameCtrl.text.trim();
    if (username.isEmpty) return;

    if (!widget.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Arkadaş eklemek için giriş yapmalısınız.')),
      );
      return;
    }

    try {
      await widget.apiClient.post('/api/friends/request', {'username': username});
      _usernameCtrl.clear();
      await _loadFriends();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$username kullanıcısına istek gönderildi.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _acceptFriend(String requesterId) async {
    if (!widget.isAuthenticated) return;
    try {
      await widget.apiClient.post('/api/friends/accept', {'userId': requesterId});
      await _loadFriends();
    } catch (_) {}
  }

  Future<void> _blockUser(String userId) async {
    if (!widget.isAuthenticated) {
      setState(() => _friends.removeWhere((f) => f['user_id'] == userId));
      return;
    }
    try {
      await widget.apiClient.post('/api/friends/block', {'userId': userId});
      await _loadFriends();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sosyal & Lobi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: const Text('Oynamaya Müsaitim'),
            subtitle: const Text('Arkadaşların aktif oyun davetleri gönderebilir'),
            value: _readyToPlay,
            onChanged: _toggleAvailability,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _usernameCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Arkadaş kullanıcı adı...',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _sendFriendRequest,
                child: const Text('Ekle'),
              ),
            ],
          ),
          const Divider(height: 24),
          const Text('Arkadaşlar', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ..._friends.map((friend) {
            final userId = (friend['user_id'] as String?) ?? '';
            final username = (friend['username'] as String?) ?? 'oyuncu';
            final activeGame = friend['active_game'] as String?;
            final isAvailable = (friend['is_available'] as bool?) ?? false;
            final status = (friend['status'] as String?) ?? 'accepted';
            final direction = (friend['direction'] as String?) ?? 'outgoing';
            final subtitle = status == 'pending'
                ? (direction == 'incoming' ? 'Gelen arkadaşlık isteği' : 'Onay bekliyor')
                : (activeGame != null
                    ? 'Şu an oynuyor: $activeGame'
                    : (isAvailable ? 'Oynamaya müsait' : 'Çevrim içi'));
            return Card(
              child: ListTile(
                leading: CircleAvatar(child: Text(username.substring(0, 1).toUpperCase())),
                title: Text(username),
                subtitle: Text(subtitle),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (status == 'pending' && direction == 'incoming')
                      TextButton(
                        onPressed: () => _acceptFriend(userId),
                        child: const Text('Kabul Et'),
                      ),
                    IconButton(
                      icon: const Icon(Icons.block, size: 18),
                      tooltip: 'Engelle',
                      onPressed: () => _blockUser(userId),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
