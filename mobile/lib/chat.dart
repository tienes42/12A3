import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'core.dart';
import 'design.dart';
import 'notify.dart';
import 'photos.dart';
import 'posts.dart';
import 'profile.dart';
import 'queries.dart';
import 'stickers.dart';

class Chats extends StatefulWidget {
  const Chats({super.key});
  @override
  State<Chats> createState() => _ChatsState();
}

class _ChatsState extends State<Chats> {
  String search = '';
  @override
  Widget build(BuildContext context) {
    final s = of(context), filter = fold(search);
    final conversations = s.privateRooms
        .where((r) => fold(s.person(r.other).name).contains(filter))
        .toList();
    final contacts = filter.isEmpty
        ? <Member>[]
        : s.people.values
              .where(
                (m) =>
                    m.id != s.uid &&
                    fold(m.name).contains(filter) &&
                    !conversations.any((c) => c.other == m.id),
              )
              .toList();
    final group = filter.isEmpty || fold('Nhóm lớp 12A3').contains(filter);
    void start() => push(context, const DirectoryPage(toChat: true));
    Widget thread(Conversation? room) {
      final shared = room == null || room.id == 'class';
      final fresh = room != null && s.unread(room);
      final m = shared ? null : s.person(room.other);
      return ListTile(
        onTap: () => push(context, ChatRoom(to: m?.id)),
        contentPadding: const EdgeInsets.fromLTRB(17, 7, 17, 7),
        leading: Badge(
          isLabelVisible: fresh,
          smallSize: 11,
          backgroundColor: blue,
          child: shared ? const Logo(51) : Face(m!, size: 51),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                m?.name ?? 'Nhóm lớp 12A3',
                style: ts(15, w: fresh ? 800 : 700),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            gap(6),
            if (room != null)
              Text(
                age(room.at),
                style: ts(
                  11.5,
                  color: fresh ? blue : muted,
                  w: fresh ? 700 : 500,
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            room == null
                ? '${s.people.length} thành viên  ·  Bắt đầu trò chuyện'
                : room.author == s.uid
                ? 'Bạn đã gửi tin nhắn'
                : fresh
                ? '${s.person(room.author).short} vừa gửi tin nhắn'
                : 'Tin nhắn từ ${s.person(room.author).short}',
            style: ts(13, w: fresh ? 700 : 400, color: fresh ? blue : muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tin nhắn'),
        actions: [
          RoundButton(LucideIcons.square_pen, 'Tin nhắn mới', start),
          gap(16),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: field('Tìm bạn trong lớp', LucideIcons.search),
                textInputAction: TextInputAction.search,
              ),
            ),
            if (group) ...[thread(s.group), const Divider()],
            if (conversations.isNotEmpty) ...[
              const Section('Trò chuyện riêng'),
              for (final r in conversations) thread(r),
            ],
            if (filter.isEmpty && conversations.isEmpty)
              Empty(
                icon: LucideIcons.messages_square,
                title: 'Nhắn cho một người bạn',
                body: 'Chọn một bạn trong danh sách lớp để bắt đầu cuộc trò chuyện riêng.',
                action: FilledButton.icon(
                  onPressed: start,
                  icon: const Icon(LucideIcons.message_circle_plus, size: 20),
                  label: const Text('Tin nhắn mới'),
                ),
              ),
            if (contacts.isNotEmpty) ...[
              const Section('Thành viên'),
              for (final m in contacts)
                ListTile(
                  leading: Face(m),
                  title: Text(m.name, style: ts(14, w: 700)),
                  trailing: const Icon(
                    LucideIcons.message_circle_more,
                    color: blue,
                  ),
                  onTap: () => push(context, ChatRoom(to: m.id)),
                ),
            ],
            if (!group && conversations.isEmpty && contacts.isEmpty)
              const Empty(
                icon: LucideIcons.search,
                title: 'Chưa tìm thấy bạn này',
              ),
          ],
        ),
      ),
    );
  }
}

class ChatRoom extends StatefulWidget {
  const ChatRoom({super.key, this.to});
  final String? to;
  @override
  State<ChatRoom> createState() => _ChatRoomState();
}

class _ChatRoomState extends State<ChatRoom> with WidgetsBindingObserver {
  final input = TextEditingController(),
      focus = FocusNode(),
      scroll = ScrollController();
  late final id = widget.to == null
      ? 'class'
      : roomFor(read(context).uid, widget.to!);
  final picker = ImagePicker();
  int limit = 30;
  bool sending = false, active = true;
  Uint8List? attachment;
  String reply = '';
  Stream<Result>? messages;
  Stream<Result> listen() => db
      .collection('rooms')
      .doc(id)
      .collection('messages')
      .orderBy('at', descending: true)
      .limit(limit)
      .snapshots();
  ClassStore? _store;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = read(context);
    _store?.setActiveChatRoom(id);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nowActive = state == AppLifecycleState.resumed;
    _store?.setActiveChatRoom(nowActive ? id : null);
    if (mounted) setState(() => active = nowActive);
  }

  @override
  void dispose() {
    if (_store?.activeChatRoom == id) _store?.setActiveChatRoom(null);
    WidgetsBinding.instance.removeObserver(this);
    input.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> select(ImageSource source) async {
    if (sending) return;
    setState(() => sending = true);
    try {
      final file = await picker.pickImage(
        source: source,
        maxWidth: 1650,
        maxHeight: 1650,
        requestFullMetadata: false,
      );
      if (file != null) {
        attachment = await photo(file, limit: messageBytes, edge: 1300);
      }
    } catch (e) {
      if (mounted) {
        toast(
          context,
          e is UserIssue
              ? e.message
              : 'Chưa chọn được ảnh. Kiểm tra quyền truy cập nhé.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> send({String sticker = ''}) async {
    if (sending ||
        (input.text.trim().isEmpty && attachment == null && sticker.isEmpty)) {
      return;
    }
    setState(() => sending = true);
    final ok = await handle(
      context,
      () => read(context).send(
        widget.to,
        sticker.isEmpty ? input.text : '',
        sticker.isEmpty ? attachment : null,
        reply,
        sticker: sticker,
      ),
    );
    if (!mounted) return;
    setState(() {
      if (ok) {
        if (sticker.isEmpty) {
          input.clear();
          attachment = null;
        }
        reply = '';
      }
      sending = false;
    });
    if (ok && scroll.hasClients) {
      scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> pickSticker() async {
    if (sending) return;
    FocusScope.of(context).unfocus();
    final code = await showStickerPicker(context);
    if (code != null && mounted) {
      await send(sticker: code);
    }
  }

  void minimizeToBubble() {
    final s = read(context);
    final peer = widget.to == null ? null : s.person(widget.to!);
    s.pinBubble(id);
    if (DeviceNotifier.supportsAndroidBubbles && s.alertsEnabled) {
      DeviceNotifier.showChat(
        roomId: id,
        peerId: widget.to,
        title: peer?.name ?? 'Nhóm lớp 12A3',
        sender: peer?.short ?? '12A3',
        body: 'Đã ghim bong bóng chat',
        bubble: true,
        autoExpand: false,
        avatar: peer?.avatar,
      );
    }
    Navigator.of(context).maybePop();
  }

  void options(Doc doc) {
    final d = doc.data()!;
    if (d['recalled'] == true) return;
    choices(context, read(context).person(d['author']).name, [
      (
        LucideIcons.reply,
        'Trả lời',
        () {
          setState(() => reply = doc.id);
          focus.requestFocus();
        },
      ),
      if (d['text'] != '')
        (
          LucideIcons.copy,
          'Sao chép',
          () => handle(
            context,
            () => Clipboard.setData(ClipboardData(text: d['text'])),
            success: 'Đã sao chép tin nhắn.',
          ),
        ),
      if (d['author'] == read(context).uid)
        (
          LucideIcons.undo,
          'Thu hồi',
          () async {
            if (await confirm(
                  context,
                  'Thu hồi tin nhắn?',
                  'Nội dung và ảnh đính kèm sẽ bị gỡ cho mọi người trong cuộc trò chuyện.',
                  button: 'Thu hồi',
                ) &&
                mounted) {
              await handle(
                context,
                () => doc.reference.update({
                  'text': '',
                  'photo': null,
                  'reply': '',
                  'sticker': '',
                  'recalled': true,
                }),
              );
            }
          },
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = of(context),
        room = s.chat(id),
        to = widget.to == null ? null : s.person(widget.to!);
    final visible = ModalRoute.isCurrentOf(context) == true && active;
    final watch = room != null || to == null;
    if (watch) messages ??= listen();
    void show() =>
        push(context, to == null ? const DirectoryPage() : Profile(id: to.id));
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: show,
          child: Row(
            children: [
              to == null ? const Logo(40) : Face(to, size: 40),
              gap(10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      to?.name ?? 'Nhóm lớp 12A3',
                      style: ts(15.5, w: 700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    gap(2),
                    Text(
                      to == null
                          ? '${s.people.length} thành viên'
                          : 'Tin nhắn riêng',
                      style: ts(12, color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            onPressed: minimizeToBubble,
            tooltip: 'Thu gọn thành bong bóng chat',
            icon: const Icon(
              LucideIcons.picture_in_picture_2,
              color: blue,
              size: 21,
            ),
          ),
          IconButton(
            onPressed: show,
            tooltip: 'Xem thông tin',
            icon: Icon(
              to == null ? LucideIcons.users_round : LucideIcons.info,
              color: blue,
            ),
          ),
          gap(5),
        ],
      ),
      body: SafeArea(
        top: false,
        child: StreamBuilder<Result>(
          stream: watch ? messages : null,
          builder: (ctx, snap) {
            if (snap.hasError) {
              return Empty(
                icon: LucideIcons.wifi_off,
                title: explain(snap.error!),
                action: TextButton(
                  onPressed: () => setState(() => messages = listen()),
                  child: const Text('Thử lại'),
                ),
              );
            }
            final docs = snap.data?.docs ?? [];
            final byId = <String, Doc>{for (final d in docs) d.id: d};
            if (visible &&
                room != null &&
                s.unread(room) &&
                byId.containsKey(room.last)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted &&
                    active &&
                    ModalRoute.isCurrentOf(context) == true) {
                  s.markRead(id, room.last);
                }
              });
            }
            return Column(
              children: [
                Expanded(
                  child: !snap.hasData && watch
                      ? const Busy()
                      : docs.isEmpty
                      ? SingleChildScrollView(
                          child: Empty(
                            icon: to == null
                                ? LucideIcons.users_round
                                : LucideIcons.message_square_lock,
                            title: to == null
                                ? 'Xin chào 12A3!'
                                : 'Gửi lời chào đến ${to.short}',
                            body: to == null
                                ? 'Cả lớp có thể xem tin nhắn ở đây.'
                                : 'Chỉ hai bạn xem được cuộc trò chuyện này trong app.',
                          ),
                        )
                      : ListView.builder(
                          controller: scroll,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          reverse: true,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          itemCount: docs.length + 1,
                          itemBuilder: (_, i) {
                            if (i == docs.length) {
                              return docs.length == limit
                                  ? More(
                                      () => setState(() {
                                        limit += 30;
                                        messages = listen();
                                      }),
                                    )
                                  : const SizedBox();
                            }
                            final doc = docs[i],
                                d = doc.data(),
                                at = dateOf(d['at']);
                            final older = i + 1 < docs.length
                                ? dateOf(docs[i + 1].get('at'))
                                : null;
                            final newDay =
                                at != null &&
                                (older == null || vnDay(at) != vnDay(older));
                            return Column(
                              key: ValueKey(doc.id),
                              children: [
                                if (newDay)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Tag(
                                      dayLabel(localVn(at)),
                                      color: muted,
                                      bg: Colors.white,
                                    ),
                                  ),
                                _Bubble(
                                  doc: doc,
                                  reply: byId[d['reply']],
                                  group: widget.to == null,
                                  options: () => options(doc),
                                ),
                              ],
                            );
                          },
                        ),
                ),
                Material(
                  color: Colors.white,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Divider(),
                      if (reply.isNotEmpty)
                        Row(
                          children: [
                            gap(14),
                            const Icon(
                              LucideIcons.reply,
                              color: blue,
                              size: 19,
                            ),
                            gap(9),
                            Expanded(child: _Quote(byId[reply])),
                            IconButton(
                              tooltip: 'Hủy trả lời',
                              onPressed: () => setState(() => reply = ''),
                              icon: const Icon(LucideIcons.x, size: 19),
                            ),
                          ],
                        ),
                      if (attachment != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(15, 9, 10, 0),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: radius(12),
                                child: SizedBox.square(
                                  dimension: 61,
                                  child: PhotoView(attachment!),
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Bỏ ảnh',
                                onPressed: sending
                                    ? null
                                    : () => setState(() => attachment = null),
                                icon: const Icon(LucideIcons.x),
                              ),
                            ],
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(3, 8, 3, 9),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Gửi ảnh',
                              onPressed: sending
                                  ? null
                                  : () => choices(context, 'Đính kèm ảnh', [
                                      (
                                        LucideIcons.camera,
                                        'Chụp ảnh',
                                        () => select(ImageSource.camera),
                                      ),
                                      (
                                        LucideIcons.images,
                                        'Chọn từ thư viện',
                                        () => select(ImageSource.gallery),
                                      ),
                                    ]),
                              icon: const Icon(
                                LucideIcons.image_plus,
                                color: blue,
                                size: 23,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Chọn nhãn dán',
                              onPressed: sending ? null : pickSticker,
                              icon: const Icon(
                                LucideIcons.sticker,
                                color: blue,
                                size: 23,
                              ),
                            ),
                            Expanded(
                              child: TextField(
                                controller: input,
                                focusNode: focus,
                                readOnly: sending,
                                minLines: 1,
                                maxLines: 4,
                                style: ts(14.5),
                                textCapitalization:
                                    TextCapitalization.sentences,
                                maxLength: 2000,
                                decoration: const InputDecoration(
                                  hintText: 'Tin nhắn…',
                                  counterText: '',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 11,
                                  ),
                                  isDense: true,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Gửi tin nhắn',
                              onPressed: sending ? null : send,
                              icon: sending
                                  ? const Busy()
                                  : const Icon(
                                      LucideIcons.send_horizontal,
                                      color: blue,
                                      size: 23,
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote(this.source, {this.mine = false});
  final Doc? source;
  final bool mine;
  @override
  Widget build(BuildContext context) {
    final d = source?.data();
    final color = mine ? Colors.white : ink;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (d != null)
            Text(
              of(context).person(d['author']).short,
              style: ts(12, w: 700, color: color),
            ),
          Text(
            d == null
                ? 'Tin nhắn trước đó'
                : d['recalled'] == true
                ? 'Tin nhắn đã thu hồi'
                : d['text'] != ''
                ? d['text']
                : ((d['sticker'] as String?) ?? '').isNotEmpty
                ? 'Nhãn dán'
                : 'Ảnh',
            style: ts(12.5, color: mine ? Colors.white70 : muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.doc,
    required this.reply,
    required this.group,
    required this.options,
  });
  final Doc doc;
  final Doc? reply;
  final bool group;
  final VoidCallback options;
  @override
  Widget build(BuildContext context) {
    final s = of(context),
        d = doc.data()!,
        m = s.person(d['author']),
        mine = s.uid == m.id,
        recalled = d['recalled'] == true,
        at = dateOf(d['at']),
        image = bytesOf(d['photo']),
        sticker = (d['sticker'] as String?) ?? '',
        text = (d['text'] as String?) ?? '';
    final blueBubble = mine && !recalled;
    final stickerOnly =
        !recalled &&
        sticker.isNotEmpty &&
        image == null &&
        text.isEmpty &&
        d['reply'] == '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 13, 4),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine && group) ...[
            Face(m, size: 30, onTap: () => push(context, Profile(id: m.id))),
            gap(7),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: options,
              onSecondaryTap: options,
              child: stickerOnly
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: mine
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (!mine && group) ...[
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 3),
                            child: Text(
                              m.name,
                              style: ts(12, w: 700, color: blue),
                            ),
                          ),
                        ],
                        StickerView(sticker, size: 144),
                        gap(2),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            at == null ? 'Đang gửi' : clockText(localVn(at)),
                            style: ts(10.5, w: 500, color: muted),
                          ),
                        ),
                      ],
                    )
                  : FractionallySizedBox(
                      widthFactor: null,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: (MediaQuery.sizeOf(context).width * .72)
                              .clamp(155.0, 450.0),
                        ),
                        decoration: BoxDecoration(
                          color: blueBubble ? blue : Colors.white,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: Radius.circular(mine ? 18 : 5),
                            bottomRight: Radius.circular(mine ? 5 : 18),
                          ),
                        ),
                        padding: const EdgeInsets.fromLTRB(13, 9, 13, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!mine && group) ...[
                              Text(m.name, style: ts(12, w: 700, color: blue)),
                              gap(4),
                            ],
                            if (d['reply'] != '')
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: mine ? Colors.white12 : paper,
                                    borderRadius: radius(9),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                  ),
                                  child: _Quote(reply, mine: mine),
                                ),
                              ),
                            if (image != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: GestureDetector(
                                  onTap: () => push(
                                    context,
                                    PhotoGallery(
                                      items: [
                                        PhotoView(image, fit: BoxFit.contain),
                                      ],
                                      title: m.name,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: radius(12),
                                    child: SizedBox(
                                      width: 210,
                                      height: 208,
                                      child: PhotoView(image),
                                    ),
                                  ),
                                ),
                              ),
                            if (!recalled && sticker.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: StickerView(sticker, size: 126),
                              ),
                            if (recalled)
                              Text(
                                'Tin nhắn đã thu hồi',
                                style: ts(
                                  13,
                                  color: muted,
                                ).copyWith(fontStyle: FontStyle.italic),
                              )
                            else if (text.isNotEmpty)
                              Text(
                                text,
                                style: ts(
                                  14.5,
                                  h: 1.48,
                                  color: mine ? Colors.white : ink,
                                ),
                              ),
                            gap(4),
                            Text(
                              at == null ? 'Đang gửi' : clockText(localVn(at)),
                              style: ts(
                                10.5,
                                w: 500,
                                color: blueBubble ? Colors.white70 : muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
