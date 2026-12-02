import 'package:flutter/material.dart';
import '../services/api_service.dart';

class ChatScreen extends StatefulWidget {
  static const routeName = '/chat';

  final String role;

  const ChatScreen({super.key, required this.role});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final List<Map<String, String>> _messages = [];
  final TextEditingController _messageController = TextEditingController();
  bool _isLoading = false;

  static const Map<String, Map<String, String>> _defaultCanned = {
    'admin': {
      'Cara tambah user?':
          'Masuk ke menu Admin → Pengguna → Tambah, isi data, simpan.',
      'Bagaimana backup data?':
          'Gunakan fitur Ekspor di Pengaturan → Backup Data.',
      'Setting lokasi?':
          'Di Pengaturan Sistem Anda bisa mengatur radius verifikasi lokasi.',
    },
    'guru': {
      'Cara pakai aplikasi?': 'Buka menu Scan → Pindai QR siswa untuk absensi.',
      'Lihat laporan?':
          'Masuk ke Laporan → pilih tanggal/kelas → lihat ringkasan.',
      'Butuh bantuan?': 'Hubungi admin sekolah atau gunakan menu Bantuan.',
    },
  };

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendUserMessage(String text) async {
    final normalizedText = text.trim();
    if (normalizedText.isEmpty || _isLoading) {
      return;
    }
    if (normalizedText.length > 2000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pesan maksimal 2000 karakter.')),
      );
      return;
    }

    _messageController.clear();
    setState(() {
      _messages.add({'who': 'user', 'text': normalizedText});
      _isLoading = true;
    });

    final history = _messages
        .take(_messages.length - 1)
        .map((message) => <String, String>{
              'role': message['who'] == 'user' ? 'user' : 'assistant',
              'content': message['text'] ?? '',
            })
        .where((message) => (message['content'] ?? '').isNotEmpty)
        .toList()
        .reversed
        .take(10)
        .toList()
        .reversed
        .toList();

    try {
      final answer = await ApiService.instance.sendAiChat(
        message: normalizedText,
        history: history,
      );
      if (!mounted) return;
      setState(() {
        _messages.add({'who': 'bot', 'text': answer});
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages.add({
          'who': 'bot',
          'text': 'Maaf, pesan gagal diproses: ${error.toString().replaceFirst('Exception: ', '')}',
        });
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleKey = widget.role.toLowerCase().contains('admin')
        ? 'admin'
        : 'guru';
    final canned = _defaultCanned[roleKey] ?? {};
    final roleLabel = roleKey == 'admin' ? 'Administrator' : 'Guru';

    return Scaffold(
      appBar: AppBar(title: Text('Chat Bot — $roleLabel')),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length + (_isLoading ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _messages.length) {
                  return const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final m = _messages[index];
                final isUser = m['who'] == 'user';
                return Align(
                  alignment: isUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isUser
                          ? Theme.of(context).colorScheme.primary.withAlpha(200)
                          : Colors.grey[200],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      m['text'] ?? '',
                      style: TextStyle(
                        color: isUser
                            ? Theme.of(context).colorScheme.onPrimary
                            : Colors.black87,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          const Divider(height: 1),

          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Saran cepat:'),
                const SizedBox(height: 6),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.zero,
                    children: canned.keys.map((k) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: OutlinedButton(
                          onPressed: _isLoading ? null : () => _sendUserMessage(k),
                          child: Text(k),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        textInputAction: TextInputAction.send,
                        enabled: !_isLoading,
                        onSubmitted: _sendUserMessage,
                        decoration: const InputDecoration(
                          hintText: 'Tulis pertanyaan...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Kirim',
                      onPressed: _isLoading
                          ? null
                          : () => _sendUserMessage(_messageController.text),
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
