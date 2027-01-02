// Choosing a profile picture: one of the drawn avatars, or an own photo.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'app_state.dart';
import 'avatars.dart';
import 'localization.dart';
import 'login_page.dart';
import 'services/auth_service.dart';
import 'services/profile_service.dart';

Future<void> showAvatarPicker(BuildContext context, AppState state) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _AvatarSheet(state: state),
    );

/// The middle square of [bytes] as a small PNG. Drawing it anew also leaves
/// out what the camera wrote into the file, such as the place.
Future<Uint8List> squarePng(Uint8List bytes, {int size = 256}) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final photo = (await codec.getNextFrame()).image;
  final side = math.min(photo.width, photo.height).toDouble();
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
    photo,
    Rect.fromLTWH(
      (photo.width - side) / 2,
      // Tall photos: nearer the top, where faces are.
      (photo.height - side) * 0.3,
      side,
      side,
    ),
    Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
    Paint()..filterQuality = FilterQuality.medium,
  );
  final small = await recorder.endRecording().toImage(size, size);
  final data = await small.toByteData(format: ui.ImageByteFormat.png);
  photo.dispose();
  small.dispose();
  return data!.buffer.asUint8List();
}

class _AvatarSheet extends StatefulWidget {
  const _AvatarSheet({required this.state});

  final AppState state;

  @override
  State<_AvatarSheet> createState() => _AvatarSheetState();
}

class _AvatarSheetState extends State<_AvatarSheet> {
  bool _busy = false;
  bool _failed = false;

  AppStrings get _strings => AppStrings(widget.state.language);

  /// Saves the picture that [choose] gives; null means nothing was chosen.
  Future<void> _save(Future<String?> Function() choose) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final avatar = await choose();
      if (avatar != null) {
        await widget.state.setAvatar(avatar);
        if (mounted) Navigator.of(context).pop();
      }
    } catch (e) {
      debugPrint('Profile picture failed: $e');
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<String?> _upload() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    if (picked == null) return null;
    return ProfileService.uploadAvatar(
      await squarePng(await picked.readAsBytes()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = Avatars.instance.of(widget.state.currentHandle);
    return SafeArea(
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _strings.t('profile_picture'),
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  children: [
                    for (var i = 1; i <= avatarCount; i++)
                      _choice(theme, 'a$i', i, selected: current == 'a$i'),
                  ],
                ),
                const SizedBox(height: 20),
                if (_failed) ...[
                  Text(
                    _strings.t('picture_failed'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  const SizedBox(height: 12),
                ],
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : PulseAuth.isSignedIn
                      ? () => _save(_upload)
                      : () {
                          Navigator.of(context).pop();
                          openAccountPage(context, widget.state.language);
                        },
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_library_outlined),
                  label: Text(_strings.t('own_photo')),
                ),
                if (!PulseAuth.isSignedIn) ...[
                  const SizedBox(height: 8),
                  Text(
                    _strings.t('photo_needs_account'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _choice(
    ThemeData theme,
    String avatar,
    int number, {
    required bool selected,
  }) => Semantics(
    button: true,
    selected: selected,
    label: '${_strings.t('profile_picture')} $number',
    child: InkWell(
      key: ValueKey(avatar),
      customBorder: const CircleBorder(),
      onTap: () => _save(() async => avatar),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? theme.colorScheme.primary : Colors.transparent,
            width: 3,
          ),
        ),
        child: LayoutBuilder(
          builder: (_, box) => AvatarPicture(
            avatar: avatar,
            radius: box.maxWidth / 2,
            fallback: const SizedBox.shrink(),
          ),
        ),
      ),
    ),
  );
}
