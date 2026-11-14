import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../models/chat.dart';
import '../../providers/message_provider.dart';
import '../../widgets/message_bubble.dart';
import 'full_screen_image.dart';

class ChatBoxScreen extends ConsumerStatefulWidget {
  final ChatItem chat;
  const ChatBoxScreen({super.key, required this.chat});

  @override
  ConsumerState<ChatBoxScreen> createState() => _ChatBoxScreenState();
}

class _ChatBoxScreenState extends ConsumerState<ChatBoxScreen> {
  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();

  @override
  void dispose() {
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        if (animated) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        } else {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      }
    });
  }

  Future<void> _send() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    _textCtrl.clear();
    await ref.read(messageProvider(widget.chat.userId).notifier).sendText(text);
    _scrollToBottom();
  }

  Future<void> _pickAttachment() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.image, color: AppColors.primary),
              title: const Text('Photo from Gallery'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: AppColors.primary),
              title: const Text('Take Photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf, color: AppColors.primary),
              title: const Text('PDF Document'),
              onTap: () => Navigator.pop(context, 'pdf'),
            ),
          ],
        ),
      ),
    );

    if (choice == null || !mounted) return;

    if (choice == 'gallery' || choice == 'camera') {
      final src = choice == 'camera' ? ImageSource.camera : ImageSource.gallery;
      final xFile = await _picker.pickImage(source: src, imageQuality: 80);
      if (xFile == null || !mounted) return;
      await ref
          .read(messageProvider(widget.chat.userId).notifier)
          .sendFile(
            filePath: xFile.path,
            fileName: xFile.name,
          );
    } else if (choice == 'pdf') {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (result == null || result.files.single.path == null || !mounted) return;
      final f = result.files.single;
      await ref
          .read(messageProvider(widget.chat.userId).notifier)
          .sendFile(
            filePath: f.path!,
            fileName: f.name,
          );
    }
    _scrollToBottom();
  }

  Future<void> _openFile(String url, String name) async {
    try {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/$name';
      final file = File(path);
      if (!file.existsSync()) {
        await Dio().download(url, path);
      }
      await OpenFilex.open(path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open file: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final msgState = ref.watch(messageProvider(widget.chat.userId));

    // Auto-scroll when new messages arrive
    ref.listen(messageProvider(widget.chat.userId), (prev, next) {
      if ((prev?.messages.length ?? 0) < next.messages.length) {
        _scrollToBottom();
      }
      if (next.error != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.error!),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    });

    return Scaffold(
      backgroundColor: AppColors.chatBg,
      // resizeToAvoidBottomInset: true is default — keyboard pushes everything up
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.chat.name, style: AppTextStyles.titleMedium.copyWith(color: Colors.white)),
            Text(
              '${widget.chat.userCode}  •  ₹${widget.chat.walletBalance.toStringAsFixed(2)}',
              style: AppTextStyles.caption.copyWith(color: Colors.white70),
            ),
          ],
        ),
      ),

      body: Column(
        children: [
          // ── Messages ──────────────────────────────────────────────
          Expanded(
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: Builder(builder: (ctx) {
                if (msgState.isLoading) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }
                if (msgState.messages.isEmpty) {
                  return Center(
                    child: Text(
                      'No messages yet.\nSay hello! 👋',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodyMedium
                          .copyWith(color: AppColors.textSecondary),
                    ),
                  );
                }
                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: msgState.messages.length,
                  itemBuilder: (_, i) {
                    final msg = msgState.messages[i];
                    return MessageBubble(
                      message: msg,
                      onImageTap: msg.attachmentUrl != null
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      FullScreenImage(url: msg.attachmentUrl!),
                                ),
                              )
                          : null,
                      onFileTap: msg.attachmentUrl != null
                          ? (url, name) => _openFile(url, name)
                          : null,
                    );
                  },
                );
              }),
            ),
          ),

          // ── Input bar ─────────────────────────────────────────────
          Container(
            color: Colors.white,
            padding: EdgeInsets.only(
              left: 8,
              right: 8,
              top: 8,
              bottom: MediaQuery.of(context).viewInsets.bottom + 8,
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.attach_file,
                      color: AppColors.textSecondary),
                  onPressed: _pickAttachment,
                ),
                Expanded(
                  child: TextField(
                    controller: _textCtrl,
                    minLines: 1,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Type a message…',
                      filled: true,
                      fillColor: AppColors.background,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: msgState.isSending ? null : _send,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: msgState.isSending
                        ? const Padding(
                            padding: EdgeInsets.all(10),
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send,
                            color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
