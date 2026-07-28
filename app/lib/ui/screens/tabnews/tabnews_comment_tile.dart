import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/providers.dart';
import '../../../domain/reader_settings.dart';
import '../../../domain/tabnews/comment.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../widgets/safe_markdown_body.dart';

const _depthColors = <Color>[
  Color(0xFF4CAF50),
  Color(0xFF2196F3),
  Color(0xFFFF9800),
  Color(0xFF9C27B0),
  Color(0xFFE91E63),
  Color(0xFF00BCD4),
];

class TabNewsCommentTile extends ConsumerWidget {
  const TabNewsCommentTile({
    super.key,
    required this.comment,
    this.depth = 0,
  });

  final TabNewsComment comment;
  final int depth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(readerSettingsProvider).valueOrNull ??
        ReaderSettings.defaults;
    return _CommentBody(
      comment: comment,
      depth: depth,
      settings: settings,
    );
  }
}

class _CommentBody extends StatefulWidget {
  const _CommentBody({
    required this.comment,
    required this.depth,
    required this.settings,
  });

  final TabNewsComment comment;
  final int depth;
  final ReaderSettings settings;

  @override
  State<_CommentBody> createState() => _CommentBodyState();
}

class _CommentBodyState extends State<_CommentBody> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final settings = widget.settings;
    final fontFamily = settings.useMonoFont ? 'monospace' : null;

    if (widget.comment.deleted || widget.comment.body == null) {
      return Padding(
        padding: EdgeInsets.only(left: widget.depth * 16.0, top: 8),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 16,
              color: theme.disabledColor.withAlpha(60),
            ),
            const SizedBox(width: 12),
            Text(
              l10n.commentDeletedPlaceholder,
              style: TextStyle(
                fontStyle: FontStyle.italic,
                fontSize: 12,
                color: theme.disabledColor,
              ),
            ),
          ],
        ),
      );
    }

    final color = _depthColors[widget.depth % _depthColors.length];

    return Padding(
      padding: EdgeInsets.only(left: widget.depth * 16.0, top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => setState(() => _collapsed = !_collapsed),
            child: Container(
              width: 3,
              height: 16,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                color: color.withAlpha(180),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => setState(() => _collapsed = !_collapsed),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Text(
                          widget.comment.ownerUsername,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _relativeTime(widget.comment.publishedAt),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          _collapsed ? Icons.expand_more : Icons.expand_less,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                if (!_collapsed) ...[
                  const SizedBox(height: 4),
                  DefaultTextStyle(
                    style: TextStyle(
                      fontSize: settings.fontSize,
                      fontFamily: fontFamily,
                      color: theme.colorScheme.onSurface,
                    ),
                    child: SafeMarkdownBody(
                      data: widget.comment.body!,
                      selectable: true,
                      onTapLink: (text, href, title) {
                        if (href != null) {
                          launchUrl(
                            Uri.parse(href),
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                      styleSheet: MarkdownStyleSheet(
                        p: TextStyle(
                          fontSize: settings.fontSize,
                          fontFamily: fontFamily,
                        ),
                      ),
                    ),
                  ),
                  if (widget.comment.children.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${widget.comment.children.length} respostas',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${widget.comment.body!.length ~/ 80} linhas · ${widget.comment.children.length} respostas',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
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

String _relativeTime(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'agora';
  if (diff.inHours < 1) return '${diff.inMinutes}min';
  if (diff.inDays < 1) return '${diff.inHours}h';
  return '${diff.inDays}d';
}
