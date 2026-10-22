import 'package:flutter/material.dart';

import '../../models/meme_model.dart';
import '../../services/about_service.dart';
import '../../services/auth_service.dart';
import '../../services/connect_service.dart';
import '../../services/post_service.dart';
import '../../services/public_profiles.dart';
import '../../theme/look.dart';
import '../../widgets/connect_person_tile.dart';
import '../../widgets/direct_message.dart';
import '../../widgets/look_page.dart';
import '../../widgets/photo_viewer.dart';
import 'create_post_screen.dart';
import 'post_actions.dart';
import 'post_screen.dart';

/// Everything one traveller has posted, kept apart from everyone else's
/// (Lokesh, 22 Oct 2026: "keep separate the users has posted ... like
/// scrolling"). Who they are, Connect and Message, then their posts one
/// after another, newest first, more coming as you scroll. Your own page
/// is the same, with New post in place of Connect.
///
/// Leaving after blocking them says [PostScreen.blocked], so the list that
/// opened this drops their posts too.
class PersonPostsScreen extends StatefulWidget {
  const PersonPostsScreen({super.key, required this.userId, this.name});

  final String userId;

  /// Shown at once, while their profile loads.
  final String? name;

  @override
  State<PersonPostsScreen> createState() => _PersonPostsScreenState();
}

class _PersonPostsScreenState extends State<PersonPostsScreen>
    with PostActions<PersonPostsScreen> {
  final ScrollController _scroll = ScrollController();

  List<TravelMeme> _posts = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _more = false;
  bool _failed = false;

  PublicProfile? _who;
  String? _city;
  int? _count;

  /// Null while it's looked up.
  ConnectState? _link;
  bool _linking = false;
  bool _opening = false;

  bool get _isMe => AuthService.user?.id == widget.userId;

  String get _name {
    final known = _who?.name?.trim();
    if (known != null && known.isNotEmpty) return known;
    final given = widget.name?.trim();
    return given != null && given.isNotEmpty ? given : "Traveller";
  }

  @override
  bool get canOpenPerson => false;

  @override
  void initState() {
    super.initState();
    initPostActions();
    _scroll.addListener(_nearEnd);
    _loadPerson();
    _loadFirst();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadPerson() async {
    final results = await Future.wait([
      PublicProfiles.one(widget.userId),
      AboutService.fetch(widget.userId),
      PostService.countBy(widget.userId),
    ]);

    if (!mounted) return;

    final about = results[1] as TravellerAbout?;

    setState(() {
      _who = results[0] as PublicProfile;
      _city = about?.homeCity?.trim();
      _count = results[2] as int?;
    });

    if (!_isMe && AuthService.isSignedIn) {
      var link = ConnectState.none;
      try {
        for (final p in await ConnectService.mine()) {
          if (p.id == widget.userId) link = p.link;
        }
      } catch (_) {}
      if (mounted) setState(() => _link = link);
    }
  }

  Future<void> _loadFirst() async {
    final page = await PostService.page(authorId: widget.userId);

    if (!mounted) return;

    setState(() {
      _loading = false;
      _failed = page == null;
      _posts = page?.posts ?? const [];
      _more = page?.more ?? false;
    });

    await loadPostExtras(_posts);
  }

  /// More as the end comes near.
  void _nearEnd() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 900) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_more || _loading) return;

    setState(() => _loadingMore = true);

    final page = await PostService.page(
      authorId: widget.userId,
      offset: _posts.length,
    );

    if (!mounted) return;

    final seen = {for (final p in _posts) p.id};
    final fresh = [
      for (final p in page?.posts ?? const <TravelMeme>[])
        if (!seen.contains(p.id)) p,
    ];

    setState(() {
      _loadingMore = false;
      _posts = [..._posts, ...fresh];
      // A failed page stops here; scrolling back up and down tries again.
      _more = page?.more ?? true;
    });

    await loadPostExtras(fresh);
  }

  @override
  void postUpdated(TravelMeme post) {
    setState(() {
      _posts = [for (final p in _posts) p.id == post.id ? post : p];
    });
  }

  @override
  void postRemoved(String id) {
    setState(() {
      _posts = [
        for (final p in _posts)
          if (p.id != id) p,
      ];
      if (_count != null && _count! > 0) _count = _count! - 1;
    });
  }

  @override
  Future<void> reloadPosts() async {
    // Blocked from one of their posts: nothing of theirs to show here.
    if (mounted) Navigator.pop(context, PostScreen.blocked);
  }

  ConnectPerson get _asPerson => ConnectPerson(
    id: widget.userId,
    name: _name,
    photo: _who?.avatarUrl,
    homeCity: _city,
    link: _link ?? ConnectState.none,
  );

  Future<void> _connect() async {
    if (_linking) return;
    setState(() => _linking = true);

    final person = _asPerson;
    final after = person.link == ConnectState.connected
        ? await removeTap(context, person)
        : await connectTap(context, person);

    if (mounted) {
      setState(() {
        _link = after;
        _linking = false;
      });
    }
  }

  /// The same rule as anywhere: free, between connected travellers.
  Future<void> _message() async {
    if (_opening) return;

    final after = await openDirectMessage(
      context,
      userId: widget.userId,
      name: _name,
      onBusy: (busy) {
        if (mounted) setState(() => _opening = busy);
      },
    );

    if (after != null && mounted) setState(() => _link = after);
  }

  Future<void> _newPost() async {
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreatePostScreen()),
    );

    if (posted == true && mounted) {
      setState(() => _loading = true);
      await Future.wait([_loadFirst(), _loadPerson()]);
    }
  }

  Widget _connectButton() {
    final link = _link;

    if (link == null || _linking) {
      return const OutlinedButton(
        onPressed: null,
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final (label, icon) = switch (link) {
      ConnectState.none => ("Connect", Icons.person_add_alt_1_outlined),
      ConnectState.sent => ("Requested", Icons.schedule),
      ConnectState.received => ("Accept", Icons.check),
      ConnectState.connected => ("Connected", Icons.check_circle),
    };

    if (link == ConnectState.none || link == ConnectState.received) {
      return ElevatedButton.icon(
        onPressed: _connect,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
    }

    final colour = link == ConnectState.connected
        ? context.look.success
        : context.look.navy;

    return OutlinedButton.icon(
      onPressed: _connect,
      style: OutlinedButton.styleFrom(
        foregroundColor: colour,
        side: BorderSide(color: colour, width: 1.4),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }

  Widget _header() {
    final l = context.look;
    final count = _count;

    final line = [
      if (_city != null && _city!.isNotEmpty) _city!,
      if (count != null) count == 1 ? "1 post" : "$count posts",
    ].join(" · ");

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _who?.avatarUrl == null
                    ? null
                    : () => showPhotoViewer(
                        context,
                        url: _who!.avatarUrl!,
                        title: _name,
                      ),
                child: LookAvatar(
                  name: _name,
                  photo: _who?.avatarUrl,
                  radius: 36,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: LookText.heading(28, color: l.ink),
                          ),
                        ),
                        if (_who?.verified == true) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.verified, size: 20, color: l.success),
                        ],
                      ],
                    ),
                    if (line.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        line,
                        style: TextStyle(fontSize: 13.5, color: l.soft),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_isMe)
            ElevatedButton.icon(
              onPressed: _newPost,
              icon: const Icon(Icons.add_a_photo_outlined, size: 18),
              label: const Text("New post"),
            )
          else if (AuthService.isSignedIn)
            Row(
              children: [
                Expanded(child: _connectButton()),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _opening ? null : _message,
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                    label: const Text("Message"),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 18),
          Divider(height: 1, color: l.rule),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                _isMe ? "Your posts" : "Posts",
                style: LookText.heading(22, color: l.ink),
              ),
              const Spacer(),
              Text(
                "Newest first",
                style: TextStyle(fontSize: 12.5, color: l.soft),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    final children = <Widget>[
      _header(),
      if (_loading)
        const Padding(
          padding: EdgeInsets.all(30),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        )
      else if (_failed && _posts.isEmpty)
        LookEmpty(
          icon: Icons.cloud_off,
          title: "Couldn't load the posts",
          hint: "Check your connection and try again.",
          action: OutlinedButton(
            onPressed: () {
              setState(() => _loading = true);
              _loadFirst();
            },
            child: const Text("Try again"),
          ),
        )
      else if (_posts.isEmpty)
        LookEmpty(
          icon: Icons.photo_camera_outlined,
          title: "No posts yet",
          hint: _isMe
              ? "Share a photo from your travels - it shows here and in "
                    "everyone's feed."
              : "When $_name shares a photo, it shows here.",
        )
      else ...[
        for (final p in _posts) postCard(p),
        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (!_more)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
            child: Center(
              child: Text(
                "That's everything ${_isMe ? "you've" : "$_name has"} posted.",
                style: TextStyle(fontSize: 12.5, color: l.faint),
              ),
            ),
          ),
      ],
    ];

    return Scaffold(
      appBar: LookBar(title: _name),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([_loadFirst(), _loadPerson()]),
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
          children: children,
        ),
      ),
    );
  }
}
