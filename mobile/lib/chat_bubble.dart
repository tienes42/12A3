import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'backend.dart';
import 'chat.dart';
import 'design.dart';
import 'notify.dart';
import 'posts.dart';
import 'stickers.dart';
import 'updater.dart';

class AppNotifyAndBubbleShell extends StatefulWidget {
  const AppNotifyAndBubbleShell({
    super.key,
    required this.nav,
    required this.child,
  });
  final GlobalKey<NavigatorState> nav;
  final Widget child;

  @override
  State<AppNotifyAndBubbleShell> createState() =>
      _AppNotifyAndBubbleShellState();
}

class _AppNotifyAndBubbleShellState extends State<AppNotifyAndBubbleShell>
    with WidgetsBindingObserver {
  StreamSubscription<LiveEvent>? _eventSub;
  StreamSubscription<DeviceOpenRequest>? _openSub;
  ClassStore? _attached;
  LiveEvent? _banner;
  Timer? _bannerTimer;
  bool _inForeground = true;
  bool _quickOpen = false;
  bool _askedAndroidPerm = false;
  bool _checkedUpdate = false;
  String? _quickRoomId;
  bool _dragging = false;
  Offset? _pos;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(DeviceNotifier.init());
    _openSub = DeviceNotifier.onOpen.listen(_handleExternalOpen);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = of(context);
    if (_attached != s) {
      _eventSub?.cancel();
      _attached = s;
      _eventSub = s.events.stream.listen(_onEvent);
      if (!_askedAndroidPerm &&
          DeviceNotifier.supportsAndroidBubbles &&
          s.alertsEnabled) {
        _askedAndroidPerm = true;
        unawaited(_ensureAndroidPermission());
      }
      if (!_checkedUpdate) {
        _checkedUpdate = true;
        unawaited(_checkUpdateSoon());
      }
    }
  }

  Future<void> _checkUpdateSoon() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    final ctx = widget.nav.currentContext;
    if (mounted && ctx != null && ctx.mounted) {
      await checkAndPromptUpdate(ctx);
    }
  }

  Future<void> _ensureAndroidPermission() async {
    if (!await DeviceNotifier.hasPermission()) {
      await DeviceNotifier.requestPermission();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bannerTimer?.cancel();
    _eventSub?.cancel();
    _openSub?.cancel();
    super.dispose();
  }

  void _handleExternalOpen(DeviceOpenRequest req) {
    if (!mounted) return;
    final navigator = widget.nav.currentState;
    if (navigator == null) return;
    if (req.roomId != null && req.roomId!.isNotEmpty) {
      final peer = req.roomId == 'class'
          ? null
          : (req.peerId != null && req.peerId!.isNotEmpty
                ? req.peerId
                : read(context).chat(req.roomId!)?.other);
      setState(() => _quickOpen = false);
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => ChatRoom(to: peer)),
      );
      return;
    }
    if (req.postId != null && req.postId!.isNotEmpty) {
      setState(() => _quickOpen = false);
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => PostDetail(req.postId!)),
      );
    }
  }

  void _onEvent(LiveEvent event) {
    if (!mounted) return;
    final s = read(context);
    if (event.kind == 'chat' &&
        _inForeground &&
        (s.activeChatRoom == event.roomId ||
            (_quickOpen && _quickRoomId == event.roomId))) {
      return;
    }

    if (s.alertsEnabled) {
      if (!_inForeground) {
        if (event.kind == 'chat' && event.roomId != null) {
          unawaited(
            DeviceNotifier.showChat(
              roomId: event.roomId!,
              peerId: event.peerId,
              title: event.title,
              sender: event.sender.isEmpty ? event.title : event.sender,
              body: event.body,
              bubble: s.bubblesEnabled,
              avatar: event.avatar,
            ),
          );
        } else {
          unawaited(
            DeviceNotifier.showAlert(
              id: event.id,
              title: event.title,
              body: event.body,
              postId: event.postId,
            ),
          );
        }
      } else {
        unawaited(HapticFeedback.mediumImpact());
        _showBanner(event);
      }
    }
  }

  void _showBanner(LiveEvent event) {
    _bannerTimer?.cancel();
    setState(() => _banner = event);
    _bannerTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _banner?.id == event.id) {
        setState(() => _banner = null);
      }
    });
  }

  void _openBanner(LiveEvent event) {
    _bannerTimer?.cancel();
    setState(() => _banner = null);
    if (event.kind == 'chat' && event.roomId != null) {
      if (read(context).bubblesEnabled) {
        setState(() {
          _quickRoomId = event.roomId;
          _quickOpen = true;
        });
      } else {
        widget.nav.currentState?.push(
          MaterialPageRoute<void>(builder: (_) => ChatRoom(to: event.peerId)),
        );
      }
    } else if (event.postId != null && event.postId!.isNotEmpty) {
      widget.nav.currentState?.push(
        MaterialPageRoute<void>(builder: (_) => PostDetail(event.postId!)),
      );
    }
  }

  Conversation? _bubbleConversation(ClassStore s) {
    if (!s.bubblesEnabled || s.bubbleDismissed) return null;
    if (s.pinnedBubbleRoom != null) {
      final pinned = s.chat(s.pinnedBubbleRoom!);
      if (pinned != null) return pinned;
    }
    for (final r in s.rooms) {
      if (s.unread(r)) return r;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = of(context);
    final bubbleRoom = _bubbleConversation(s);
    final showBubble =
        bubbleRoom != null && !_quickOpen && s.activeChatRoom != bubbleRoom.id;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final safe = MediaQuery.paddingOf(context);
        const sz = 58.0;
        final minX = 10.0;
        final maxX = math.max(minX, w - sz - 10.0);
        final minY = safe.top + 72.0;
        final maxY = math.max(minY, h - safe.bottom - 148.0);
        final pos = _pos == null
            ? Offset(maxX, (h * .52).clamp(minY, maxY))
            : Offset(_pos!.dx.clamp(minX, maxX), _pos!.dy.clamp(minY, maxY));

        final dismissCenter = Offset(w / 2, h - safe.bottom - 94);
        final nearDismiss =
            _dragging &&
            (Offset(pos.dx + sz / 2, pos.dy + sz / 2) - dismissCenter)
                    .distance <
                64;

        return Stack(
          children: [
            widget.child,
            if (_quickOpen)
              Positioned.fill(
                child: _QuickChatOverlay(
                  initialRoomId: _quickRoomId ?? bubbleRoom?.id ?? 'class',
                  onClose: () => setState(() => _quickOpen = false),
                  onExpand: (peerId) {
                    setState(() => _quickOpen = false);
                    widget.nav.currentState?.push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChatRoom(to: peerId),
                      ),
                    );
                  },
                ),
              ),
            if (showBubble && _dragging)
              Positioned(
                left: dismissCenter.dx - 28,
                top: dismissCenter.dy - 28,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: nearDismiss ? 64 : 56,
                  height: nearDismiss ? 64 : 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: nearDismiss ? danger : const Color(0xd0101d38),
                    boxShadow: const [
                      BoxShadow(color: Color(0x33000000), blurRadius: 14),
                    ],
                  ),
                  child: const Icon(
                    LucideIcons.x,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            if (showBubble)
              AnimatedPositioned(
                duration: _dragging
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: pos.dx,
                top: pos.dy,
                child: GestureDetector(
                  onPanStart: (_) => setState(() {
                    _dragging = true;
                    _pos = pos;
                  }),
                  onPanUpdate: (d) => setState(() {
                    _pos = Offset(
                      ((_pos?.dx ?? pos.dx) + d.delta.dx).clamp(0.0, w - sz),
                      ((_pos?.dy ?? pos.dy) + d.delta.dy).clamp(
                        safe.top + 20,
                        h - safe.bottom - sz - 12,
                      ),
                    );
                  }),
                  onPanEnd: (_) {
                    final cur = _pos ?? pos;
                    final center = Offset(cur.dx + sz / 2, cur.dy + sz / 2);
                    if ((center - dismissCenter).distance < 68) {
                      setState(() {
                        _dragging = false;
                        _pos = null;
                      });
                      s.dismissBubble();
                      return;
                    }
                    final snapX = center.dx < w / 2 ? minX : maxX;
                    setState(() {
                      _dragging = false;
                      _pos = Offset(snapX, cur.dy.clamp(minY, maxY));
                    });
                  },
                  onTap: () => setState(() {
                    _quickRoomId = bubbleRoom.id;
                    _quickOpen = true;
                  }),
                  child: _BubbleHead(
                    room: bubbleRoom,
                    unreadCount: s.unreadCount,
                  ),
                ),
              ),
            if (_banner != null)
              Positioned(
                top: safe.top + 8,
                left: 12,
                right: 12,
                child: Dismissible(
                  key: ValueKey(_banner!.id),
                  direction: DismissDirection.up,
                  onDismissed: (_) => setState(() => _banner = null),
                  child: Material(
                    elevation: 10,
                    shadowColor: const Color(0x38101d38),
                    color: Colors.white,
                    borderRadius: radius(18),
                    child: InkWell(
                      borderRadius: radius(18),
                      onTap: () => _openBanner(_banner!),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                        child: Row(
                          children: [
                            if (_banner!.avatar != null)
                              CircleAvatar(
                                radius: 20,
                                backgroundImage: MemoryImage(_banner!.avatar!),
                              )
                            else
                              CircleAvatar(
                                radius: 20,
                                backgroundColor: pale,
                                child: Icon(
                                  _banner!.kind == 'chat'
                                      ? LucideIcons.messages_square
                                      : LucideIcons.bell,
                                  color: blue,
                                  size: 20,
                                ),
                              ),
                            gap(11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _banner!.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ts(13.5, w: 800),
                                  ),
                                  gap(2),
                                  Text(
                                    _banner!.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: ts(12.5, color: muted, h: 1.35),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Đóng thông báo',
                              onPressed: () => setState(() => _banner = null),
                              icon: const Icon(
                                LucideIcons.x,
                                size: 17,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _BubbleHead extends StatelessWidget {
  const _BubbleHead({required this.room, required this.unreadCount});
  final Conversation room;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final s = of(context);
    final isClass = room.id == 'class';
    return Semantics(
      button: true,
      label: isClass
          ? 'Mở bong bóng chat nhóm lớp 12A3'
          : 'Mở bong bóng chat với ${s.person(room.other).name}',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 58,
            height: 58,
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Color(0x3a101d38),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ClipOval(
              child: isClass
                  ? const Logo(52)
                  : Face(s.person(room.other), size: 52),
            ),
          ),
          if (unreadCount > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: const Color(0xfffe3953),
                  borderRadius: radius(20),
                  border: Border.all(color: Colors.white, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  unreadCount > 9 ? '9+' : '$unreadCount',
                  style: ts(11, w: 800, color: Colors.white, h: 1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickChatOverlay extends StatefulWidget {
  const _QuickChatOverlay({
    required this.initialRoomId,
    required this.onClose,
    required this.onExpand,
  });
  final String initialRoomId;
  final VoidCallback onClose;
  final ValueChanged<String?> onExpand;

  @override
  State<_QuickChatOverlay> createState() => _QuickChatOverlayState();
}

class _QuickChatOverlayState extends State<_QuickChatOverlay> {
  late String roomId = widget.initialRoomId;
  final input = TextEditingController();
  bool sending = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  String? _peerOf(ClassStore s) {
    if (roomId == 'class') return null;
    return s.chat(roomId)?.other;
  }

  Future<void> _send({String sticker = ''}) async {
    final text = input.text.trim();
    if (sending || (text.isEmpty && sticker.isEmpty)) return;
    final s = read(context);
    setState(() => sending = true);
    final ok = await handle(
      context,
      () => s.send(
        _peerOf(s),
        sticker.isEmpty ? text : '',
        null,
        '',
        sticker: sticker,
      ),
    );
    if (mounted) {
      if (ok && sticker.isEmpty) input.clear();
      setState(() => sending = false);
    }
  }

  Future<void> _pickSticker() async {
    final code = await showStickerPicker(context);
    if (code != null && mounted) await _send(sticker: code);
  }

  @override
  Widget build(BuildContext context) {
    final s = of(context);
    final rooms = s.rooms;
    final active = s.chat(roomId);
    final peer = _peerOf(s);
    final peerMember = peer == null ? null : s.person(peer);
    final kb = MediaQuery.viewInsetsOf(context).bottom;

    return Stack(
      children: [
        GestureDetector(
          onTap: widget.onClose,
          child: const ColoredBox(color: Color(0x660b162d)),
        ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 10, 12, kb + 12),
            child: Column(
              children: [
                SizedBox(
                  height: 54,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final r in rooms.take(8))
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: GestureDetector(
                            onTap: () => setState(() => roomId = r.id),
                            child: Container(
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: roomId == r.id
                                      ? yellow
                                      : Colors.white54,
                                  width: roomId == r.id ? 3 : 1.5,
                                ),
                              ),
                              child: Badge(
                                isLabelVisible: s.unread(r),
                                smallSize: 10,
                                backgroundColor: const Color(0xfffe3953),
                                child: r.id == 'class'
                                    ? const Logo(44)
                                    : Face(s.person(r.other), size: 44),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                gap(8),
                Expanded(
                  child: Material(
                    color: paper,
                    borderRadius: radius(24),
                    clipBehavior: Clip.antiAlias,
                    elevation: 16,
                    child: Column(
                      children: [
                        Material(
                          color: Colors.white,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                            child: Row(
                              children: [
                                peerMember == null
                                    ? const Logo(34)
                                    : Face(peerMember, size: 34),
                                gap(10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        peerMember?.name ?? 'Nhóm lớp 12A3',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: ts(14.5, w: 800),
                                      ),
                                      Text(
                                        'Bong bóng chat nhanh',
                                        style: ts(11.5, color: muted),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Mở toàn màn hình',
                                  onPressed: () => widget.onExpand(peer),
                                  icon: const Icon(
                                    LucideIcons.maximize_2,
                                    size: 19,
                                    color: blue,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Thu gọn về bong bóng',
                                  onPressed: widget.onClose,
                                  icon: const Icon(LucideIcons.x, size: 20),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(),
                        Expanded(
                          child: StreamBuilder<Result>(
                            stream: db
                                .collection('rooms')
                                .doc(roomId)
                                .collection('messages')
                                .orderBy('at', descending: true)
                                .limit(25)
                                .snapshots(),
                            builder: (_, snap) {
                              if (!snap.hasData) return const Busy();
                              final docs = snap.data!.docs;
                              if (active != null &&
                                  s.unread(active) &&
                                  docs.any((d) => d.id == active.last)) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) s.markRead(roomId, active.last);
                                });
                              }
                              if (docs.isEmpty) {
                                return const Empty(
                                  icon: LucideIcons.messages_square,
                                  title: 'Chưa có tin nhắn',
                                );
                              }
                              return ListView.builder(
                                reverse: true,
                                padding: const EdgeInsets.all(10),
                                itemCount: docs.length,
                                itemBuilder: (_, i) {
                                  final d = docs[i].data();
                                  final author = s.person(d['author']);
                                  final mine = author.id == s.uid;
                                  final recalled = d['recalled'] == true;
                                  final sticker =
                                      (d['sticker'] as String?) ?? '';
                                  final text = (d['text'] as String?) ?? '';
                                  final img = bytesOf(d['photo']);
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 3,
                                    ),
                                    child: Row(
                                      mainAxisAlignment: mine
                                          ? MainAxisAlignment.end
                                          : MainAxisAlignment.start,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        if (!mine && roomId == 'class') ...[
                                          Face(author, size: 26),
                                          gap(6),
                                        ],
                                        Flexible(
                                          child:
                                              !recalled &&
                                                  sticker.isNotEmpty &&
                                                  text.isEmpty &&
                                                  img == null
                                              ? StickerView(sticker, size: 112)
                                              : Container(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                        11,
                                                        8,
                                                        11,
                                                        7,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: mine && !recalled
                                                        ? blue
                                                        : Colors.white,
                                                    borderRadius: radius(15),
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      if (!mine &&
                                                          roomId == 'class')
                                                        Text(
                                                          author.short,
                                                          style: ts(
                                                            11,
                                                            w: 700,
                                                            color: blue,
                                                          ),
                                                        ),
                                                      if (img != null &&
                                                          !recalled)
                                                        ClipRRect(
                                                          borderRadius: radius(
                                                            10,
                                                          ),
                                                          child: SizedBox(
                                                            width: 150,
                                                            height: 150,
                                                            child: PhotoView(
                                                              img,
                                                            ),
                                                          ),
                                                        ),
                                                      if (sticker.isNotEmpty &&
                                                          !recalled)
                                                        StickerView(
                                                          sticker,
                                                          size: 100,
                                                        ),
                                                      if (recalled)
                                                        Text(
                                                          'Tin nhắn đã thu hồi',
                                                          style: ts(
                                                            12.5,
                                                            color: muted,
                                                          ),
                                                        )
                                                      else if (text.isNotEmpty)
                                                        Text(
                                                          text,
                                                          style: ts(
                                                            13.5,
                                                            color: mine
                                                                ? Colors.white
                                                                : ink,
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                        Material(
                          color: Colors.white,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: 'Chọn nhãn dán',
                                  onPressed: sending ? null : _pickSticker,
                                  icon: const Icon(
                                    LucideIcons.sticker,
                                    color: blue,
                                    size: 22,
                                  ),
                                ),
                                Expanded(
                                  child: TextField(
                                    controller: input,
                                    enabled: !sending,
                                    minLines: 1,
                                    maxLines: 3,
                                    textInputAction: TextInputAction.send,
                                    onSubmitted: (_) => _send(),
                                    decoration: const InputDecoration(
                                      hintText: 'Trả lời nhanh…',
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 9,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Gửi',
                                  onPressed: sending ? null : () => _send(),
                                  icon: sending
                                      ? const Busy(size: 18)
                                      : const Icon(
                                          LucideIcons.send_horizontal,
                                          color: blue,
                                          size: 22,
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
