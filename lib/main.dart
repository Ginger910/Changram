import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://vcxcpoaepsixnhpsenbv.supabase.co/rest/v1/',
    anonKey: 'sb_publishable_G2L-DSeCaxnPhRnuOkOzTw_OFlYusLV',
  );
  runApp(const ChangramApp());
}

final supabase = Supabase.instance.client;

class ChangramApp extends StatelessWidget {
  const ChangramApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Changram',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E1621),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF17212B)),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF5288C1)),
      ),
      home: supabase.auth.currentSession == null
          ? const AuthScreen()
          : const ChatsScreen(),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  bool _isLogin = true;
  bool _loading = false;

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      if (_isLogin) {
        await supabase.auth.signInWithPassword(
          email: _emailCtrl.text.trim(),
          password: _passCtrl.text.trim(),
        );
      } else {
        await supabase.auth.signUp(
          email: _emailCtrl.text.trim(),
          password: _passCtrl.text.trim(),
          data: {'username': _userCtrl.text.trim()},
        );
      }
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ChatsScreen()),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isLogin ? 'Вход в Changram' : 'Регистрация')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!_isLogin)
              TextField(
                controller: _userCtrl,
                decoration: const InputDecoration(labelText: 'Юзернейм'),
              ),
            TextField(
              controller: _emailCtrl,
              decoration: const InputDecoration(labelText: 'Email (или логин@changram.local)'),
            ),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Пароль (мин. 6 символов)'),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _loading ? null : _submit,
              child: Text(_loading ? 'Загрузка...' : (_isLogin ? 'Войти' : 'Создать аккаунт')),
            ),
            TextButton(
              onPressed: () => setState(() => _isLogin = !_isLogin),
              child: Text(_isLogin ? 'Нет аккаунта? Регистрация' : 'Уже есть аккаунт? Войти'),
            ),
          ],
        ),
      ),
    );
  }
}

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});
  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  List<Map<String, dynamic>> _users = [];

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    final myId = supabase.auth.currentUser!.id;
    final res = await supabase.from('profiles').select().neq('id', myId);
    setState(() => _users = List<Map<String, dynamic>>.from(res));
  }

  Future<void> _openChat(Map<String, dynamic> otherUser) async {
    final myId = supabase.auth.currentUser!.id;
    final otherId = otherUser['id'];

    final myChats = await supabase
        .from('chat_members')
        .select('chat_id')
        .eq('user_id', myId);
    final myChatIds = myChats.map((e) => e['chat_id']).toList();

    String? existingChatId;
    if (myChatIds.isNotEmpty) {
      final shared = await supabase
          .from('chat_members')
          .select('chat_id')
          .eq('user_id', otherId)
          .inFilter('chat_id', myChatIds)
          .limit(1);
      if (shared.isNotEmpty) {
        existingChatId = shared.first['chat_id'];
      }
    }

    if (existingChatId == null) {
      final newChat = await supabase.from('chats').insert({'is_group': false}).select().single();
      existingChatId = newChat['id'];
      await supabase.from('chat_members').insert([
        {'chat_id': existingChatId, 'user_id': myId},
        {'chat_id': existingChatId, 'user_id': otherId},
      ]);
    }

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            chatId: existingChatId!,
            title: otherUser['username'] ?? 'Чат',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Changram'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadUsers),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await supabase.auth.signOut();
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const AuthScreen()),
                );
              }
            },
          ),
        ],
      ),
      body: _users.isEmpty
          ? const Center(child: Text('Пока нет других пользователей.\nЗарегистрируй второй аккаунт для теста!', textAlign: TextAlign.center))
          : ListView.builder(
              itemCount: _users.length,
              itemBuilder: (context, i) {
                final u = _users[i];
                return ListTile(
                  leading: CircleAvatar(child: Text((u['username'] ?? 'U')[0].toUpperCase())),
                  title: Text(u['username'] ?? 'Без имени'),
                  subtitle: Text(u['virtual_phone'] ?? 'Нажми, чтобы написать'),
                  onTap: () => _openChat(u),
                );
              },
            ),
    );
  }
}

class ChatRoomScreen extends StatefulWidget {
  final String chatId;
  final String title;
  const ChatRoomScreen({super.key, required this.chatId, required this.title});

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _msgCtrl = TextEditingController();
  late final Stream<List<Map<String, dynamic>>> _messagesStream;

  @override
  void initState() {
    super.initState();
    _messagesStream = supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('chat_id', widget.chatId)
        .order('created_at', ascending: true);
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    await supabase.from('messages').insert({
      'chat_id': widget.chatId,
      'sender_id': supabase.auth.currentUser!.id,
      'content': text,
    });
  }

  @override
  Widget build(BuildContext context) {
    final myId = supabase.auth.currentUser!.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _messagesStream,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final msgs = snapshot.data!;
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final m = msgs[i];
                    final isMe = m['sender_id'] == myId;
                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isMe ? const Color(0xFF2B5278) : const Color(0xFF182533),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(m['content'] ?? '', style: const TextStyle(fontSize: 16)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            color: const Color(0xFF17212B),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Сообщение...',
                      border: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send, color: Color(0xFF5288C1)),
                  onPressed: _send,
                ),
              ],
            ),
),
],
);
}}
