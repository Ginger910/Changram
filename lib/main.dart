import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://vcxcpoaepsixnhpsenbv.supabase.co/rest/v1/',
    anonKey: ' sb_publishable_G2L-DSeCaxnPhRnuOkOzTw_OFlYusLV',
  );
  runApp(const ChangramApp());
}

final sb = Supabase.instance.client;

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
      ),
      home: sb.auth.currentSession == null ? const AuthPage() : const ChatsPage(),
    );
  }
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _user = TextEditingController();
  bool _login = true, _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    try {
      if (_login) {
        await sb.auth.signInWithPassword(email: _email.text.trim(), password: _pass.text.trim());
      } else {
        await sb.auth.signUp(email: _email.text.trim(), password: _pass.text.trim(), data: {'username': _user.text.trim()});
      }
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ChatsPage()));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_login ? 'Вход в Changram' : 'Регистрация')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (!_login) TextField(controller: _user, decoration: const InputDecoration(labelText: 'Юзернейм')),
          TextField(controller: _email, decoration: const InputDecoration(labelText: 'Email')),
          TextField(controller: _pass, obscureText: true, decoration: const InputDecoration(labelText: 'Пароль (мин. 6 символов)')),
          const SizedBox(height: 20),
          ElevatedButton(onPressed: _busy ? null : _go, child: Text(_busy ? 'Ждём...' : (_login ? 'Войти' : 'Создать'))),
          TextButton(onPressed: () => setState(() => _login = !_login), child: Text(_login ? 'Регистрация' : 'Уже есть аккаунт')),
        ]),
      ),
    );
  }
}

class ChatsPage extends StatefulWidget {
  const ChatsPage({super.key});
  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  List<Map<String, dynamic>> _users = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await sb.from('profiles').select().neq('id', sb.auth.currentUser!.id);
    setState(() => _users = List<Map<String, dynamic>>.from(res));
  }

  Future<void> _open(Map<String, dynamic> other) async {
    final me = sb.auth.currentUser!.id;
    final myChats = await sb.from('chat_members').select('chat_id').eq('user_id', me);
    final ids = myChats.map((e) => e['chat_id']).toList();
    String? chatId;
    if (ids.isNotEmpty) {
      final shared = await sb.from('chat_members').select('chat_id').eq('user_id', other['id']).inFilter('chat_id', ids).limit(1);
      if (shared.isNotEmpty) chatId = shared.first['chat_id'];
    }
    if (chatId == null) {
      final created = await sb.from('chats').insert({'is_group': false}).select().single();
      chatId = created['id'];
      await sb.from('chat_members').insert([{'chat_id': chatId, 'user_id': me}, {'chat_id': chatId, 'user_id': other['id']}]);
    }
    if (mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => RoomPage(chatId: chatId!, title: other['username'] ?? 'Чат')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Changram'), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        IconButton(icon: const Icon(Icons.logout), onPressed: () async {
          await sb.auth.signOut();
          if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AuthPage()));
        }),
      ]),
      body: _users.isEmpty
          ? const Center(child: Text('Нет других юзеров.\nСоздай второй аккаунт для теста!', textAlign: TextAlign.center))
          : ListView.builder(itemCount: _users.length, itemBuilder: (_, i) {
              final u = _users[i];
              return ListTile(title: Text(u['username'] ?? 'User'), onTap: () => _open(u));
            }),
    );
  }
}

class RoomPage extends StatefulWidget {
  final String chatId, title;
  const RoomPage({super.key, required this.chatId, required this.title});
  @override
  State<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends State<RoomPage> {
  final _txt = TextEditingController();
  late final _stream = sb.from('messages').stream(primaryKey: ['id']).eq('chat_id', widget.chatId).order('created_at');

  Future<void> _send() async {
    final t = _txt.text.trim();
    if (t.isEmpty) return;
    _txt.clear();
    await sb.from('messages').insert({'chat_id': widget.chatId, 'sender_id': sb.auth.currentUser!.id, 'content': t});
  }

  @override
  Widget build(BuildContext context) {
    final me = sb.auth.currentUser!.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(children: [
        Expanded(child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: _stream,
          builder: (_, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final list = snap.data!;
            return ListView.builder(padding: const EdgeInsets.all(10), itemCount: list.length, itemBuilder: (_, i) {
              final m = list[i];
              final isMe = m['sender_id'] == me;
              return Align(
                alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: isMe ? const Color(0xFF2B5278) : const Color(0xFF182533), borderRadius: BorderRadius.circular(12)),
                  child: Text(m['content'] ?? ''),
                ),
              );
            });
          },
        )),
        Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.only(left: 12), child: TextField(controller: _txt, decoration: const InputDecoration(hintText: 'Сообщение...', border: InputBorder.none)))),
          IconButton(icon: const Icon(Icons.send), onPressed: _send),
        ]),
      ]),
    );
  }
}
