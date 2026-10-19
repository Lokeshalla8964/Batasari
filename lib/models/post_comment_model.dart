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
class PostCommentSummary {
  final int count;
  final String? lastName;
  final String? lastBody;

  const PostCommentSummary({required this.count, this.lastName, this.lastBody});

  static const none = PostCommentSummary(count: 0);

  factory PostCommentSummary.fromRow(Map<String, dynamic> row) {
    final n = row["comments"];

    return PostCommentSummary(
      count: n is num ? n.toInt() : int.tryParse("$n") ?? 0,
      lastName: row["last_name"]?.toString(),
      lastBody: row["last_body"]?.toString(),
    );
  }
}
