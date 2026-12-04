import 'package:myreklam/theme/app_theme.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:myreklam/utils/gallery_picker.dart';
import 'package:myreklam/widgets/publication_quota_notice.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:myreklam/config/api_config.dart';
import 'package:myreklam/services/api_client.dart';
import 'package:myreklam/services/token_storage.dart';
import 'package:myreklam/services/video_compression_service.dart';
import 'package:myreklam/screens/particulier_main_screen.dart';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:myreklam/widgets/reklam_avatar.dart';
import 'package:myreklam/widgets/social_video_preview.dart';

class CreatePostScreen extends StatefulWidget {
  final String? postId;
  final Map<String, dynamic>? initialData;
  final VoidCallback? onPostCreated;
  final VoidCallback? onBackPressed;

  const CreatePostScreen({
    super.key,
    this.postId,
    this.initialData,
    this.onPostCreated,
    this.onBackPressed,
  });

  bool get isEditMode => postId != null;

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  static const int _maxMediaFiles = 10;
  static const int _maxMediaBytes = 50 * 1024 * 1024;
  final TextEditingController _postController = TextEditingController();
  String _selectedPrivacy = 'public';
  bool _isPosting = false;
  bool _isUploadingMedia = false;
  bool _isCompressingVideo = false;
  final List<GalleryMedia> _selectedMediaFiles = [];
  List<Map<String, dynamic>> _existingMedia = [];
  final List<int> _deletedMediaIds = [];
  String? _userAvatar;
  String? _username;
  bool _isLoadingAvatar = true;

  bool get _isEditMode => widget.isEditMode;

  static const _visibilityOptions = [
    {'value': 'public', 'label': 'Public'},
    {'value': 'friends', 'label': 'Amis'},
    {'value': 'private', 'label': 'Privé'},
  ];

  String get _privacyLabel => _visibilityOptions.firstWhere(
    (o) => o['value'] == _selectedPrivacy,
  )['label']!;

  @override
  void initState() {
    super.initState();
    if (_isEditMode && widget.initialData != null) {
      _prefillFromData(widget.initialData!);
    }
    _fetchUserAvatar();
  }

  Future<void> _fetchUserAvatar() async {
    try {
      final response = await ApiClient().authenticatedGet('/profile/me');
      final user = response['profile'] as Map<String, dynamic>?;

      final avatarUrl =
          user?['avatar_url']?.toString() ?? user?['avatar']?.toString();

      // Get username from display_name, name, or pseudo fields
      final displayName = user?['display_name']?.toString();
      final name = user?['name']?.toString();
      final pseudo = user?['pseudo']?.toString();
      final username = displayName?.isNotEmpty == true
          ? displayName
          : (name?.isNotEmpty == true ? name : pseudo);

      if (mounted) {
        setState(() {
          _userAvatar = ApiConfig.resolveMediaUrl(avatarUrl);
          _username = username;
          _isLoadingAvatar = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingAvatar = false);
      }
    }
  }

  void _prefillFromData(Map<String, dynamic> data) {
    _postController.text = data['content']?.toString() ?? '';
    _selectedPrivacy = data['visibility']?.toString() ?? 'public';
    final mediaFiles =
        data['media_files'] as List? ?? data['media'] as List? ?? [];
    _existingMedia = mediaFiles.whereType<Map<String, dynamic>>().toList();
  }

  @override
  void dispose() {
    _postController.dispose();
    super.dispose();
  }

  Future<void> _pickMedia() async {
    if (_selectedMediaFiles.length >= _maxMediaFiles) {
      _showSnack('Maximum 10 fichiers autorisés.', isError: true);
      return;
    }

    final mediaKind = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir des photos'),
              onTap: () => Navigator.pop(sheetContext, 'images'),
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: const Text('Choisir une vidéo'),
              subtitle: const Text('MP4, MOV ou AVI - 50 Mo maximum'),
              onTap: () => Navigator.pop(sheetContext, 'video'),
            ),
          ],
        ),
      ),
    );
    if (mediaKind == null) return;
    if (mediaKind == 'video') {
      await _pickVideo();
      return;
    }

    try {
      final files = await GalleryPicker.pickImagesFromGallery(
        allowMultiple: true,
      );
      if (files == null || files.isEmpty) return;
      final remaining = _maxMediaFiles - _selectedMediaFiles.length;
      final toAdd = files.take(remaining).toList();
      setState(() => _selectedMediaFiles.addAll(toAdd));
    } catch (_) {
      _showSnack('Impossible d\'accéder à la galerie.', isError: true);
    }
  }

  Future<void> _pickVideo() async {
    try {
      final file = await GalleryPicker.pickVideoFromGallery();
      if (file == null) return;
      final extension = file.extension?.toLowerCase() ?? '';
      if (!['mp4', 'mov', 'avi', 'webm', 'mkv'].contains(extension)) {
        _showSnack('Ce format vidéo n\'est pas pris en charge.', isError: true);
        return;
      }
      if (mounted) setState(() => _isCompressingVideo = true);
      final compressed = await VideoCompressionService.compress(
        File(file.path),
      );
      if (compressed.compressedBytes > _maxMediaBytes) {
        _showSnack(
          'La vidéo reste supérieure à 50 Mo après compression.',
          isError: true,
        );
        return;
      }
      final output = compressed.file;
      final outputName = output.path.split(Platform.pathSeparator).last;
      if (!mounted) return;
      setState(
        () => _selectedMediaFiles.add(
          GalleryMedia(
            path: output.path,
            name: outputName,
            extension: outputName.split('.').last.toLowerCase(),
            size: compressed.compressedBytes,
          ),
        ),
      );
      if (compressed.wasCompressed) {
        final before = compressed.originalBytes / (1024 * 1024);
        final after = compressed.compressedBytes / (1024 * 1024);
        _showSnack(
          'Vidéo compressée : ${before.toStringAsFixed(1)} Mo → ${after.toStringAsFixed(1)} Mo.',
        );
      }
    } catch (_) {
      _showSnack('Impossible d\'accéder aux vidéos.', isError: true);
    } finally {
      if (mounted) setState(() => _isCompressingVideo = false);
    }
  }

  void _removeMedia(int index) {
    setState(() => _selectedMediaFiles.removeAt(index));
  }

  Future<void> _publishPost() async {
    final content = _postController.text.trim();
    if (content.isEmpty) {
      _showSnack('Le contenu ne peut pas être vide.', isError: true);
      return;
    }

    setState(() => _isPosting = true);
    try {
      final body = <String, dynamic>{
        'content': content,
        'visibility': _selectedPrivacy,
      };

      String? postId;
      var mediaSuccess = true;
      if (_isEditMode) {
        await ApiClient().authenticatedPut(
          '/posts/${widget.postId}',
          body: body,
        );
        postId = widget.postId;
        // Delete removed media
        for (final mediaId in _deletedMediaIds) {
          try {
            await ApiClient().authenticatedDelete(
              '/posts/$postId/media/$mediaId',
            );
          } catch (_) {}
        }
        if (_selectedMediaFiles.isNotEmpty) {
          mediaSuccess = postId != null && await _uploadMediaFiles(postId);
        }
        if (!mounted) return;
        _showSnack(
          mediaSuccess
              ? 'Post mis à jour avec succès !'
              : 'Post modifié, mais certaines images n\'ont pas été envoyées.',
          isError: !mediaSuccess,
        );
      } else {
        final response = await ApiClient().authenticatedPost(
          '/posts',
          body: {...body, 'publication_kind': 'post'},
        );
        postId = response['data']?['id']?.toString();
        if (_selectedMediaFiles.isNotEmpty) {
          mediaSuccess = postId != null && await _uploadMediaFiles(postId);
        }
        if (!mounted) return;
        _showSnack(
          mediaSuccess
              ? 'Post publié avec succès !'
              : 'Post publié, mais certaines images n\'ont pas été envoyées.',
          isError: !mediaSuccess,
        );
      }

      await Future.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      if (widget.onPostCreated != null) {
        widget.onPostCreated!();
      } else {
        Navigator.pop(context, 'updated');
      }
    } on ApiException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (e) {
      _showSnack(
        'Erreur lors de ${_isEditMode ? 'la mise à jour' : 'la publication'}.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  Future<bool> _uploadMediaFiles(String postId) async {
    setState(() => _isUploadingMedia = true);
    try {
      final token = await TokenStorage.getAccessToken();
      if (token == null) return false;
      final uri = Uri.parse('${ApiConfig.baseUrl}/posts/$postId/media');
      final request = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $token'
        ..headers['Accept'] = 'application/json';
      for (final file in _selectedMediaFiles) {
        request.files.add(
          await http.MultipartFile.fromPath(
            'files[]',
            file.path,
            filename: file.name,
          ),
        );
      }
      final streamed = await request.send();
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode >= 200 && streamed.statusCode < 300) {
        setState(() => _selectedMediaFiles.clear());
        return true;
      }
      final msg =
          _extractErrorMessage(body) ??
          'Impossible d\'envoyer les médias (${streamed.statusCode}).';
      _showSnack(msg, isError: true);
      return false;
    } catch (_) {
      _showSnack('Échec de l\'upload des médias.', isError: true);
      return false;
    } finally {
      if (mounted) setState(() => _isUploadingMedia = false);
    }
  }

  String? _extractErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        if (decoded['message'] != null) return decoded['message'].toString();
        if (decoded['errors'] != null) {
          final errors = decoded['errors'];
          if (errors is Map && errors.isNotEmpty) {
            final first = errors.values.first;
            if (first is List && first.isNotEmpty) {
              return first.first.toString();
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? AdaptiveColors.surface(context, Colors.red.shade700)
            : AdaptiveColors.surface(context, const Color(0xFFFF9800)),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _showVisibilityPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AdaptiveColors.surface(context, Colors.grey[300]),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Visibilité',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ..._visibilityOptions.map(
              (opt) => ListTile(
                leading: Icon(
                  opt['value'] == 'public'
                      ? Icons.public
                      : opt['value'] == 'friends'
                      ? Icons.people_outline
                      : Icons.lock_outline,
                  color: _selectedPrivacy == opt['value']
                      ? AdaptiveColors.foreground(
                          context,
                          const Color(0xFFFF9800),
                        )
                      : AdaptiveColors.foreground(context, Colors.grey[700]),
                ),
                title: Text(opt['label']!),
                trailing: _selectedPrivacy == opt['value']
                    ? Icon(
                        Icons.check,
                        color: AdaptiveColors.foreground(
                          context,
                          Color(0xFFFF9800),
                        ),
                      )
                    : null,
                onTap: () {
                  setState(() => _selectedPrivacy = opt['value']!);
                  Navigator.pop(context);
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdaptiveColors.surface(context, Colors.white),
      appBar: AppBar(
        backgroundColor: AdaptiveColors.surface(context, Colors.white),
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back,
            color: AdaptiveColors.foreground(context, Colors.black),
          ),
          onPressed: () {
            if (_isEditMode) {
              Navigator.pop(context);
            } else if (widget.onBackPressed != null) {
              widget.onBackPressed!();
            } else {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      const ParticulierMainScreen(initialIndex: 0),
                ),
              );
            }
          },
        ),
        title: Text(
          _isEditMode ? 'Modifier le post' : 'Créer un post',
          style: TextStyle(
            color: AdaptiveColors.foreground(context, Colors.black),
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!_isEditMode) const PublicationQuotaNotice('post'),
              // Header row: avatar + visibility + publish button
              Row(
                children: [
                  _isLoadingAvatar
                      ? Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AdaptiveColors.surface(context, Colors.grey),
                          ),
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : ReklamAvatar(
                          avatarUrl: _userAvatar,
                          displayName: _username,
                          radius: 25,
                        ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _username ?? 'Mon compte',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AdaptiveColors.foreground(
                              context,
                              Colors.black,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        GestureDetector(
                          onTap: _showVisibilityPicker,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _selectedPrivacy == 'public'
                                    ? Icons.public
                                    : _selectedPrivacy == 'friends'
                                    ? Icons.people_outline
                                    : Icons.lock_outline,
                                size: 16,
                                color: AdaptiveColors.foreground(
                                  context,
                                  Colors.grey[600],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _privacyLabel,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AdaptiveColors.foreground(
                                    context,
                                    Colors.grey[600],
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.arrow_drop_down,
                                size: 20,
                                color: AdaptiveColors.foreground(
                                  context,
                                  Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    onPressed:
                        (_isPosting || _isUploadingMedia || _isCompressingVideo)
                        ? null
                        : _publishPost,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AdaptiveColors.surface(
                        context,
                        const Color(0xFFFF9800),
                      ),
                      foregroundColor: AdaptiveColors.foreground(
                        context,
                        Colors.white,
                      ),
                      disabledBackgroundColor: AdaptiveColors.surface(
                        context,
                        Colors.grey[300],
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: (_isPosting || _isUploadingMedia)
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AdaptiveColors.foreground(
                                context,
                                Colors.white,
                              ),
                            ),
                          )
                        : Text(
                            _isEditMode ? 'Mettre à jour' : 'Publier',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Content text field
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AdaptiveColors.surface(context, Colors.grey[100]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TextField(
                  controller: _postController,
                  maxLines: 8,
                  maxLength: 5000,
                  decoration: InputDecoration(
                    hintText: 'Quoi de neuf?',
                    hintStyle: TextStyle(
                      color: AdaptiveColors.foreground(
                        context,
                        Colors.grey[600],
                      ),
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    counterStyle: TextStyle(
                      fontSize: 11,
                      color: AdaptiveColors.foreground(
                        context,
                        Colors.grey[400],
                      ),
                    ),
                  ),
                  style: TextStyle(
                    fontSize: 14,
                    color: AdaptiveColors.foreground(context, Colors.black87),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Text(
                  'Partagez un moment ou une information avec votre communauté',
                  style: TextStyle(
                    fontSize: 12,
                    color: AdaptiveColors.foreground(context, Colors.grey[500]),
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Existing media previews (edit mode)
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _postController,
                builder: (_, value, __) => SocialVideoPreview(text: value.text),
              ),
              if (_existingMedia.isNotEmpty) ...[
                _buildExistingMediaGrid(),
                const SizedBox(height: 12),
              ],
              // New media previews grid
              if (_selectedMediaFiles.isNotEmpty) ...[
                _buildMediaGrid(),
                const SizedBox(height: 16),
              ],

              // Action buttons
              _buildActionButton(
                icon: _isCompressingVideo
                    ? Icons.compress
                    : Icons.image_outlined,
                label: _isCompressingVideo
                    ? 'Compression de la vidéo…'
                    : _selectedMediaFiles.isEmpty
                    ? 'Photos / Vidéos'
                    : 'Photos / Vidéos (${_selectedMediaFiles.length}/10)',
                color: AdaptiveColors.surface(context, const Color(0xFF00BCD4)),
                onTap: _isCompressingVideo ? null : _pickMedia,
              ),
              const SizedBox(height: 40),

              // Bottom publish button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed:
                      (_isPosting || _isUploadingMedia || _isCompressingVideo)
                      ? null
                      : _publishPost,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFFF9800),
                    ),
                    foregroundColor: AdaptiveColors.foreground(
                      context,
                      Colors.white,
                    ),
                    disabledBackgroundColor: AdaptiveColors.surface(
                      context,
                      Colors.grey[300],
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: (_isPosting || _isUploadingMedia)
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AdaptiveColors.foreground(
                              context,
                              Colors.white,
                            ),
                          ),
                        )
                      : Text(
                          _isEditMode ? 'Mettre à jour' : 'Publier',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMediaGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: _selectedMediaFiles.length,
      itemBuilder: (_, i) {
        final file = _selectedMediaFiles[i];
        final ext = file.extension?.toLowerCase() ?? '';
        final isImage = ['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(ext);
        final isVideo = ['mp4', 'mov', 'avi'].contains(ext);

        return Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: isImage && file.bytes != null
                  ? Image.memory(file.bytes!, fit: BoxFit.cover)
                  : isVideo
                  ? _VideoThumbnailWidget(videoPath: file.path)
                  : Container(
                      color: AdaptiveColors.surface(context, Colors.grey[300]),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.play_circle_outline,
                              size: 40,
                              color: AdaptiveColors.foreground(
                                context,
                                Colors.grey[700],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            if (isVideo)
              Positioned(
                top: 4,
                left: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AdaptiveColors.surface(context, Colors.black54),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'VIDEO',
                    style: TextStyle(
                      color: AdaptiveColors.foreground(context, Colors.white),
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () => _removeMedia(i),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AdaptiveColors.surface(context, Colors.black54),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.close,
                    size: 14,
                    color: AdaptiveColors.foreground(context, Colors.white),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String _buildStorageUrl(String? url) {
    if (url == null || url.isEmpty) return '';
    final serverBase = ApiConfig.baseUrl.replaceAll('/api', '');
    if (url.startsWith('http')) return url;
    return '$serverBase$url';
  }

  Widget _buildExistingMediaGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: _existingMedia.length,
      itemBuilder: (_, i) {
        final media = _existingMedia[i];
        final url = _buildStorageUrl(media['url']?.toString());
        final fileType = media['file_type']?.toString() ?? 'image';
        final isImage = fileType == 'image';
        return Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: isImage && url.isNotEmpty
                  ? Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: AdaptiveColors.surface(
                          context,
                          Colors.grey[200],
                        ),
                        child: Icon(
                          Icons.broken_image,
                          color: AdaptiveColors.foreground(
                            context,
                            Colors.grey,
                          ),
                        ),
                      ),
                    )
                  : url.isNotEmpty
                  ? _VideoThumbnailWidget(videoPath: url)
                  : Container(
                      color: AdaptiveColors.surface(context, Colors.black87),
                      child: Center(
                        child: Icon(
                          Icons.play_circle_outline,
                          size: 36,
                          color: AdaptiveColors.foreground(
                            context,
                            Colors.white,
                          ),
                        ),
                      ),
                    ),
            ),
            if (!isImage)
              Positioned(
                top: 4,
                left: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AdaptiveColors.surface(context, Colors.black54),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'VIDEO',
                    style: TextStyle(
                      color: AdaptiveColors.foreground(context, Colors.white),
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () {
                  final mediaId = media['id'];
                  if (mediaId != null) {
                    _deletedMediaIds.add(
                      mediaId is int
                          ? mediaId
                          : int.tryParse(mediaId.toString()) ?? 0,
                    );
                  }
                  setState(() => _existingMedia.removeAt(i));
                },
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AdaptiveColors.surface(context, Colors.black54),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.close,
                    size: 14,
                    color: AdaptiveColors.foreground(context, Colors.white),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                color: AdaptiveColors.foreground(context, Colors.grey[800]),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Widget to display video thumbnail using video_thumbnail package
class _VideoThumbnailWidget extends StatefulWidget {
  final String videoPath;

  const _VideoThumbnailWidget({required this.videoPath});

  @override
  State<_VideoThumbnailWidget> createState() => _VideoThumbnailWidgetState();
}

class _VideoThumbnailWidgetState extends State<_VideoThumbnailWidget> {
  Uint8List? _thumbnailData;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _generateThumbnail();
  }

  Future<void> _generateThumbnail() async {
    try {
      final thumbnail = await VideoThumbnail.thumbnailData(
        video: widget.videoPath,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 300,
        quality: 75,
      );
      if (mounted) {
        setState(() {
          _thumbnailData = thumbnail;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        color: AdaptiveColors.surface(context, Colors.grey[300]),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    if (_thumbnailData != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(_thumbnailData!, fit: BoxFit.cover),
          // Play icon overlay
          Center(
            child: Container(
              decoration: BoxDecoration(
                color: AdaptiveColors.surface(
                  context,
                  Colors.black,
                ).withValues(alpha: 0.4),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.play_circle_outline,
                size: 40,
                color: AdaptiveColors.foreground(context, Colors.white),
              ),
            ),
          ),
        ],
      );
    }

    // Fallback if thumbnail generation failed
    return Container(
      color: AdaptiveColors.surface(context, Colors.grey[300]),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.play_circle_outline,
              size: 40,
              color: AdaptiveColors.foreground(context, Colors.grey[700]),
            ),
          ],
        ),
      ),
    );
  }
}
