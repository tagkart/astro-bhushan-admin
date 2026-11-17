import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../core/constants.dart';
import '../../models/chat.dart';
import '../../models/message.dart';
import '../../providers/message_provider.dart';
import '../../api/chat_api.dart' show ChatApi, ChatSession;
import '../../widgets/active_call_banner.dart';
import 'full_screen_image.dart';

class ChatBoxScreen extends ConsumerStatefulWidget {
  final ChatItem chat;
  const ChatBoxScreen({super.key, required this.chat});

  @override
  ConsumerState<ChatBoxScreen> createState() => _ChatBoxScreenState();
}

class _ChatBoxScreenState extends ConsumerState<ChatBoxScreen>
    with WidgetsBindingObserver {
  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _inputFocus = FocusNode();
  final _picker = ImagePicker();

  bool _showScrollDown = false;
  bool _hasNewMsg = false;
  bool _isUserScrolling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollCtrl.addListener(_onScroll);
    _textCtrl.addListener(() => setState(() {}));
    // Scroll to bottom when keyboard opens
    _inputFocus.addListener(() {
      if (_inputFocus.hasFocus) {
        Future.delayed(const Duration(milliseconds: 350), () {
          _isUserScrolling = false;
          _scrollToBottom(force: true);
        });
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final atBottom = _scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 80;
    if (atBottom) {
      if (_showScrollDown || _hasNewMsg) {
        setState(() { _showScrollDown = false; _hasNewMsg = false; });
      }
      _isUserScrolling = false;
    } else {
      if (!_showScrollDown) setState(() => _showScrollDown = true);
      _isUserScrolling = true;
    }
  }

  void _scrollToBottom({bool animated = true, bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      if (!force && _isUserScrolling) return;
      if (animated) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      } else {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  /// Jump to the latest message and keep re-jumping for a few frames.
  /// ListView.builder only estimates the extent of items not yet built, so a
  /// single jump can land in the middle of the chat.
  void _jumpToBottomSettled() {
    var tries = 0;
    void step() {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      if (++tries < 8) {
        WidgetsBinding.instance.addPostFrameCallback((_) => step());
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => step());
  }

  Future<void> _send() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    _textCtrl.clear();
    _isUserScrolling = false;
    await ref.read(messageProvider(widget.chat.userId).notifier).sendText(text);
    _scrollToBottom(force: true);
  }

  Future<void> _pickAttachment() async {
    _inputFocus.unfocus();
    await Future.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _AttachmentSheet(),
    );
    if (choice == null || !mounted) return;

    const maxBytes = 10 * 1024 * 1024; // 10 MB

    if (choice == 'gallery' || choice == 'camera') {
      final src = choice == 'camera' ? ImageSource.camera : ImageSource.gallery;
      // Resize + recompress before sending: phone photos are often 4-10 MB
      // and some phones save HEIC. A resized pick comes back as a normal
      // JPEG that the server and every browser accept, and uploads faster.
      final xFile = await _picker.pickImage(
        source: src,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (xFile == null || !mounted) return;

      final size = await xFile.length();
      if (size > maxBytes) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Image is too large. Max size is 10 MB.'),
          backgroundColor: AppColors.danger,
        ));
        return;
      }

      _isUserScrolling = false;
      await ref.read(messageProvider(widget.chat.userId).notifier).sendFile(
            filePath: xFile.path, fileName: xFile.name);

    } else if (choice == 'pdf') {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx'],
        withData: false,
      );
      if (result == null || result.files.single.path == null || !mounted) return;
      final f = result.files.single;

      final fileSize = File(f.path!).lengthSync();
      if (fileSize > maxBytes) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('File is too large. Max size is 10 MB.'),
          backgroundColor: AppColors.danger,
        ));
        return;
      }

      _isUserScrolling = false;
      await ref.read(messageProvider(widget.chat.userId).notifier).sendFile(
            filePath: f.path!, fileName: f.name);
    }
    _scrollToBottom(force: true);
  }

  Future<void> _openFile(String url, String name) async {
    try {
      final dir  = await getTemporaryDirectory();
      // Safe filename — replace special chars
      final safe = name.replaceAll(RegExp(r'[^\w.\-]'), '_');
      final path = '${dir.path}/$safe';

      if (!File(path).existsSync()) {
        // Add auth header for files served from our server
        final storage = const FlutterSecureStorage();
        final token   = await storage.read(key: AppConstants.keyToken);
        final dio = Dio();
        if (token != null) {
          dio.options.headers['Authorization'] = 'Bearer $token';
        }
        await dio.download(url, path);
      }
      await OpenFilex.open(path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not open file: $e'),
          backgroundColor: AppColors.danger,
        ));
      }
    }
  }

  Future<void> _endChat() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('End Chat Session'),
        content: Text(
          'End chat with ${widget.chat.name}?\nThis will close the active session.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End Chat'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      try {
        await ChatApi.instance.endChat(widget.chat.userId);
        if (mounted) Navigator.pop(context);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString()),
            backgroundColor: AppColors.danger,
          ));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final msgState = ref.watch(messageProvider(widget.chat.userId));

    ref.listen(messageProvider(widget.chat.userId), (prev, next) {
      final newMessages = (next.messages.length) > (prev?.messages.length ?? 0);
      final initialLoadDone = (prev?.isLoading ?? false) && !next.isLoading;
      if (initialLoadDone) {
        // First load finished — open the chat at the latest message.
        _isUserScrolling = false;
        _jumpToBottomSettled();
      } else if (newMessages) {
        if (_isUserScrolling) {
          setState(() => _hasNewMsg = true);
        } else {
          _scrollToBottom();
        }
      }
      // Show an error once. The provider also changes every 4 s (poll), so
      // without the "changed" check the same error popped up again and again.
      if (next.error != null && next.error != prev?.error && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          backgroundColor: AppColors.danger,
        ));
        Future.microtask(() => ref
            .read(messageProvider(widget.chat.userId).notifier)
            .clearError());
      }
    });

    return Scaffold(
      backgroundColor: AppColors.chatBg,
      resizeToAvoidBottomInset: true,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          // ── Live call banner (only while a call is connecting / live) ──
          const ActiveCallBanner(),

          // ── Green chat-live bar (top, only while a chat session is active) ──
          if (msgState.session != null && msgState.sessionSyncedAt != null)
            _ChatLiveBar(
              session: msgState.session!,
              syncedAt: msgState.sessionSyncedAt!,
              onEndChat: _endChat,
            ),

          // ── Messages list ─────────────────────────────────────────
          Expanded(
            child: Stack(
              children: [
                GestureDetector(
                  onTap: () => FocusScope.of(context).unfocus(),
                  child: _buildMessageList(msgState),
                ),
                // Scroll-to-bottom FAB
                if (_showScrollDown)
                  Positioned(
                    bottom: 12,
                    right: 12,
                    child: _ScrollDownButton(
                      hasNew: _hasNewMsg,
                      onTap: () {
                        _isUserScrolling = false;
                        _scrollToBottom(force: true);
                      },
                    ),
                  ),
              ],
            ),
          ),

          // ── Input bar ─────────────────────────────────────────────
          _MessageComposer(
            controller: _textCtrl,
            focusNode: _inputFocus,
            isSending: msgState.isSending,
            onSend: _send,
            onAttach: _pickAttachment,
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final initials = widget.chat.name.isNotEmpty
        ? widget.chat.name.trim().split(' ').map((w) => w[0]).take(2).join().toUpperCase()
        : '?';

    return AppBar(
      backgroundColor: AppColors.primary,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Colors.white),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        children: [
          // Avatar
          CircleAvatar(
            radius: 19,
            backgroundColor: AppColors.primaryLight,
            child: Text(
              initials,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                fontFamily: 'Poppins',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.chat.name,
                  style: AppTextStyles.titleMedium
                      .copyWith(color: Colors.white, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: [
                    Text(
                      widget.chat.userCode,
                      style: AppTextStyles.caption
                          .copyWith(color: Colors.white60, fontSize: 10),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 1,
                      height: 10,
                      color: Colors.white.withOpacity(0.30),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '₹${widget.chat.walletBalance.toStringAsFixed(2)}',
                      style: AppTextStyles.caption.copyWith(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      actions: const [],
    );
  }

  Widget _buildMessageList(MessageState msgState) {
    if (msgState.isLoading) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (msgState.messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.7),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.chat_bubble_outline,
                  size: 40, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            Text('No messages yet',
                style: AppTextStyles.titleMedium
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text('Say hello to ${widget.chat.name}! 👋',
                style: AppTextStyles.bodySmall),
          ],
        ),
      );
    }

    // Group messages by date
    final messages = msgState.messages;

    return ListView.builder(
      controller: _scrollCtrl,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      itemCount: messages.length,
      itemBuilder: (ctx, i) {
        final msg = messages[i];
        final showDate = i == 0 ||
            !_isSameDay(messages[i - 1].time, msg.time);
        final showAvatar = msg.sender == MessageSender.user &&
            (i == messages.length - 1 ||
                messages[i + 1].sender != MessageSender.user);
        final isFirst = i == 0 ||
            messages[i - 1].sender != msg.sender ||
            showDate;
        final isLast = i == messages.length - 1 ||
            messages[i + 1].sender != msg.sender ||
            !_isSameDay(msg.time, messages[i + 1].time);

        return Column(
          children: [
            if (showDate) _DateSeparator(date: msg.time),
            _PremiumMessageBubble(
              message: msg,
              isFirst: isFirst,
              isLast: isLast,
              showAvatar: showAvatar,
              chatName: widget.chat.name,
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
                  ? () => _openFile(
                      msg.attachmentUrl!, msg.attachmentName ?? 'file')
                  : null,
            ),
          ],
        );
      },
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

// ── Date separator ────────────────────────────────────────────────────────────

class _DateSeparator extends StatelessWidget {
  final DateTime date;
  const _DateSeparator({required this.date});

  String _label() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    if (d == today) return 'Today';
    if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('dd MMM yyyy').format(date);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(child: Divider(color: Colors.black12, thickness: 0.5)),
          const SizedBox(width: 10),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _label(),
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Divider(color: Colors.black12, thickness: 0.5)),
        ],
      ),
    );
  }
}

// ── Premium message bubble ────────────────────────────────────────────────────

class _PremiumMessageBubble extends StatelessWidget {
  final Message message;
  final bool isFirst;
  final bool isLast;
  final bool showAvatar;
  final String chatName;
  final VoidCallback? onImageTap;
  final VoidCallback? onFileTap;

  const _PremiumMessageBubble({
    required this.message,
    required this.isFirst,
    required this.isLast,
    required this.showAvatar,
    required this.chatName,
    this.onImageTap,
    this.onFileTap,
  });

  @override
  Widget build(BuildContext context) {
    // System message
    if (message.sender == MessageSender.system) {
      return _SystemMessage(text: message.body);
    }

    final isMe = message.sender == MessageSender.astrologer;

    // Bubble shape
    const r = Radius.circular(18);
    const rSmall = Radius.circular(4);
    final borderRadius = isMe
        ? BorderRadius.only(
            topLeft: r,
            topRight: isFirst ? r : rSmall,
            bottomLeft: r,
            bottomRight: isLast ? rSmall : r,
          )
        : BorderRadius.only(
            topLeft: isFirst ? r : rSmall,
            topRight: r,
            bottomLeft: isLast ? rSmall : r,
            bottomRight: r,
          );

    return Padding(
      padding: EdgeInsets.only(
        top: isFirst ? 4 : 2,
        bottom: isLast ? 4 : 2,
        left: isMe ? 60 : 8,
        right: isMe ? 8 : 60,
      ),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // User avatar (left side, last in group)
          if (!isMe) ...[
            if (showAvatar)
              CircleAvatar(
                radius: 14,
                backgroundColor: AppColors.primaryLight,
                child: Text(
                  chatName.isNotEmpty ? chatName[0].toUpperCase() : '?',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Poppins',
                  ),
                ),
              )
            else
              const SizedBox(width: 28),
            const SizedBox(width: 6),
          ],

          // Bubble
          Flexible(
            child: Container(
              decoration: BoxDecoration(
                color: isMe ? AppColors.astrologerBubble : AppColors.userBubble,
                borderRadius: borderRadius,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: borderRadius,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _buildContent(isMe),
                    _buildFooter(isMe),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(bool isMe) {
    final textColor =
        isMe ? Colors.white : AppColors.textPrimary;

    switch (message.type) {
      case MessageType.image:
        return _ImageBubble(
          url: message.attachmentUrl ?? '',
          caption: message.body,
          isMe: isMe,
          onTap: onImageTap,
        );

      case MessageType.file:
        return _FileBubble(
          name: message.attachmentName ?? 'File',
          caption: message.body,
          isMe: isMe,
          onTap: onFileTap,
        );

      case MessageType.call:
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.phone, color: textColor, size: 15),
              const SizedBox(width: 6),
              Text(
                message.body.isNotEmpty ? message.body : 'Audio call',
                style: AppTextStyles.bodyMedium.copyWith(color: textColor),
              ),
            ],
          ),
        );

      default:
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
          child: SelectableText(
            message.body,
            style: AppTextStyles.bodyMedium.copyWith(
              color: textColor,
              height: 1.4,
            ),
          ),
        );
    }
  }

  Widget _buildFooter(bool isMe) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 8, bottom: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            DateFormat('h:mm a').format(message.time),
            style: TextStyle(
              fontSize: 10,
              color: isMe ? Colors.white60 : AppColors.textSecondary,
              fontFamily: 'Poppins',
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 3),
            Icon(Icons.done_all, size: 13, color: Colors.white70),
          ],
        ],
      ),
    );
  }
}

// ── System message ────────────────────────────────────────────────────────────

class _SystemMessage extends StatelessWidget {
  final String text;
  const _SystemMessage({required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: AppTextStyles.caption.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

// ── Image bubble ──────────────────────────────────────────────────────────────

class _ImageBubble extends StatelessWidget {
  final String url;
  final String caption;
  final bool isMe;
  final VoidCallback? onTap;

  const _ImageBubble(
      {required this.url,
      required this.caption,
      required this.isMe,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(18)),
            child: CachedNetworkImage(
              imageUrl: url,
              width: 220,
              height: 165,
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(
                width: 220,
                height: 165,
                color: Colors.black12,
                child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              errorWidget: (_, __, ___) => Container(
                width: 220,
                height: 165,
                color: Colors.black12,
                child: const Icon(Icons.broken_image,
                    color: Colors.white54, size: 40),
              ),
            ),
          ),
          if (caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
              child: Text(
                caption,
                style: AppTextStyles.bodySmall.copyWith(
                  color: isMe ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── File bubble ───────────────────────────────────────────────────────────────

class _FileBubble extends StatelessWidget {
  final String name;
  final String caption;
  final bool isMe;
  final VoidCallback? onTap;

  const _FileBubble(
      {required this.name,
      required this.caption,
      required this.isMe,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final textColor = isMe ? Colors.white : AppColors.textPrimary;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isMe ? Colors.white.withOpacity(0.20) : AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.picture_as_pdf,
                  color: isMe ? Colors.white : AppColors.primary, size: 24),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: AppTextStyles.bodySmall.copyWith(
                          color: textColor, fontWeight: FontWeight.w600),
                      maxLines: 2),
                  if (caption.isNotEmpty)
                    Text(caption,
                        style: AppTextStyles.caption
                            .copyWith(color: textColor.withOpacity(0.7))),
                  Text('Tap to open',
                      style: AppTextStyles.caption.copyWith(
                          color: isMe ? Colors.white60 : AppColors.primary,
                          decoration: TextDecoration.underline)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Scroll down button ────────────────────────────────────────────────────────

class _ScrollDownButton extends StatelessWidget {
  final bool hasNew;
  final VoidCallback onTap;
  const _ScrollDownButton({required this.hasNew, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
                color: AppColors.primary.withOpacity(0.4),
                blurRadius: 8,
                offset: const Offset(0, 3))
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(Icons.keyboard_arrow_down,
                color: Colors.white, size: 22),
            if (hasNew)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Message composer ──────────────────────────────────────────────────────────

class _MessageComposer extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isSending;
  final VoidCallback onSend;
  final VoidCallback onAttach;

  const _MessageComposer({
    required this.controller,
    required this.focusNode,
    required this.isSending,
    required this.onSend,
    required this.onAttach,
  });

  @override
  Widget build(BuildContext context) {
    final hasText = controller.text.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      padding: EdgeInsets.only(
        left: 8,
        right: 8,
        top: 8,
        // resizeToAvoidBottomInset=true already shifts the body up.
        // We only add safe-area bottom (home indicator on Android).
        // Do NOT add viewInsets.bottom here — that would double-count the keyboard.
        bottom: MediaQuery.of(context).padding.bottom + 8,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Attach button
          _ComposerIconBtn(
            icon: Icons.attach_file_rounded,
            onTap: onAttach,
            color: AppColors.textSecondary,
          ),

          const SizedBox(width: 4),

          // Text field
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 42, maxHeight: 120),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.border),
              ),
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                style: AppTextStyles.bodyMedium,
                onSubmitted: (_) {
                  if (controller.text.trim().isNotEmpty) onSend();
                },
                decoration: const InputDecoration(
                  hintText: 'Type a message…',
                  hintStyle: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                    fontFamily: 'Poppins',
                  ),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Send button — always visible, greyed when no text
          _SendButton(
            key: const ValueKey('send'),
            isSending: isSending,
            onTap: hasText ? onSend : null,
          ),
        ],
      ),
    );
  }
}

class _ComposerIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  const _ComposerIconBtn(
      {super.key,
      required this.icon,
      required this.onTap,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        child: Icon(icon, color: color, size: 22),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  final bool isSending;
  final VoidCallback? onTap;

  const _SendButton({super.key, required this.isSending, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final active = onTap != null && !isSending;
    return GestureDetector(
      onTap: active ? onTap : null,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.border,
          shape: BoxShape.circle,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: isSending
            ? const Padding(
                padding: EdgeInsets.all(11),
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : Icon(Icons.send_rounded,
                color: active ? Colors.white : AppColors.textSecondary,
                size: 18),
      ),
    );
  }
}

// ── Attachment bottom sheet ───────────────────────────────────────────────────

class _AttachmentSheet extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _AttachOption(
                    icon: Icons.photo_library_rounded,
                    label: 'Gallery',
                    color: Colors.purple,
                    onTap: () => Navigator.pop(context, 'gallery'),
                  ),
                  _AttachOption(
                    icon: Icons.camera_alt_rounded,
                    label: 'Camera',
                    color: Colors.blue,
                    onTap: () => Navigator.pop(context, 'camera'),
                  ),
                  _AttachOption(
                    icon: Icons.picture_as_pdf_rounded,
                    label: 'PDF',
                    color: Colors.red,
                    onTap: () => Navigator.pop(context, 'pdf'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _AttachOption(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 6),
          Text(label,
              style: AppTextStyles.bodySmall
                  .copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── End Chat Banner ───────────────────────────────────────────────────────────

class _ChatLiveBar extends StatefulWidget {
  final ChatSession session;
  final DateTime syncedAt;
  final VoidCallback onEndChat;
  const _ChatLiveBar({
    required this.session,
    required this.syncedAt,
    required this.onEndChat,
  });

  @override
  State<_ChatLiveBar> createState() => _ChatLiveBarState();
}

class _ChatLiveBarState extends State<_ChatLiveBar> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
        const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _fmt(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    // Server elapsed at last sync + time passed locally since then
    final elapsed = widget.session.elapsedSeconds +
        DateTime.now().difference(widget.syncedAt).inSeconds;

    const bold = TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        fontFamily: 'Poppins');
    const normal = TextStyle(
        color: Colors.white, fontSize: 11, fontFamily: 'Poppins');

    return Container(
      width: double.infinity,
      color: const Color(0xFF16A34A),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Chat live · ', style: normal),
                TextSpan(text: _fmt(elapsed), style: bold),
                const TextSpan(text: ' · Charged ', style: normal),
                TextSpan(
                    text: '₹${widget.session.totalCharged.toStringAsFixed(2)}',
                    style: bold),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          GestureDetector(
            onTap: widget.onEndChat,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.stop_circle_outlined,
                      color: Colors.white, size: 13),
                  SizedBox(width: 4),
                  Text('End Chat', style: bold),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
