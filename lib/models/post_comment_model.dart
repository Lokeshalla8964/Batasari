/// One comment under a post (supabase/v12_comments.sql).
///
/// [parentId] is set on a reply, and is always the top comment of its
/// thread - a reply to a reply joins the same thread, as on Instagram.
class PostComment {
  final String id;
  final String? parentId;
  final String userId;

  /// First name only, as everywhere strangers meet in Batasari.
  final String name;
  final String? avatarUrl;
  final bool verified;

  final String body;
  final DateTime createdAt;

  /// Hearts on this comment, and whether one of them is mine.
  final int likes;
  final bool liked;

  /// Whether I wrote it, and whether I may delete it - mine, or any
  /// comment on my own post. The database decides; this only shows it.
  final bool mine;
  final bool canDelete;

  const PostComment({
    required this.id,
    this.parentId,
    required this.userId,
    required this.name,
    this.avatarUrl,
    this.verified = false,
    required this.body,
    required this.createdAt,
    this.likes = 0,
    this.liked = false,
    this.mine = false,
    this.canDelete = false,
  });

  bool get isReply => parentId != null;

  PostComment withHeart({required bool liked, required int likes}) {
    return PostComment(
      id: id,
      parentId: parentId,
      userId: userId,
      name: name,
      avatarUrl: avatarUrl,
      verified: verified,
      body: body,
      createdAt: createdAt,
      likes: likes,
      liked: liked,
      mine: mine,
      canDelete: canDelete,
    );
  }

  factory PostComment.fromJson(Map<String, dynamic> json) {
    int asInt(dynamic v) => v is num ? v.toInt() : int.tryParse("$v") ?? 0;

    return PostComment(
      id: json["id"]?.toString() ?? "",
      parentId: json["parent_id"]?.toString(),
      userId: json["user_id"]?.toString() ?? "",
      name: (json["name"]?.toString().trim().isNotEmpty ?? false)
          ? json["name"].toString().trim()
          : "Traveller",
      avatarUrl: json["avatar_url"]?.toString(),
      verified: json["verified"] == true,
      body: json["body"]?.toString() ?? "",
      createdAt:
          DateTime.tryParse(json["created_at"]?.toString() ?? "")?.toLocal() ??
          DateTime.now(),
      likes: asInt(json["likes"]),
      liked: json["liked"] == true,
      mine: json["mine"] == true,
      canDelete: json["can_delete"] == true,
    );
  }
}

/// A post's comments as the signed-in traveller sees them.
class PostCommentsPage {
  final List<PostComment> comments;

  /// The post's author has turned comments off: only they can still
  /// comment.
  final bool commentsOff;

  /// The signed-in traveller wrote the post.
  final bool isOwner;

  const PostCommentsPage({
    required this.comments,
    this.commentsOff = false,
    this.isOwner = false,
  });

  /// Top comments in order, each followed by its replies.
  List<PostComment> get threaded {
    final replies = <String, List<PostComment>>{};

    for (final c in comments) {
      if (c.parentId != null) (replies[c.parentId!] ??= []).add(c);
    }

    return [
      for (final c in comments)
        if (c.parentId == null) ...[c, ...?replies[c.id]],
    ];
  }

  factory PostCommentsPage.fromJson(Map<String, dynamic> json) {
    return PostCommentsPage(
      comments: [
        for (final c in (json["comments"] as List? ?? const []))
          PostComment.fromJson(Map<String, dynamic>.from(c as Map)),
      ],
      commentsOff: json["comments_off"] == true,
      isOwner: json["is_owner"] == true,
    );
  }
}

/// The line under a post in the feed: how many comments, and the newest.
/// One of the newest comments under a post, as the feed shows it.
class PostCommentPreview {
  final String id;
  final String name;
  final String body;
  final bool mine;

  const PostCommentPreview({
    required this.id,
    required this.name,
    required this.body,
    this.mine = false,
  });

  factory PostCommentPreview.fromJson(Map<String, dynamic> json) {
    return PostCommentPreview(
      id: json["id"]?.toString() ?? "",
      name: (json["name"]?.toString().trim().isNotEmpty ?? false)
          ? json["name"].toString().trim()
          : "Traveller",
      body: json["body"]?.toString() ?? "",
      mine: json["mine"] == true,
    );
  }
}

class PostCommentSummary {
  final int count;
  final String? lastName;
  final String? lastBody;

  /// The newest few, the oldest of them first (post_comment_previews(),
  /// 4 Dec 2026). Empty from an older server, which sends only
  /// [lastName] and [lastBody].
  final List<PostCommentPreview> latest;

  /// How many the feed shows under a post.
  static const shownInFeed = 3;

  const PostCommentSummary({
    required this.count,
    this.lastName,
    this.lastBody,
    this.latest = const [],
  });

  static const none = PostCommentSummary(count: 0);

  factory PostCommentSummary.fromPreviewRow(Map<String, dynamic> row) {
    final n = row["comments"];
    final latest = [
      for (final c in (row["latest"] as List? ?? const []))
        if (c is Map) PostCommentPreview.fromJson(Map<String, dynamic>.from(c)),
    ];

    return PostCommentSummary(
      count: n is num ? n.toInt() : int.tryParse("$n") ?? 0,
      lastName: latest.isEmpty ? null : latest.last.name,
      lastBody: latest.isEmpty ? null : latest.last.body,
      latest: latest,
    );
  }

  /// What the feed shows under a post: the newest few - or the one an
  /// older server sends.
  List<PostCommentPreview> get shown {
    if (latest.isNotEmpty) return latest;

    final body = lastBody ?? "";
    if (count == 0 || body.isEmpty) return const [];

    return [PostCommentPreview(id: "", name: lastName ?? "Traveller", body: body)];
  }

  /// With [comment] just written under the post, shown at once.
  PostCommentSummary withNew(PostCommentPreview comment) {
    final all = [...shown, comment];

    return PostCommentSummary(
      count: count + 1,
      lastName: comment.name,
      lastBody: comment.body,
      latest: all.length > shownInFeed
          ? all.sublist(all.length - shownInFeed)
          : all,
    );
  }

  factory PostCommentSummary.fromRow(Map<String, dynamic> row) {
    final n = row["comments"];

    return PostCommentSummary(
      count: n is num ? n.toInt() : int.tryParse("$n") ?? 0,
      lastName: row["last_name"]?.toString(),
      lastBody: row["last_body"]?.toString(),
    );
  }
}
