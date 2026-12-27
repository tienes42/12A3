import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show Blob;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'chat.dart';
import 'compose.dart';
import 'core.dart';
import 'design.dart';
import 'install_apple.dart';
import 'library.dart';
import 'notices.dart';
import 'notify.dart';
import 'password_page.dart';
import 'photos.dart';
import 'platform_media.dart';
import 'posts.dart';
import 'queries.dart';
import 'updater.dart';

class DirectoryPage extends StatefulWidget {
  const DirectoryPage({super.key, this.toChat = false});
  final bool toChat;
  @override
  State<DirectoryPage> createState() => _DirectoryState();
}

class _DirectoryState extends State<DirectoryPage> {
  String search = '';
  @override
  Widget build(BuildContext context) {
    final s = of(context);
    final people = s.people.values
        .where(
          (m) =>
              (!widget.toChat || m.id != s.uid) &&
              (fold(m.name).contains(fold(search)) ||
                  two(m.number).contains(search.trim())),
        )
        .toList();
    void chat(String id) {
      if (widget.toChat) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => ChatRoom(to: id)),
        );
      } else {
        push(context, ChatRoom(to: id));
      }
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(widget.toChat ? 'Tin nhắn mới' : 'Thành viên 12A3'),
        actions: [
          Tag('${s.people.length} bạn', icon: LucideIcons.users_round),
          gap(15),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 9, 16, 13),
              child: TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: field('Tìm tên hoặc số thứ tự', LucideIcons.search),
                textInputAction: TextInputAction.search,
              ),
            ),
            Expanded(
              child: people.isEmpty
                  ? const Empty(
                      icon: LucideIcons.user_round_search,
                      title: 'Chưa tìm thấy bạn này',
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: people.length,
                      itemBuilder: (_, i) {
                        final m = people[i];
                        return ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(
                            14,
                            3,
                            11,
                            3,
                          ),
                          onTap: widget.toChat
                              ? () => chat(m.id)
                              : () => push(context, Profile(id: m.id)),
                          leading: Face(m, size: 46),
                          title: Text(m.name, style: ts(14.5, w: 700)),
                          subtitle: Text(
                            'STT ${two(m.number)}${m.admin ? '  ·  Quản trị lớp' : ''}${m.id == s.uid ? '  ·  Bạn' : ''}',
                            style: ts(
                              12.5,
                              color: m.admin ? blue : muted,
                              w: 500,
                            ),
                          ),
                          trailing: m.id == s.uid
                              ? null
                              : IconButton(
                                  tooltip: 'Nhắn riêng với ${m.short}',
                                  icon: const Icon(
                                    LucideIcons.message_circle_more,
                                    color: blue,
                                  ),
                                  onPressed: () => chat(m.id),
                                ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class Profile extends StatelessWidget {
  const Profile({super.key, required this.id, this.root = false});
  final String id;
  final bool root;
  @override
  Widget build(BuildContext context) {
    final s = of(context), m = s.person(id), self = s.uid == id;
    final avatar = m.avatar;
    void edit() => push(context, const EditProfile());
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        automaticallyImplyLeading: !root,
        titleSpacing: root ? 16 : 0,
        title: Text(self ? 'Cá nhân' : 'Trang cá nhân'),
        actions: [
          if (self) ...[
            RoundButton(
              LucideIcons.settings,
              'Cài đặt',
              () => push(context, const SettingsPage()),
            ),
            gap(15),
          ],
        ],
      ),
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Material(
                color: Colors.white,
                child: Column(
                  children: [
                    Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 48),
                          child: ClipRRect(
                            borderRadius: radius(22),
                            child: Image.asset(
                              'assets/campus.webp',
                              width: double.infinity,
                              height: 135,
                              fit: BoxFit.cover,
                              alignment: const Alignment(0, .16),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                          child: Face(
                            m,
                            size: 94,
                            onTap: avatar == null
                                ? (self ? edit : null)
                                : () => push(
                                    context,
                                    PhotoGallery(
                                      items: [
                                        PhotoView(avatar, fit: BoxFit.contain),
                                      ],
                                      title: m.name,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    gap(5),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(
                        m.name,
                        textAlign: TextAlign.center,
                        style: ts(22, w: 800),
                      ),
                    ),
                    gap(8),
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        Tag(
                          '12A3  ·  STT ${two(m.number)}',
                          icon: LucideIcons.graduation_cap,
                        ),
                        if (m.admin)
                          const Tag(
                            'Quản trị lớp',
                            icon: LucideIcons.badge_check,
                            bg: Color(0xfffff2ca),
                            color: Color(0xff885804),
                          ),
                      ],
                    ),
                    if (m.bio.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(30, 12, 30, 0),
                        child: Text(
                          m.bio,
                          textAlign: TextAlign.center,
                          style: ts(14, h: 1.55),
                        ),
                      ),
                    gap(17),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: self
                                  ? edit
                                  : () => push(context, ChatRoom(to: id)),
                              icon: Icon(
                                self
                                    ? LucideIcons.user_round_pen
                                    : LucideIcons.message_circle,
                                size: 18,
                              ),
                              label: Text(self ? 'Sửa hồ sơ' : 'Nhắn tin'),
                            ),
                          ),
                          if (self) ...[
                            gap(10),
                            Expanded(
                              child: FilledButton.tonalIcon(
                                onPressed: () =>
                                    push(context, const SavedPosts()),
                                style: FilledButton.styleFrom(
                                  backgroundColor: pale,
                                  foregroundColor: blue,
                                ),
                                icon: const Icon(
                                  LucideIcons.bookmark,
                                  size: 18,
                                ),
                                label: const Text('Đã lưu'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    gap(17),
                    if (self && s.admin) ...[
                      const Divider(),
                      ListTile(
                        leading: const Icon(
                          LucideIcons.shield_check,
                          color: blue,
                        ),
                        title: Text('Quản trị lớp', style: ts(14.5, w: 700)),
                        trailing: const Icon(
                          LucideIcons.chevron_right,
                          size: 19,
                        ),
                        onTap: () => adminMenu(context),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Section(
                self ? 'Bài viết của bạn' : 'Bài viết của ${m.short}',
                trailing: self
                    ? TextButton.icon(
                        onPressed: () => compose(context),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: const Text('Viết bài'),
                      )
                    : null,
              ),
            ),
            SliverToBoxAdapter(
              child: LivePosts(
                author: id,
                count: 10,
                builder: (ctx, posts, more) => Column(
                  children: [
                    if (posts.isEmpty)
                      const Empty(
                        icon: LucideIcons.newspaper,
                        title: 'Chưa có bài viết',
                      ),
                    for (final p in posts)
                      Padding(
                        key: ValueKey(p.id),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: EntryCard(p),
                      ),
                    More(more),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void adminMenu(BuildContext context) {
  if (!read(context).admin) return;
  choices(context, 'Quản trị 12A3', [
    (LucideIcons.megaphone, 'Đăng thông báo', () => compose(context, 'notice')),
    (LucideIcons.pin, 'Quản lý tin ghim', () => push(context, const Notices())),
    (LucideIcons.calendar_clock, 'Cập nhật lịch thi', () => showExam(context)),
    (LucideIcons.flag, 'Xem báo cáo', () => push(context, const Reports())),
  ]);
}

class EditProfile extends StatefulWidget {
  const EditProfile({super.key});
  @override
  State<EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<EditProfile> {
  late final TextEditingController bio;
  Uint8List? avatar;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    final me = read(context).me;
    bio = TextEditingController(text: me.bio);
    avatar = me.avatar;
  }

  @override
  void dispose() {
    bio.dispose();
    super.dispose();
  }

  Future<void> select(ImageSource source) async {
    setState(() => busy = true);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 900,
        maxHeight: 900,
        requestFullMetadata: false,
      );
      if (file != null) {
        avatar = await photo(file, limit: avatarBytes, edge: 420);
      }
    } catch (e) {
      if (mounted) {
        toast(
          context,
          e is UserIssue ? e.message : 'Kiểm tra quyền chụp và chọn ảnh.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    final ok = await handle(
      context,
      () => db.collection('members').doc(read(context).uid).update({
        'bio': bio.text.trim(),
        'avatar': avatar == null ? null : Blob(avatar!),
      }),
      success: 'Đã cập nhật hồ sơ.',
    );
    if (mounted) {
      setState(() => busy = false);
      if (ok) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = of(context).me;
    void choose() => choices(context, 'Ảnh đại diện', [
      (
        LucideIcons.images,
        'Chọn từ thư viện',
        () => select(ImageSource.gallery),
      ),
      (LucideIcons.camera, 'Chụp ảnh', () => select(ImageSource.camera)),
      if (avatar != null)
        (LucideIcons.trash, 'Gỡ ảnh', () => setState(() => avatar = null)),
    ]);
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('Sửa hồ sơ')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(21),
          children: [
            Center(
              child: Face(
                Member(m.id, m.name, avatar: avatar, number: m.number),
                size: 108,
                onTap: busy ? null : choose,
              ),
            ),
            TextButton(
              onPressed: busy ? null : choose,
              child: const Text('Đổi ảnh đại diện'),
            ),
            gap(16),
            Text('Họ và tên', style: ts(13, w: 700)),
            gap(7),
            Text(m.name, style: ts(17, w: 700)),
            gap(6),
            Text(
              'Họ tên dùng để đăng nhập và được giữ theo danh sách lớp.',
              style: ts(12.5, color: muted),
            ),
            gap(23),
            Text('Giới thiệu', style: ts(14, w: 700)),
            gap(8),
            TextField(
              controller: bio,
              maxLength: 140,
              minLines: 3,
              maxLines: 5,
              enabled: !busy,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Đôi dòng về mình…'),
            ),
            gap(22),
            FilledButton(
              onPressed: busy ? null : save,
              child: busy ? const Busy() : const Text('Lưu thay đổi'),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = of(context);
    Widget row(
      IconData icon,
      String title,
      VoidCallback tap, {
      bool red = false,
    }) => ListTile(
      leading: Icon(icon, color: red ? danger : blue),
      title: Text(title, style: ts(14.5, w: 600, color: red ? danger : ink)),
      trailing: const Icon(LucideIcons.chevron_right, size: 18, color: muted),
      onTap: tap,
    );
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('Cài đặt')),
      body: SafeArea(
        top: false,
        child: ListView(
          children: [
            ListTile(
              leading: Face(s.me),
              title: Text(s.me.name, style: ts(15, w: 700)),
              subtitle: Text(
                'Lớp 12A3  ·  2026 – 2027',
                style: ts(13, color: muted),
              ),
            ),
            gap(9),
            const Divider(),
            row(
              LucideIcons.user_round_pen,
              'Sửa hồ sơ',
              () => push(context, const EditProfile()),
            ),
            row(
              LucideIcons.users_round,
              'Thành viên 12A3',
              () => push(context, const DirectoryPage()),
            ),
            row(
              LucideIcons.bookmark,
              'Bài viết đã lưu',
              () => push(context, const SavedPosts()),
            ),
            row(
              LucideIcons.lock_keyhole,
              'Đổi mật khẩu',
              () => push(
                context,
                PasswordPage(save: ClassScope.password(context)),
              ),
            ),
            if (appleBrowser && !installedWebApp)
              row(
                LucideIcons.square_plus,
                'Cài A3 lên màn hình chính',
                () => showInstallAppleSheet(context),
              ),
            const Divider(),
            SwitchListTile.adaptive(
              secondary: const Icon(
                LucideIcons.message_circle_heart,
                color: blue,
              ),
              title: Text('Bong bóng chat', style: ts(14.5, w: 600)),
              subtitle: Text(
                DeviceNotifier.supportsAndroidBubbles
                    ? 'Hiện bong bóng kéo thả trong app và bong bóng Android 11+ khi có tin mới'
                    : 'Hiện bong bóng kéo thả trong app khi có tin nhắn mới',
                style: ts(12, color: muted),
              ),
              value: s.bubblesEnabled,
              onChanged: (v) async {
                s.setBubblesEnabled(v);
                if (v && DeviceNotifier.supportsSystemAlerts) {
                  await DeviceNotifier.requestPermission();
                }
              },
            ),
            SwitchListTile.adaptive(
              secondary: const Icon(LucideIcons.bell_ring, color: blue),
              title: Text('Thông báo trên điện thoại', style: ts(14.5, w: 600)),
              subtitle: Text(
                DeviceNotifier.supportsSystemAlerts
                    ? 'Báo chuông/banner khi có tin nhắn, bình luận hoặc tin lớp mới'
                    : 'Hiện thông báo nổi khi đang mở ứng dụng A3',
                style: ts(12, color: muted),
              ),
              value: s.alertsEnabled,
              onChanged: (v) async {
                s.setAlertsEnabled(v);
                if (v && DeviceNotifier.supportsSystemAlerts) {
                  final ok = await DeviceNotifier.requestPermission();
                  if (context.mounted) {
                    toast(
                      context,
                      ok ? 'Đã bật quyền thông báo trên thiết bị.' : 'Hãy cấp quyền Thông báo trong Cài đặt nếu máy chưa cho phép.',
                    );
                  }
                }
              },
            ),
            if (DeviceNotifier.supportsAndroidBubbles)
              row(
                LucideIcons.sliders_horizontal,
                'Bật bong bóng ngoài app (Android)',
                DeviceNotifier.openBubbleSettings,
              ),
            row(
              LucideIcons.bell_dot,
              'Gửi thử thông báo & bong bóng',
              () async {
                if (DeviceNotifier.supportsSystemAlerts) {
                  final granted = await DeviceNotifier.requestPermission();
                  await DeviceNotifier.showChat(
                    roomId: 'class',
                    peerId: null,
                    title: 'Nhóm lớp 12A3',
                    sender: s.me.short,
                    body: 'Thử nghiệm thông báo và bong bóng chat A3!',
                    bubble: s.bubblesEnabled,
                    autoExpand: false,
                    avatar: s.me.avatar,
                  );
                  if (context.mounted) {
                    toast(
                      context,
                      granted ? 'Đã gửi thử thông báo và bong bóng chat.' : 'Chưa có quyền thông báo hệ thống — đã bật bong bóng trong app.',
                    );
                  }
                } else {
                  toast(context, 'Đã bật thử bong bóng chat nhóm lớp 12A3.');
                }
                s.pinBubble('class');
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(LucideIcons.refresh_cw, color: blue),
              title: Text('Kiểm tra cập nhật', style: ts(14.5, w: 600)),
              subtitle: Text(
                'Phiên bản hiện tại: $appVersion',
                style: ts(12, color: muted),
              ),
              trailing: const Icon(
                LucideIcons.chevron_right,
                size: 18,
                color: muted,
              ),
              onTap: () => checkAndPromptUpdate(context, manual: true),
            ),
            if (s.admin)
              row(
                LucideIcons.shield_check,
                'Quản trị lớp',
                () => adminMenu(context),
              ),
            const Divider(),
            row(LucideIcons.log_out, 'Đăng xuất', () async {
              if (await confirm(
                    context,
                    'Đăng xuất khỏi A3?',
                    'Lần sau, hãy chọn “Đã có mật khẩu” rồi nhập họ tên, số báo danh và mật khẩu.',
                    button: 'Đăng xuất',
                  ) &&
                  context.mounted) {
                await ClassScope.signOut(context);
              }
            }, red: true),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Bài viết và ảnh chung dành cho thành viên 12A3. Hãy xin phép trước khi đăng ảnh của bạn khác. Tin nhắn riêng chỉ hiển thị cho hai người trong cuộc trò chuyện. Giữ kín số báo danh của bạn.',
                style: ts(13, h: 1.65, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
