import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/photo_picker_service.dart';
import '../../services/post_service.dart';
import '../../widgets/sign_in_required.dart';
import '../../services/auth_service.dart';
import '../../theme/look.dart';

/// Photo + caption, nothing else - matches the "freeform, not tied to
/// a trip" scope this feature was asked for. Pops `true` on a
/// successful post so the feed knows to reload.
class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final TextEditingController _captionController = TextEditingController();

  Uint8List? _pickedBytes;
  String? _pickedFileName;

  bool _isProcessing = false;

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await PhotoPickerService.pick(context);

    if (picked == null || !mounted) {
      return;
    }

    setState(() {
      _pickedBytes = picked.bytes;
      _pickedFileName = picked.fileName;
    });
  }

  Future<void> _submit() async {
    final bytes = _pickedBytes;
    final fileName = _pickedFileName;
    final caption = _captionController.text.trim();

    // Race-safety: the button is disabled for this state, but guard
    // anyway rather than trust the UI alone.
    if (bytes == null || fileName == null || caption.isEmpty) {
      return;
    }

    setState(() => _isProcessing = true);

    final ok = await PostService.create(
      imageBytes: bytes,
      fileName: fileName,
      caption: caption,
    );

    if (!mounted) {
      return;
    }

    setState(() => _isProcessing = false);

    if (ok) {
      Navigator.pop(context, true);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Could not post. Check your connection and try again."),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isSignedIn) {
      return const SignInRequired(
        title: "Share a moment",
        reason: "Sign in to share a post",
      );
    }

    final canSubmit =
        _pickedBytes != null && _captionController.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: context.look.canvas,
      appBar: AppBar(
        backgroundColor: context.look.surface,
        surfaceTintColor: context.look.surface,
        elevation: 0,
        title: const Text(
          "New post",
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GestureDetector(
            onTap: _isProcessing ? null : _pickImage,
            child: Container(
              height: 230,
              width: double.infinity,
              decoration: BoxDecoration(
                color: context.look.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: context.look.rule),
              ),
              clipBehavior: Clip.antiAlias,
              child: _pickedBytes == null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 40,
                          color: context.look.soft,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Tap to add a photo",
                          style: TextStyle(color: context.look.soft),
                        ),
                      ],
                    )
                  : Image.memory(
                      _pickedBytes!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                    ),
            ),
          ),

          const SizedBox(height: 18),

          TextField(
            controller: _captionController,
            minLines: 3,
            maxLines: 6,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: "Write a caption about your trip...",
              filled: true,
              fillColor: context.look.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: context.look.rule),
              ),
            ),
          ),

          const SizedBox(height: 10),

          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: (_isProcessing || !canSubmit) ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFBE185D),
                foregroundColor: Colors.white,
                disabledBackgroundColor: context.look.faint,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isProcessing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      "Post",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
