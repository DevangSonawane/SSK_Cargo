import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/theme/app_theme.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/chat/data/chat_models.dart';
import 'package:gadidost_core/features/chat/presentation/widgets/booking_chat_view.dart';

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key, required this.audience});

  final ChatAudience audience;

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  late Future<List<ChatThreadSummary>> _threadsFuture;

  @override
  void initState() {
    super.initState();
    _threadsFuture = _loadThreads();
  }

  Future<List<ChatThreadSummary>> _loadThreads() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return const <ChatThreadSummary>[];
    final response = await ref
        .read(apiClientProvider)
        .getChatThreads(accessToken: session.tokens.accessToken);
    final data = chatAsMap(response['data']);
    final rawThreads = data?['threads'] ?? response['threads'];
    if (rawThreads is! Iterable) return const <ChatThreadSummary>[];
    return rawThreads
        .map(chatAsMap)
        .whereType<Map<String, dynamic>>()
        .map(ChatThreadSummary.fromJson)
        .toList();
  }

  void _retry() {
    setState(() {
      _threadsFuture = _loadThreads();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isClient = widget.audience == ChatAudience.client;
    return Theme(
      data: AppTheme.light,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FB),
        appBar: AppBar(
          title: Text(l10n.chatListTitle),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
        ),
        body: FutureBuilder<List<ChatThreadSummary>>(
          future: _threadsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _EmptyState(
                icon: AppIcons.refresh_rounded,
                message: l10n.chatListLoadError,
                action: TextButton(
                  onPressed: _retry,
                  child: Text(l10n.chatListRetry),
                ),
              );
            }
            final threads = snapshot.data ?? const <ChatThreadSummary>[];
            if (threads.isEmpty) {
              return _EmptyState(
                icon: AppIcons.chat_bubble_outline_rounded,
                message: l10n.chatListEmpty,
              );
            }
            return RefreshIndicator(
              onRefresh: () async => _retry(),
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: threads.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final thread = threads[index];
                  final directPath = widget.audience == ChatAudience.broker
                      ? '/broker/chats/direct/${thread.threadId}'
                      : '/driver/chats/direct/${thread.threadId}';
                  return _ChatThreadTile(
                    thread: thread,
                    displayName: thread.displayNameFor(widget.audience),
                    onTap: () {
                      if (thread.isDirect || thread.bookingId.isEmpty) {
                        if (!isClient && thread.threadId.isNotEmpty) {
                          context.push(directPath);
                        }
                        return;
                      }
                      context.push(
                        isClient
                            ? '/chats/${thread.bookingId}'
                            : widget.audience == ChatAudience.broker
                            ? '/broker/chats/${thread.bookingId}'
                            : '/driver/chats/${thread.bookingId}',
                      );
                    },
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class ChatDetailScreen extends ConsumerWidget {
  const ChatDetailScreen({
    super.key,
    required this.bookingId,
    required this.audience,
    this.threadId,
  });

  final String bookingId;
  final ChatAudience audience;
  final String? threadId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.watch(authSessionProvider).valueOrNull;
    if (session == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final isClient = audience == ChatAudience.client;
    final isDirect = (threadId ?? '').trim().isNotEmpty;
    final summaryFuture = isDirect
        ? _loadThreadSummary(ref, session.tokens.accessToken, threadId!.trim())
        : Future<ChatThreadSummary?>.value(null);
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    return Theme(
      data: AppTheme.light,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: Text(
            isDirect
                ? l10n.chatDetailDirectTitle
                : (isClient ? l10n.chatDetailBookingTitle : l10n.chatDetailClientTitle),
          ),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
        ),
        body: SafeArea(
          bottom: !keyboardOpen,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, keyboardOpen ? 0 : 12),
            child: Column(
              children: [
                if (isDirect)
                  FutureBuilder<ChatThreadSummary?>(
                    future: summaryFuture,
                    builder: (context, snapshot) {
                      final summary = snapshot.data;
                      final l10n2 = AppLocalizations.of(context)!;
                      final displayName = summary == null
                          ? l10n2.chatDirectMessageFallback
                          : summary.displayNameFor(audience);
                      return _DirectChatHeader(
                        displayName: displayName,
                        isLocked: summary?.isLocked ?? false,
                        stage: summary?.stage ?? '',
                      );
                    },
                  ),
                Expanded(
                  child: BookingChatView(
                    bookingId: bookingId,
                    threadId: threadId,
                    accessToken: session.tokens.accessToken,
                    currentUserId: session.user.id,
                    allowBotActions: isClient,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<ChatThreadSummary?> _loadThreadSummary(
  WidgetRef ref,
  String accessToken,
  String threadId,
) async {
  final response = await ref
      .read(apiClientProvider)
      .getChatThreads(accessToken: accessToken);
  final data = chatAsMap(response['data']);
  final rawThreads = data?['threads'] ?? response['threads'];
  if (rawThreads is! Iterable) return null;
  for (final raw in rawThreads) {
    final map = chatAsMap(raw);
    if (map == null) continue;
    final summary = ChatThreadSummary.fromJson(map);
    if (summary.threadId == threadId) {
      return summary;
    }
  }
  return null;
}

class _DirectChatHeader extends StatelessWidget {
  const _DirectChatHeader({
    required this.displayName,
    required this.isLocked,
    required this.stage,
  });

  final String displayName;
  final bool isLocked;
  final String stage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EDF2)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: const Color(0xFFEAF7F0),
            foregroundColor: const Color(0xFF2FA56E),
            child: Text(chatInitials(displayName)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF101828),
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _StatusChip(label: l10n.chatDirectMessageChip),
                    if (isLocked) _StatusChip(label: l10n.chatClosedChip),
                    if (stage == 'bot')
                      _StatusChip(
                        label: l10n.chatNotConnectedChip,
                        amber: true,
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

class _ChatThreadTile extends StatelessWidget {
  const _ChatThreadTile({
    required this.thread,
    required this.displayName,
    required this.onTap,
  });

  final ChatThreadSummary thread;
  final String displayName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: const Color(0xFFEAF7F0),
                foregroundColor: const Color(0xFF2FA56E),
                child: Text(chatInitials(displayName)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          chatRelativeLabel(thread.lastMessageAt, l10n),
                          style: const TextStyle(
                            color: Color(0xFF98A2B3),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      thread.isDirect
                          ? (thread.lastMessage.isEmpty
                                ? l10n.chatNoMessagesYet
                                : thread.lastMessage)
                          : '${thread.bookingLabelWith(l10n)}  •  ${thread.lastMessage.isEmpty ? l10n.chatNoMessagesYet : thread.lastMessage}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF667085),
                        fontSize: 12,
                      ),
                    ),
                    if (thread.isLocked || thread.stage == 'bot') ...[
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        children: [
                          if (thread.isLocked)
                            _StatusChip(label: l10n.chatClosedChip),
                          if (thread.stage == 'bot')
                            _StatusChip(
                              label: l10n.chatNotConnectedChip,
                              amber: true,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (thread.unreadCount > 0) ...[
                const SizedBox(width: 8),
                CircleAvatar(
                  radius: 10,
                  backgroundColor: const Color(0xFF1F88C9),
                  child: Text(
                    thread.unreadCount > 9 ? '9+' : '${thread.unreadCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, this.amber = false});

  final String label;
  final bool amber;

  @override
  Widget build(BuildContext context) {
    final color = amber ? const Color(0xFFB54708) : const Color(0xFF667085);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: amber ? const Color(0xFFFFFAEB) : const Color(0xFFF2F4F7),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: const Color(0xFFD0D5DD)),
          const SizedBox(height: 10),
          Text(message, style: const TextStyle(color: Color(0xFF98A2B3))),
          ?action,
        ],
      ),
    );
  }
}
