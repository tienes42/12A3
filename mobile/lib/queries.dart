import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'backend.dart';
import 'design.dart';

typedef PageBuilder = Widget Function(
  BuildContext context,
  List<Post> data,
  VoidCallback? more,
);

class LivePosts extends StatefulWidget {
  const LivePosts({
    super.key,
    this.author,
    this.kind,
    this.photos = false,
    this.count = 15,
    required this.builder,
  });
  final String? author, kind;
  final bool photos;
  final int count;
  final PageBuilder builder;
  @override
  State<LivePosts> createState() => _LivePostsState();
}

class _LivePostsState extends State<LivePosts> {
  late int limit = widget.count;
  Stream<Result>? stream;
  void reload() {
    final query = widget.kind == 'memory'
        ? db
              .collection('posts')
              .where('when', isGreaterThan: '')
              .orderBy('when', descending: true)
        : read(context).posts(
            kind: widget.kind,
            author: widget.author,
            photos: widget.photos,
          );
    stream = query.limit(limit).snapshots(includeMetadataChanges: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (stream == null) reload();
  }

  @override
  void didUpdateWidget(LivePosts old) {
    super.didUpdateWidget(old);
    if (widget.author != old.author ||
        widget.kind != old.kind ||
        widget.photos != old.photos) {
      limit = widget.count;
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Result>(
    stream: stream,
    builder: (context, s) {
      if (s.hasError) {
        return Empty(
          icon: LucideIcons.cloud_off,
          title: explain(s.error!),
          action: TextButton(
            onPressed: () => setState(reload),
            child: const Text('Thử lại'),
          ),
        );
      }
      if (!s.hasData) {
        return const Padding(padding: EdgeInsets.all(24), child: Busy());
      }
      final data = s.requireData.docs
          .where(postReadable)
          .map(Post.from)
          .toList();
      return widget.builder(
        context,
        data,
        data.length < limit
            ? null
            : () => setState(() {
                limit += widget.count;
                reload();
              }),
      );
    },
  );
}

class More extends StatelessWidget {
  const More(this.onTap, {super.key});
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => onTap == null
      ? gap(16)
      : Padding(
          padding: const EdgeInsets.all(9),
          child: Center(
            child: TextButton.icon(
              onPressed: onTap,
              icon: const Icon(LucideIcons.chevron_down, size: 17),
              label: const Text('Xem thêm'),
            ),
          ),
        );
}

class OnePost extends StatefulWidget {
  const OnePost(this.id, this.builder, {super.key, this.missing});
  final String id;
  final Widget Function(Post) builder;
  final Widget? missing;
  @override
  State<OnePost> createState() => _OnePostState();
}

class _OnePostState extends State<OnePost> {
  late Stream<Doc> stream = db
      .collection('posts')
      .doc(widget.id)
      .snapshots(includeMetadataChanges: true);
  @override
  void didUpdateWidget(OnePost old) {
    super.didUpdateWidget(old);
    if (widget.id != old.id) {
      stream = db
          .collection('posts')
          .doc(widget.id)
          .snapshots(includeMetadataChanges: true);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Doc>(
    stream: stream,
    builder: (_, s) {
      if (s.hasError) {
        return Empty(icon: LucideIcons.cloud_off, title: explain(s.error!));
      }
      if (!s.hasData || !postReadable(s.requireData)) {
        return const Padding(padding: EdgeInsets.all(12), child: Busy());
      }
      if (!s.requireData.exists) {
        return widget.missing ??
            const Empty(
              icon: LucideIcons.notebook,
              title: 'Bài viết đã được gỡ',
            );
      }
      return widget.builder(Post.from(s.requireData));
    },
  );
}
