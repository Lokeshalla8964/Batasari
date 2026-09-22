import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';

/// One picked image: the bytes to upload and the original filename,
/// which callers use only to work out the file extension.
class PickedPhoto {
  final Uint8List bytes;
  final String fileName;

  const PickedPhoto({required this.bytes, required this.fileName});
}

/// Camera-or-gallery picking, shared by the profile photo and the
/// Travel Humour post composer so both behave the same way.
///
/// Everything that can go wrong here is handled rather than thrown: a
/// dismissed sheet, a cancelled picker, and - importantly - a denied
/// camera/photos permission, which `image_picker` raises as an
/// exception rather than returning null. Without that catch the user
/// sees a red error screen instead of a message telling them to grant
/// the permission.
class PhotoPickerService {
  PhotoPickerService._();

  /// Shows the source sheet, then picks. Null if the user backed out
  /// or the pick failed (a message is shown for real failures).
  ///
  /// On web the sheet is skipped: `image_picker` has no web camera
  /// implementation and silently falls back to a file dialog, so
  /// offering "Take a photo" there would be a lie.
  static Future<PickedPhoto?> pick(BuildContext context) async {
    final ImageSource? source = kIsWeb
        ? ImageSource.gallery
        : await _chooseSource(context);

    if (source == null) {
      return null;
    }

    final XFile? file;

    try {
      file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Could not open that. Check the app's camera and photo "
              "permissions.",
            ),
          ),
        );
      }

      return null;
    }

    if (file == null) {
      return null;
    }

    return PickedPhoto(bytes: await file.readAsBytes(), fileName: file.name);
  }

  static Future<ImageSource?> _chooseSource(BuildContext context) {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),

            Container(
              width: 45,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),

            const SizedBox(height: 12),

            ListTile(
              leading: const Icon(
                Icons.photo_camera_outlined,
                color: AppTheme.primary,
              ),
              title: const Text(
                "Take a photo",
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),

            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: AppTheme.primary,
              ),
              title: const Text(
                "Choose from gallery",
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
