import 'package:batasari/data/india_places.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const shirdi = IndiaPlace(
    "Shirdi",
    "Maharashtra",
    PlaceKind.city,
    photo: "c:4c/Shirdi_Sai_Baba.jpg",
  );

  test("place photos ask Wikimedia only for widths it makes", () {
    // 640 is refused by Wikimedia (HTTP 400); 500 is the nearest it makes.
    expect(
      shirdi.photoUrl(640),
      "https://upload.wikimedia.org/wikipedia/commons/thumb/4/4c/"
      "Shirdi_Sai_Baba.jpg/500px-Shirdi_Sai_Baba.jpg",
    );
    expect(shirdi.photoUrl(120), endsWith("/120px-Shirdi_Sai_Baba.jpg"));
    expect(shirdi.photoUrl(300), endsWith("/250px-Shirdi_Sai_Baba.jpg"));
    expect(shirdi.photoUrl(60), endsWith("/120px-Shirdi_Sai_Baba.jpg"));
    expect(shirdi.photoUrl(2000), endsWith("/500px-Shirdi_Sai_Baba.jpg"));
  });

  test("a place without a photo has no photo address", () {
    const none = IndiaPlace("Nowhere", "", PlaceKind.city);
    expect(none.photoUrl(500), isNull);
  });
}
