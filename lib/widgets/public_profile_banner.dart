import 'package:flutter/material.dart';
import 'package:myreklam/config/api_config.dart';
import 'package:myreklam/widgets/reklam_avatar.dart';

class PublicProfileBanner extends StatelessWidget {
  const PublicProfileBanner({
    super.key,
    required this.profile,
    required this.avatarUrl,
    required this.name,
    required this.isProfessional,
    this.onEdit,
  });

  final Object? profile;
  final String? avatarUrl;
  final String name;
  final bool isProfessional;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final data = profile;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 44),
          child: ProfileBannerBackdrop(
            path: data is Map ? data['banner_url']?.toString() : null,
          ),
        ),
        Positioned(
          bottom: 0,
          left: 16,
          child: Container(
            width: 88,
            height: 88,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0x1A202624)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33202624),
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: ReklamAvatar(
              avatarUrl: avatarUrl,
              radius: 39,
              displayName: name,
              accountType: isProfessional ? 'pro' : 'particulier',
            ),
          ),
        ),
        if (onEdit != null)
          Positioned(
            top: 8,
            right: 8,
            child: IconButton.filledTonal(
              tooltip: 'Modifier la bannière',
              onPressed: onEdit,
              icon: const Icon(Icons.camera_alt_outlined),
            ),
          ),
      ],
    );
  }
}

class ProfileBannerBackdrop extends StatelessWidget {
  const ProfileBannerBackdrop({super.key, this.path});

  final String? path;

  String? get _url {
    final value = path?.trim();
    if (value == null || value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri != null && ['https', 'http'].contains(uri.scheme)) return value;
    final origin = Uri.parse(ApiConfig.baseUrl).origin;
    final relative = value.replaceFirst(RegExp(r'^/+'), '');
    return relative.startsWith('storage/')
        ? '$origin/$relative'
        : '$origin/storage/$relative';
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      child: AspectRatio(
        aspectRatio: 3,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1, -0.5),
              end: Alignment(1, 0.5),
              colors: [Color(0xFF05CA85), Color(0xFF008059)],
            ),
          ),
          child: url == null
              ? const SizedBox.expand()
              : Image.network(
                  url,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  errorBuilder: (_, _, _) => const SizedBox.expand(),
                ),
        ),
      ),
    );
  }
}
