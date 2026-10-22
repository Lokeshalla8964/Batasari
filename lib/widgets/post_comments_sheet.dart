import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/meme_model.dart';
import '../models/post_comment_model.dart';
import '../services/auth_service.dart';
import '../services/post_service.dart';
import '../theme/look.dart';
import 'block_person.dart';
import 'look_page.dart';

/// A post's comments, as a sheet over the feed (supabase/v12_comments.sql).
///
/// Like Instagram (Lokesh, 19 Oct 2026): everyone signed in can comment
/// and reply, and every comment has a heart. Hold a comment for Reply,
/// Copy, Delete (your own, or any on your own post), Report and Block.
///
/// [onChanged] hears the new count and newest comment whenever they
/// change, so the line under the post in the feed stays true.
Future<void> showPostComments(
  BuildContext context, {
  required TravelMeme post,
  bool focusInput = false,
  ValueChanged<PostCommentSummary>? onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.look.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => PostCommentsView(
      post: post,
      focusInput: focusInput,
      onChanged: onChanged,
    ),
  );
}

/// A post's comments with their hearts, replies and the box to write one:
/// in the sheet above, or as a whole page under the post itself
/// ([asPage], with the post as [header] - Lokesh, 22 Oct 2026: a post
/// opens alone, like Instagram, its comments under it).
class PostCommentsView extends StatefulWidget {
  const PostCommentsView({
    super.key,
    required this.post,
    this.focusInput = false,
    this.onChanged,
    this.header,
    this.asPage = false,
    this.inputFocus,
  });

  final TravelMeme post;
  final bool focusInput;
  final ValueChanged<PostCommentSummary>? onChanged;

  /// Shown above the comments and scrolled with them - the post.
  final Widget? header;

  /// Fills a page (no handle or title, and the page makes room for the
  /// keyboard) instead of sizing itself as a sheet.
  final bool asPage;

  /// The comment box's focus, when the page wants to focus it - its
  /// comment button does.
  final FocusNode? inputFocus;

  @override
  State<PostCommentsView> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<PostCommentsView> {
  final _input = TextEditingController();
  late final FocusNode _focus = widget.inputFocus ?? FocusNode();
  final _scroll = ScrollController();

  PostCommentsPage? _page;
  bool _loading = true;
  bool _failed = false;
  bool _sending = false;

  /// The comment being answered: "Replying to Ravi".
  PostComment? _replyTo;

  /// A line above the input - why something didn't work, or "Copied".
  String? _note;
  bool _noteIsError = false;

  /// Quick reactions, tapped into the comment being written.
  static const _emoji = ["❤️", "🙌", "🔥", "👏", "😍", "😮", "😂", "🙏"];

  @override
  void initState() {
    super.initState();
    _load();

    if (widget.focusInput && AuthService.isSignedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _input.dispose();
    // The page's own focus is the page's to dispose.
    if (widget.inputFocus == null) _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool toEnd = false}) async {
    final page = await PostService.comments(widget.post.id);

    if (!mounted) return;

    setState(() {
      _loading = false;
      _failed = page == null && _page == null;
      if (page != null) _page = page;
    });

    if (page == null) return;

    _tellFeed(page);

    if (toEnd) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    }
  }

  void _tellFeed(PostCommentsPage page) {
    PostComment? newest;

    for (final c in page.comments) {
      if (newest == null || c.createdAt.isAfter(newest.createdAt)) newest = c;
    }

    widget.onChanged?.call(
      PostCommentSummary(
        count: page.comments.length,
        lastName: newest?.name,
        lastBody: newest?.body,
      ),
    );
  }

  void _say(String message, {bool error = true}) {
    if (!mounted) return;
    setState(() {
      _note = message;
      _noteIsError = error;
    });
  }

  bool get _canWrite {
    final page = _page;
    return AuthService.isSignedIn &&
        page != null &&
        (!page.commentsOff || page.isOwner);
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() {
      _sending = true;
      _note = null;
    });

    final why = await PostService.addComment(
      widget.post.id,
      text,
      parentId: _replyTo?.id,
    );

    if (!mounted) return;

    if (why != null) {
      setState(() => _sending = false);
      _say(why);
      return;
    }

    _input.clear();
    setState(() {
      _sending = false;
      _replyTo = null;
    });

    await _load(toEnd: true);
  }

  void _reply(PostComment c) {
    if (!_canWrite) return;

    final mention = "@${c.name} ";

    setState(() {
      _replyTo = c;
      _note = null;
    });

    if (!_input.text.startsWith(mention)) {
      _input.text = mention + _input.text;
    }

    _input.selection = TextSelection.collapsed(offset: _input.text.length);
    _focus.requestFocus();
  }

  void _addEmoji(String e) {
    final text = _input.text;
    final at = _input.selection.isValid
        ? _input.selection.baseOffset
        : text.length;

    _input.text = text.substring(0, at) + e + text.substring(at);
    _input.selection = TextSelection.collapsed(offset: at + e.length);
    _focus.requestFocus();
  }

  void _replace(PostComment next) {
    final page = _page;
    if (page == null) return;

    setState(() {
      _page = PostCommentsPage(
        comments: [for (final c in page.comments) c.id == next.id ? next : c],
        commentsOff: page.commentsOff,
        isOwner: page.isOwner,
      );
    });
  }

  /// The heart on a comment: straight away on screen, put back if it
  /// couldn't be saved.
  Future<void> _heart(PostComment c) async {
    if (!AuthService.isSignedIn) {
      _say("Sign in to like comments.");
      return;
    }

    final on = !c.liked;
    _replace(
      c.withHeart(liked: on, likes: math.max(0, c.likes + (on ? 1 : -1))),
    );

    final n = await PostService.setCommentLiked(c.id, on);

    if (!mounted) return;

    if (n == null) {
      _replace(c);
      _say("Couldn't save that. Check your connection.");
    } else {
      _replace(c.withHeart(liked: on, likes: n));
    }
  }

  Future<void> _menu(PostComment c) async {
    final l = context.look;

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: l.surface,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "${c.name}'s comment",
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: l.ink,
                  ),
                ),
              ),
            ),
            if (_canWrite)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text("Reply"),
                onTap: () => Navigator.pop(sheet, "reply"),
              ),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text("Copy text"),
              onTap: () => Navigator.pop(sheet, "copy"),
            ),
            if (c.canDelete)
              ListTile(
                leading: Icon(Icons.delete_outline, color: l.danger),
                title: Text(
                  "Delete comment",
                  style: TextStyle(color: l.danger),
                ),
                subtitle: c.mine
                    ? null
                    : const Text("You can delete any comment on your post"),
                onTap: () => Navigator.pop(sheet, "delete"),
              ),
            if (!c.mine && AuthService.isSignedIn) ...[
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text("Report"),
                onTap: () => Navigator.pop(sheet, "report"),
              ),
              ListTile(
                leading: Icon(Icons.block, color: l.danger),
                title: Text(
                  "Block ${c.name}",
                  style: TextStyle(color: l.danger),
                ),
                onTap: () => Navigator.pop(sheet, "block"),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (!mounted) return;

    switch (choice) {
      case "reply":
        _reply(c);
      case "copy":
        await Clipboard.setData(ClipboardData(text: c.body));
        _say("Copied.", error: false);
      case "delete":
        await _delete(c);
      case "report":
        await _report(c);
      case "block":
        final blocked = await confirmAndBlock(
          context,
          userId: c.userId,
          name: c.name,
        );
        if (blocked) await _load();
    }
  }

  Future<void> _delete(PostComment c) async {
    final l = context.look;
    final hasReplies = _page?.comments.any((x) => x.parentId == c.id) ?? false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text("Delete this comment?"),
        content: Text(
          hasReplies
              ? "Its replies are deleted with it. This can't be undone."
              : "This can't be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: l.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

    final why = await PostService.deleteComment(c.id);

    if (!mounted) return;

    if (why != null) {
      _say(why);
      return;
    }

    if (_replyTo?.id == c.id) setState(() => _replyTo = null);
    await _load();
  }

  Future<void> _report(PostComment c) async {
    final reason = TextEditingController();

    final send = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text("Report this comment?"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "It goes to the Batasari team as an urgent safety report. "
              "A comment reported by three people is hidden until they "
              "check it.",
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              maxLength: 300,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: "What's wrong with it? (optional)",
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text("Report"),
          ),
        ],
      ),
    );

    final text = reason.text;
    WidgetsBinding.instance.addPostFrameCallback((_) => reason.dispose());

    if (send != true || !mounted) return;

    final ok = await PostService.reportComment(
      c,
      postId: widget.post.id,
      reason: text,
    );

    _say(
      ok
          ? "Thanks - our team will look at it."
          : "Couldn't send the report. Check your connection.",
      error: !ok,
    );

    await _load();
  }

  static String _ago(DateTime at) {
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 1) return "now";
    if (m < 60) return "${m}m";
    if (m < 60 * 24) return "${m ~/ 60}h";
    if (m < 60 * 24 * 7) return "${m ~/ (60 * 24)}d";
    return "${at.day}/${at.month}";
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;

    // Room for the list above the keyboard: most of the screen, less
    // whatever the keyboard takes.
    final height = math.min(
      media.size.height * 0.86,
      media.size.height - keyboard - media.padding.top - 16,
    );

    final page = _page;
    final author = widget.post.authorName?.trim();

    final below = <Widget>[
      if (page != null && page.commentsOff)
        _banner(
          page.isOwner
              ? "Comments are off - only you can comment. Turn them "
                    "back on from your post's ••• menu."
              : "Comments are off for this post.",
        ),
      if (_note != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          child: Text(
            _note!,
            style: TextStyle(
              fontSize: 12.5,
              color: _noteIsError ? l.danger : l.soft,
            ),
          ),
        ),
      if (_canWrite) ...[
        Divider(height: 1, color: l.rule),
        _emojiRow(),
        if (_replyTo != null) _replyingBar(),
        _inputRow(author),
      ] else if (!AuthService.isSignedIn)
        _banner("Sign in to comment."),
    ];

    if (widget.asPage) {
      return Column(
        children: [
          Expanded(child: _list()),
          ...below,
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: math.max(height, 260),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: l.rule,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              "Comments",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: l.ink,
              ),
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: l.rule),
            Expanded(child: _list()),
            ...below,
          ],
        ),
      ),
    );
  }

  Widget _banner(String text) {
    final l = context.look;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: l.raised,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(text, style: TextStyle(fontSize: 13, color: l.soft)),
    );
  }

  Widget _list() {
    final header = widget.header;
    if (header != null) return _withHeader(header);

    final l = context.look;
    final page = _page;

    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    if (_failed || page == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load the comments.",
              style: TextStyle(color: l.soft),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () {
                setState(() => _loading = true);
                _load();
              },
              child: const Text("Try again"),
            ),
          ],
        ),
      );
    }

    final rows = page.threaded;

    if (rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chat_bubble_outline, size: 36, color: l.faint),
              const SizedBox(height: 10),
              Text(
                "No comments yet",
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: l.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                page.commentsOff
                    ? "Comments are off for this post."
                    : "Be the first to say something.",
                style: TextStyle(color: l.soft),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: rows.length,
      itemBuilder: (_, i) => _row(rows[i]),
    );
  }

  /// The post, then "12 comments" and every comment, all one scroll.
  Widget _withHeader(Widget header) {
    final l = context.look;
    final page = _page;

    Widget note(String text, {Widget? action}) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        children: [
          Text(text, style: TextStyle(color: l.soft)),
          if (action != null) ...[const SizedBox(height: 10), action],
        ],
      ),
    );

    final rows = page?.threaded ?? const <PostComment>[];

    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        header,
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_failed || page == null)
          note(
            "Couldn't load the comments.",
            action: OutlinedButton(
              onPressed: () {
                setState(() => _loading = true);
                _load();
              },
              child: const Text("Try again"),
            ),
          )
        else if (rows.isEmpty)
          note(
            page.commentsOff
                ? "Comments are off for this post."
                : "No comments yet - be the first to say something.",
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 2),
            child: Text(
              rows.length == 1 ? "1 COMMENT" : "${rows.length} COMMENTS",
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
                color: l.soft,
              ),
            ),
          ),
          for (final c in rows) _row(c),
        ],
      ],
    );
  }

  Widget _row(PostComment c) {
    final l = context.look;

    return InkWell(
      onLongPress: () => _menu(c),
      child: Padding(
        padding: EdgeInsets.fromLTRB(c.isReply ? 60 : 16, 9, 6, 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LookAvatar(
              name: c.name,
              photo: c.avatarUrl,
              radius: c.isReply ? 13 : 17,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: l.ink,
                          ),
                        ),
                      ),
                      if (c.verified) ...[
                        const SizedBox(width: 3),
                        Icon(Icons.verified, size: 13, color: l.success),
                      ],
                      const SizedBox(width: 6),
                      Text(
                        _ago(c.createdAt),
                        style: TextStyle(fontSize: 11.5, color: l.faint),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  _body(c.body),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (_canWrite) _small("Reply", () => _reply(c)),
                      if (c.canDelete)
                        _small("Delete", () => _delete(c), color: l.danger),
                    ],
                  ),
                ],
              ),
            ),
            InkResponse(
              onTap: () => _heart(c),
              radius: 22,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                child: Column(
                  children: [
                    Icon(
                      c.liked ? Icons.favorite : Icons.favorite_border,
                      size: 17,
                      color: c.liked ? l.danger : l.faint,
                    ),
                    if (c.likes > 0)
                      Text(
                        "${c.likes}",
                        style: TextStyle(fontSize: 11, color: l.soft),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The comment's words, an @name at the start in bold.
  Widget _body(String text) {
    final l = context.look;
    final style = TextStyle(fontSize: 13.5, height: 1.38, color: l.ink);
    final mention = RegExp(r'^@\S+').firstMatch(text);

    if (mention == null) return Text(text, style: style);

    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(
            text: mention.group(0),
            style: TextStyle(fontWeight: FontWeight.w700, color: l.navy),
          ),
          TextSpan(text: text.substring(mention.end)),
        ],
      ),
    );
  }

  Widget _small(String label, VoidCallback onTap, {Color? color}) {
    final l = context.look;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 4, 14, 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color ?? l.soft,
          ),
        ),
      ),
    );
  }

  Widget _emojiRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final e in _emoji)
            InkResponse(
              onTap: () => _addEmoji(e),
              radius: 20,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(e, style: const TextStyle(fontSize: 22)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _replyingBar() {
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              "Replying to ${_replyTo!.name}",
              style: TextStyle(fontSize: 12.5, color: l.soft),
            ),
          ),
          IconButton(
            tooltip: "Cancel reply",
            visualDensity: VisualDensity.compact,
            onPressed: () {
              final mention = "@${_replyTo!.name} ";
              if (_input.text.startsWith(mention)) {
                _input.text = _input.text.substring(mention.length);
              }
              setState(() => _replyTo = null);
            },
            icon: Icon(Icons.close, size: 18, color: l.soft),
          ),
        ],
      ),
    );
  }

  Widget _inputRow(String? author) {
    final l = context.look;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 4, 4, 4),
          decoration: BoxDecoration(
            border: Border.all(color: l.rule, width: 1.5),
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(
            children: [
              ValueListenableBuilder<String?>(
                valueListenable: AuthService.avatarUrl,
                builder: (_, url, _) => LookAvatar(
                  name: AuthService.displayName,
                  photo: url,
                  radius: 15,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _input,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: _replyTo != null
                        ? "Reply to ${_replyTo!.name}…"
                        : author != null && author.isNotEmpty
                        ? "Add a comment for ${author.split(" ").first}…"
                        : "Add a comment…",
                    counterText: "",
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _input,
                builder: (_, value, _) {
                  final ready = value.text.trim().isNotEmpty && !_sending;

                  return TextButton(
                    onPressed: ready ? _send : null,
                    child: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            "Post",
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: ready ? l.accent : l.faint,
                            ),
                          ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
