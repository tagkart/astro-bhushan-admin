import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_colors.dart';
import '../core/app_text_styles.dart';
import '../models/message.dart';

class MessageBubble extends StatelessWidget {
  final Message message;
  final VoidCallback? onImageTap;
  final void Function(String url, String name)? onFileTap;

  const MessageBubble({
    super.key,
    required this.message,
    this.onImageTap,
    this.onFileTap,
  });

  @override
  Widget build(BuildContext context) {
    // System messages — centered pill
    if (message.sender == MessageSender.system) {
      return _SystemPill(message: message);
    }

    final isAstrologer = message.sender == MessageSender.astrologer;

    return Align(
      alignment: isAstrologer ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        child: Container(
          margin: EdgeInsets.only(
            left: isAstrologer ? 60 : 12,
            right: isAstrologer ? 12 : 60,
            top: 3,
            bottom: 3,
          ),
          decoration: BoxDecoration(
            color: isAstrologer ? AppColors.astrologerBubble : AppColors.userBubble,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isAstrologer ? 16 : 4),
              bottomRight: Radius.circular(isAstrologer ? 4 : 16),
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isAstrologer ? 16 : 4),
              bottomRight: Radius.circular(isAstrologer ? 4 : 16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _buildContent(context, isAstrologer),
                Padding(
                  padding: const EdgeInsets.only(right: 10, bottom: 6, left: 10),
                  child: Text(
                    DateFormat('h:mm a').format(message.time),
                    style: AppTextStyles.caption.copyWith(
                      color: isAstrologer
                          ? Colors.white60
                          : AppColors.textSecondary,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, bool isAstrologer) {
    final textColor = isAstrologer ? Colors.white : AppColors.textPrimary;

    switch (message.type) {
      case MessageType.image:
        return _ImageContent(
          url: message.attachmentUrl ?? '',
          caption: message.body.isNotEmpty ? message.body : null,
          isAstrologer: isAstrologer,
          onTap: onImageTap,
        );

      case MessageType.file:
        return _FileContent(
          name: message.attachmentName ?? 'File',
          url: message.attachmentUrl ?? '',
          caption: message.body.isNotEmpty ? message.body : null,
          isAstrologer: isAstrologer,
          onTap: () => onFileTap?.call(
            message.attachmentUrl ?? '',
            message.attachmentName ?? 'file',
          ),
        );

      case MessageType.call:
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                message.callKind == 'audio'
                    ? Icons.phone
                    : Icons.chat_bubble_outline,
                size: 16,
                color: textColor,
              ),
              const SizedBox(width: 6),
              Text(
                message.body.isNotEmpty
                    ? message.body
                    : '${message.callKind ?? 'Call'} session',
                style: AppTextStyles.bodyMedium.copyWith(color: textColor),
              ),
            ],
          ),
        );

      case MessageType.text:
      default:
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Linkify(
            onOpen: (link) async {
              final uri = Uri.tryParse(link.url);
              if (uri != null) await launchUrl(uri);
            },
            text: message.body,
            style: AppTextStyles.bodyMedium.copyWith(color: textColor),
            linkStyle: AppTextStyles.bodyMedium.copyWith(
              color: isAstrologer ? Colors.white : AppColors.primary,
              decoration: TextDecoration.underline,
            ),
          ),
        );
    }
  }
}

// ── System pill ───────────────────────────────────────────────────────────────

class _SystemPill extends StatelessWidget {
  final Message message;
  const _SystemPill({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          message.body,
          style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

// ── Image content ─────────────────────────────────────────────────────────────

class _ImageContent extends StatelessWidget {
  final String url;
  final String? caption;
  final bool isAstrologer;
  final VoidCallback? onTap;

  const _ImageContent({
    required this.url,
    this.caption,
    required this.isAstrologer,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: onTap,
          child: CachedNetworkImage(
            imageUrl: url,
            width: 220,
            height: 180,
            fit: BoxFit.cover,
            placeholder: (_, __) => Container(
              width: 220,
              height: 180,
              color: Colors.black12,
              child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            errorWidget: (_, __, ___) => Container(
              width: 220,
              height: 180,
              color: Colors.black12,
              child: const Icon(Icons.broken_image, color: Colors.white54),
            ),
          ),
        ),
        if (caption != null && caption!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Text(
              caption!,
              style: AppTextStyles.bodySmall.copyWith(
                color: isAstrologer ? Colors.white : AppColors.textPrimary,
              ),
            ),
          ),
      ],
    );
  }
}

// ── File content ──────────────────────────────────────────────────────────────

class _FileContent extends StatelessWidget {
  final String name;
  final String url;
  final String? caption;
  final bool isAstrologer;
  final VoidCallback onTap;

  const _FileContent({
    required this.name,
    required this.url,
    this.caption,
    required this.isAstrologer,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = isAstrologer ? Colors.white : AppColors.textPrimary;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isAstrologer
                        ? Colors.white24
                        : AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.picture_as_pdf,
                    color: isAstrologer ? Colors.white : AppColors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    name,
                    style: AppTextStyles.bodyMedium
                        .copyWith(color: textColor, fontWeight: FontWeight.w600),
                    maxLines: 2,
                  ),
                ),
              ],
            ),
            if (caption != null && caption!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  caption!,
                  style: AppTextStyles.bodySmall.copyWith(color: textColor),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Tap to open',
                style: AppTextStyles.caption.copyWith(
                  color: isAstrologer ? Colors.white60 : AppColors.primary,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
