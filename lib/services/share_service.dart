import 'package:share_plus/share_plus.dart';
import 'package:myreklam/config/api_config.dart';

/// Centralised share service for all entity types.
/// Uses the configured backend deep links so mobile users can open the app.
class ShareService {
  static String get _baseUrl => ApiConfig.publicWebsiteOrigin;

  /// Maps the internal API slug to the public URL path segment used on the website.
  static String _urlPath(String apiSlug) {
    switch (apiSlug) {
      case 'bon-plans':
        return 'bons-plans';
      case 'events':
        return 'evenements';
      case 'trainings':
        return 'formations';
      case 'job-offers':
        return 'emplois';
      case 'demandes':
        return 'demandes';
      case 'posts':
        return 'posts';
      case 'reels':
        return 'reels';
      case 'profiles':
        return 'profil';
      default:
        return apiSlug;
    }
  }

  /// Builds the public share URL for an entity.
  /// Public preview page with explicit website and app links.
  static String buildUrl(String apiSlug, String entityId) =>
      '$_baseUrl/s/${_urlPath(apiSlug)}/${Uri.encodeComponent(entityId)}';

  /// Shares an entity using the native OS share sheet.
  /// [title] is used as the share subject and prepended to the link.
  static Future<void> shareEntity(
    String apiSlug,
    String entityId, {
    String? title,
    String? mediaUrl,
  }) async {
    final url = buildUrl(apiSlug, entityId);
    final text = title != null && title.isNotEmpty ? '$title\n\n$url' : url;

    await Share.share(text, subject: title ?? 'MyReklam');
  }
}
