class TravelMeme {
  final String id;
  final String caption;
  final String imageUrl;

  /// Shown as a tag chip, e.g. "Flights", "Packing".
  final String category;

  /// Null for curated memes. Set for real user posts, so the card can
  /// show a small attribution line only when there is someone to credit.
  final String? authorName;

  /// Who posted it. Null for curated memes. The feed compares this
  /// against the signed-in user to decide whether to offer Edit, so a
  /// post is only ever editable by the person who wrote it.
  final String? authorId;

  /// When it was posted. Null for curated memes.
  final DateTime? createdAt;

  /// The author has turned comments off for this post
  /// (supabase/v12_comments.sql).
  final bool commentsOff;

  const TravelMeme({
    required this.id,
    required this.caption,
    required this.imageUrl,
    required this.category,
    this.authorName,
    this.authorId,
    this.createdAt,
    this.commentsOff = false,
  });

  /// The same post with a new caption, or comments turned off or on.
  TravelMeme copyWith({String? caption, bool? commentsOff}) => TravelMeme(
    id: id,
    caption: caption ?? this.caption,
    imageUrl: imageUrl,
    category: category,
    authorName: authorName,
    authorId: authorId,
    createdAt: createdAt,
    commentsOff: commentsOff ?? this.commentsOff,
  );

  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "caption": caption,
      "imageUrl": imageUrl,
      "category": category,
    };
  }

  factory TravelMeme.fromJson(Map<String, dynamic> json) {
    return TravelMeme(
      id: json["id"]?.toString() ?? "",
      caption: json["caption"]?.toString() ?? "",
      imageUrl: json["imageUrl"]?.toString() ?? "",
      category: json["category"]?.toString() ?? "",
    );
  }

  /// From a `travel_posts` row (real user post), not the static catalogue.
  factory TravelMeme.fromPostRow(Map<String, dynamic> row) {
    return TravelMeme(
      id: row["id"]?.toString() ?? "",
      caption: row["caption"]?.toString() ?? "",
      imageUrl: row["image_url"]?.toString() ?? "",
      category: row["category"]?.toString() ?? "From travellers",
      authorName: row["author_name"]?.toString(),
      authorId: row["author_id"]?.toString(),
      createdAt: DateTime.tryParse(
        row["created_at"]?.toString() ?? "",
      )?.toLocal(),
      commentsOff: row["comments_off"] == true,
    );
  }
}
