import 'package:flutter_test/flutter_test.dart';

import 'package:batasari/widgets/large_photo_url.dart';

void main() {
  group("largePhotoUrl", () {
    test("Special:FilePath at 640 asks for 1280", () {
      expect(
        largePhotoUrl(
          "https://commons.wikimedia.org/wiki/Special:FilePath/Charminar.jpg?width=640",
        ),
        "https://commons.wikimedia.org/wiki/Special:FilePath/Charminar.jpg?width=1280",
      );
    });

    test("only the width=640 parameter changes", () {
      expect(
        largePhotoUrl(
          "https://commons.wikimedia.org/wiki/Special:FilePath/A_640.jpg?width=640&x=1",
        ),
        "https://commons.wikimedia.org/wiki/Special:FilePath/A_640.jpg?width=1280&x=1",
      );
      expect(
        largePhotoUrl(
          "https://commons.wikimedia.org/wiki/Special:FilePath/A.jpg?width=6400",
        ),
        "https://commons.wikimedia.org/wiki/Special:FilePath/A.jpg?width=6400",
      );
    });

    test("upload.wikimedia.org thumbnails go from 640px to 1280px", () {
      expect(
        largePhotoUrl(
          "https://upload.wikimedia.org/wikipedia/commons/thumb/7/7f/Golconda.jpg/640px-Golconda.jpg",
        ),
        "https://upload.wikimedia.org/wikipedia/commons/thumb/7/7f/Golconda.jpg/1280px-Golconda.jpg",
      );
    });

    test("assets and other hosts are left alone", () {
      expect(
        largePhotoUrl("assets/images/destinations/araku.jpg"),
        "assets/images/destinations/araku.jpg",
      );
      expect(
        largePhotoUrl("https://images.example.com/640px-photo.jpg"),
        "https://images.example.com/640px-photo.jpg",
      );
    });
  });
}
