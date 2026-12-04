import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:myreklam/services/profile_service.dart';
import 'package:myreklam/widgets/public_profile_banner.dart';

class ProfileBannerEditor extends StatefulWidget {
  const ProfileBannerEditor({super.key, required this.banner, this.onChanged});
  final String? banner;
  final ValueChanged<String?>? onChanged;

  @override
  State<ProfileBannerEditor> createState() => _ProfileBannerEditorState();
}

class _ProfileBannerEditorState extends State<ProfileBannerEditor> {
  bool _busy = false;
  String? _savedBanner;
  bool _changed = false;
  String? _error;

  String? get _current => _changed ? _savedBanner : widget.banner;

  Future<void> _modify({bool remove = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    File? temporaryCrop;
    try {
      if (remove) {
        final result = await ProfileService().deleteBanner();
        if (result['success'] != true) {
          throw StateError('Bannière non retirée');
        }
      } else {
        final selected = await ImagePicker().pickImage(
          source: ImageSource.gallery,
        );
        if (selected == null || !mounted) return;
        if (await selected.length() > 20 * 1024 * 1024) {
          if (mounted) {
            setState(() => _error = 'Choisissez une image de 20 Mo maximum.');
          }
          return;
        }
        if (!mounted) return;
        final crop = await ImageCropper().cropImage(
          sourcePath: selected.path,
          aspectRatio: const CropAspectRatio(ratioX: 9, ratioY: 2),
          maxWidth: 1800,
          maxHeight: 400,
          compressFormat: ImageCompressFormat.jpg,
          compressQuality: 92,
          uiSettings: [
            AndroidUiSettings(
              toolbarTitle: 'Ajuster la bannière',
              toolbarColor: const Color(0xFFFF9800),
              toolbarWidgetColor: Colors.black,
              lockAspectRatio: true,
              hideBottomControls: true,
            ),
            IOSUiSettings(
              title: 'Ajuster la bannière',
              aspectRatioLockEnabled: true,
              aspectRatioPickerButtonHidden: true,
              resetAspectRatioEnabled: false,
              doneButtonTitle: 'Enregistrer',
              cancelButtonTitle: 'Annuler',
            ),
          ],
        );
        if (crop == null) return;
        if (crop.path != selected.path) temporaryCrop = File(crop.path);
        if (!mounted) return;
        final result = await ProfileService().uploadBanner(File(crop.path));
        if (result['success'] != true || result['banner_url'] == null) {
          throw StateError('Bannière non enregistrée');
        }
        _savedBanner = result['banner_url'].toString();
      }
      if (mounted) {
        setState(() {
          if (remove) _savedBanner = null;
          _changed = true;
        });
        widget.onChanged?.call(_savedBanner);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'La bannière n’a pas pu être mise à jour.');
      }
    } finally {
      try {
        await temporaryCrop?.delete();
      } on FileSystemException {
        // The operating system can remove an image from the temporary cache first.
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileBannerBackdrop(path: _current),
        const SizedBox(height: 8),
        const Text(
          'Format recommandé · 1 800 × 400 px. Sur mobile, les côtés sont recadrés.',
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _modify(),
          icon: const Icon(Icons.camera_alt_outlined),
          label: Text(_busy ? 'Mise à jour…' : 'Modifier la bannière'),
        ),
        if (_current != null)
          TextButton(
            onPressed: _busy ? null : () => _modify(remove: true),
            child: const Text('Retirer la bannière'),
          ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}

Future<void> editPublicProfileBanner(
  BuildContext context,
  Object? profile,
  Future<void> Function() reload,
) async {
  final path = profile is Map ? profile['banner_url']?.toString() : null;
  var changed = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ProfileBannerEditor(
        banner: path,
        onChanged: (_) => changed = true,
      ),
    ),
  );
  if (changed && context.mounted) await reload();
}
