/// The sharper copy of a photo, for the full-screen viewer only - lists
/// and sheets keep the 640 px one, so nothing bigger is fetched until
/// someone opens a photo full screen.
///
///  - commons.wikimedia.org Special:FilePath links asking for
///    width=640: the same link asking for width=1280.
///  - upload.wikimedia.org thumbnails: "640px-" in the link becomes
///    "1280px-". Wikimedia refuses a thumbnail wider than the original, so the
///    viewer keeps the 640 one when this fails to load.
///  - Everything else - bundled assets, other hosts - unchanged.
String largePhotoUrl(String url) {
  final u = url.trim();

  if (!u.startsWith("http://") && !u.startsWith("https://")) return u;

  final host = Uri.tryParse(u)?.host ?? "";

  if (host.endsWith("wikimedia.org") &&
      (u.contains("Special:FilePath") || u.contains("Special%3AFilePath"))) {
    return u.replaceFirstMapped(
      RegExp(r"([?&]width=)640(?=&|$)"),
      (m) => "${m[1]}1280",
    );
  }

  if (host == "upload.wikimedia.org" && u.contains("/640px-")) {
    return u.replaceFirst("/640px-", "/1280px-");
  }

  return u;
}
