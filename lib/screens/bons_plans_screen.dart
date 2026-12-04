import 'package:myreklam/widgets/mention_picker_button.dart';
import 'package:myreklam/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:myreklam/services/share_service.dart';
import 'package:myreklam/screens/notifications_screen.dart';
import 'package:myreklam/screens/profile_particulier/particulier_public_view_screen.dart';
import 'package:myreklam/screens/profile_pro/pro_publicView_Screen.dart';
import 'package:myreklam/services/reaction_cache_service.dart';
import 'package:myreklam/widgets/app_layout.dart';
import 'package:myreklam/widgets/post_content_card.dart';
import 'package:myreklam/widgets/bon_plan_carousel.dart';
import 'package:myreklam/widgets/reklam_avatar.dart';
import 'package:myreklam/widgets/likers_modal.dart';
import 'package:myreklam/widgets/report_reason_dialog.dart';
import 'package:myreklam/screens/particulier_main_screen.dart';
import 'package:myreklam/screens/pro_post_detail_screen.dart';
import 'package:myreklam/services/api_client.dart';
import 'package:myreklam/services/mys_earning_service.dart';
import 'package:myreklam/config/api_config.dart';
import 'package:myreklam/utils/address_formatter.dart';
import 'package:myreklam/utils/user_session.dart';
import 'package:myreklam/utils/guest_access.dart';
import 'package:myreklam/screens/profile_pro/pro_reward_screen.dart';

class BonsPlansScreen extends StatefulWidget {
  const BonsPlansScreen({super.key});

  @override
  State<BonsPlansScreen> createState() => _BonsPlansScreenState();
}

class _ReactionData {
  int likesCount;
  int commentsCount;
  String? userReaction; // 'like' or null

  _ReactionData({
    this.likesCount = 0,
    this.commentsCount = 0,
    this.userReaction,
  });
}

class _BonsPlansScreenState extends State<BonsPlansScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _isLoading = true;
  String? _error;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await ApiClient().get(
        '/feed/latest?type=bon_plan&limit=20',
      );
      final data = response['data'];
      List<Map<String, dynamic>> fetched = [];
      if (data is Map<String, dynamic> && data['items'] is List) {
        fetched = List<Map<String, dynamic>>.from(data['items'] as List);
      }
      if (mounted) {
        // Seed reactions BEFORE setState to prevent _getReaction pre-populating with empty data
        for (final item in fetched) {
          final itemId = item['id']?.toString() ?? '';
          if (itemId.isNotEmpty) {
            _seedReactionFromResource('bon-plans', itemId, item, force: true);
          }
        }
        setState(() {
          _items = fetched;
          _isLoading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Impossible de charger les bons plans.';
          _isLoading = false;
        });
      }
    }
  }

  String? _buildStorageUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http')) return url;
    final serverBase = ApiConfig.baseUrl.replaceAll('/api', '');
    return '$serverBase/storage/$url';
  }

  String _stripHtml(String html) {
    return html.replaceAll(RegExp(r'<[^>]*>'), '');
  }

  String _timeAgo(String? dateStr) {
    if (dateStr == null) return '';
    try {
      final date = DateTime.parse(dateStr);
      final diff = DateTime.now().difference(date);
      if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes}min';
      if (diff.inHours < 24) return 'il y a ${diff.inHours}h';
      if (diff.inDays < 7) return 'il y a ${diff.inDays}j';
      if (diff.inDays < 30) return 'il y a ${diff.inDays ~/ 7} sem.';
      return 'il y a ${diff.inDays ~/ 30} mois';
    } catch (_) {
      return '';
    }
  }

  String _buildDeliveryInfo(Map<String, dynamic>? pickupMethods) {
    if (pickupMethods == null) return 'Non spécifié';
    final inStore = pickupMethods['in_store'] == true;
    final delivery = pickupMethods['delivery'] == true;
    if (inStore && delivery) return 'En magasin et livraison';
    if (inStore) return 'En magasin uniquement';
    if (delivery) return 'Livraison disponible';
    return 'Non spécifié';
  }

  static const _defaultAvatar =
      'assets/images/dashboard_particulier/Ellipse 10.png';

  Future<String?> _getCurrentUserId({bool forceRefresh = false}) async {
    if (!forceRefresh && _currentUserId != null) {
      return _currentUserId;
    }
    try {
      final response = await ApiClient().authenticatedGet('/profile/me');
      final data = response['user'] as Map<String, dynamic>?;
      final id = data?['id']?.toString();

      // Sync mys and parrainage_code to UserSession
      if (data != null) {
        final mys = data['mys'];
        final parrainageCode = data['parrainage_code'];
        if (mys != null) {
          UserSession().updateMys(mys);
        }
        if (parrainageCode != null) {
          UserSession().updateParrainageCode(parrainageCode);
        }
      }

      if (mounted) {
        setState(() => _currentUserId = id);
      } else {
        _currentUserId = id;
      }
      return id;
    } catch (e) {
      debugPrint('Error fetching current user ID: $e');
      return _currentUserId;
    }
  }

  Future<void> _navigateToBonPlanDetail(Map<String, dynamic> bp) async {
    final bonPlanId = bp['id']?.toString();
    if (bonPlanId == null || bonPlanId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d\'ouvrir ce bon plan')),
      );
      return;
    }

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final response = await ApiClient().authenticatedGet(
        '/bonplans/$bonPlanId',
      );
      if (!mounted) return;
      Navigator.pop(context); // dismiss loading

      final data = response['data'] as Map<String, dynamic>? ?? response;
      final user = data['user'] as Map<String, dynamic>?;
      // Use the enhanced user data with proper display name and avatar
      final profileImage =
          user?['avatar_url']?.toString() ??
          _buildStorageUrl(user?['avatar']?.toString()) ??
          _defaultAvatar;
      // Use display_name which contains company_name for pro or pseudo for particulier
      final username =
          user?['display_name']?.toString() ??
          user?['name']?.toString() ??
          'Utilisateur';
      final userType = user?['account_type']?.toString() ?? 'Particulier';
      final title = data['title']?.toString() ?? 'Bon plan';

      // Check if current user is the owner by comparing user_id from feed data
      final bonPlanUserId =
          bp['user_id']?.toString() ?? data['user_id']?.toString();
      final currentUserId = await _getCurrentUserId();
      final isOwner =
          bonPlanUserId != null &&
          currentUserId != null &&
          bonPlanUserId == currentUserId;
      final description = _stripHtml(data['description']?.toString() ?? '');
      final descriptionDelta = data['description_delta'];
      final category = data['category']?.toString() ?? '';
      final subCategory = data['sub_category']?.toString() ?? '';
      final type = data['type']?.toString() ?? '';
      final availableAt =
          data['available_at_name']?.toString() ?? 'Non spécifié';
      final validityType = data['validity_type']?.toString() ?? 'permanent';
      final validFrom = data['valid_from']?.toString();
      final validUntil = data['valid_until']?.toString();
      final link = data['link']?.toString();
      final pickupMethods = data['pickup_methods'] as Map<String, dynamic>?;
      final deliveryInfo = _buildDeliveryInfo(pickupMethods);
      final locationCity = data['location_city']?.toString();
      final locationPostalCode = data['location_postal_code']?.toString();
      final location = AddressFormatter.format(
        postalCode: locationPostalCode,
        city: locationCity,
      );
      final mediaFiles = data['media_files'] as List?;
      final images = _extractImages(mediaFiles);
      final reductionLabel = data['reduction_label']?.toString();

      final tags = <PostTag>[
        if (category.isNotEmpty)
          PostTag(
            title: category,
            icon: Icons.local_offer_outlined,
            color: AdaptiveColors.foreground(context, Colors.orange),
          ),
        if (subCategory.isNotEmpty)
          PostTag(
            title: subCategory,
            icon: Icons.grid_view_outlined,
            color: AdaptiveColors.foreground(context, Colors.grey),
          ),
        if (type.isNotEmpty)
          PostTag(
            title: type,
            icon: Icons.check_circle_outline,
            color: AdaptiveColors.foreground(context, Colors.green),
          ),
      ];

      if (!mounted) return;
      final acceptMessages = data['accept_messages'] == true;

      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ProPostDetailScreen(
            images: images,
            discount: reductionLabel,
            avatar: profileImage,
            name: username,
            userType: userType,
            title: title,
            description: description,
            descriptionDelta: descriptionDelta,
            tags: tags,
            time: _buildTimeAgo(data['created_at']?.toString()),
            availability: availableAt,
            validityType: validityType,
            validFrom: validFrom,
            validUntil: validUntil,
            deliveryInfo: deliveryInfo,
            location: location,
            link: link,
            isOwner: isOwner,
            bonPlanId: bonPlanId,
            bonPlanData: data,
            acceptMessages: acceptMessages,
            authorData: user,
            promo_code: bp['promo_code'],
          ),
        ),
      );
      if (result == 'deleted' && mounted) _loadData();
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context); // dismiss loading
      debugPrint('Error fetching bon plan detail: $e');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur lors du chargement: $e')));
    }
  }

  List<String> _extractImages(List? mediaFiles) {
    if (mediaFiles == null || mediaFiles.isEmpty) {
      return [];
    }
    final images = mediaFiles
        .where((m) => m is Map && m['url'] != null)
        .map((m) => _buildStorageUrl(m['url']?.toString()) ?? '')
        .where((url) => url.isNotEmpty)
        .toList();

    return images;
  }

  Widget _buildNotifBubble() {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const NotificationsScreen()),
        );
      },
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AdaptiveColors.surface(context, const Color(0xFFE6F7EF)),
          border: Border.all(
            color: AdaptiveColors.border(context, const Color(0xFF2A8143)),
            width: 1.5,
          ),
        ),
        child: Icon(
          Icons.notifications,
          color: AdaptiveColors.foreground(context, Color(0xFF2A8143)),
          size: 18,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppLayout(
      backgroundColor: AdaptiveColors.surface(context, const Color(0xFFF9F9FB)),
      onTabTapped: (index) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (context) => ParticulierMainScreen(initialIndex: index),
          ),
          (route) => false,
        );
      },
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            floating: false,
            pinned: true,
            snap: false,
            backgroundColor: AdaptiveColors.surface(
              context,
              const Color(0xFF2A8143),
            ),
            automaticallyImplyLeading: false,
            elevation: 0,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(30),
                bottomRight: Radius.circular(30),
              ),
            ),
            flexibleSpace: LayoutBuilder(
              builder: (context, constraints) {
                final double appBarHeight = constraints.maxHeight;
                final double expandRatio =
                    ((appBarHeight - kToolbarHeight) / (120 - kToolbarHeight))
                        .clamp(0.0, 1.0);
                final bool isCollapsed = expandRatio < 0.1;

                return FlexibleSpaceBar(
                  background: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AdaptiveColors.surface(context, Color(0xFF2A8143)),
                          AdaptiveColors.surface(context, Color(0xFF3AAE5E)),
                        ],
                      ),
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(30),
                        bottomRight: Radius.circular(30),
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: 16,
                          right: 16,
                          bottom: 10,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: 8,
                                right: 6,
                              ),
                              child: GestureDetector(
                                onTap: () => Navigator.pop(context),
                                child: Icon(
                                  Icons.arrow_back,
                                  color: AdaptiveColors.foreground(
                                    context,
                                    Colors.white,
                                  ),
                                  size: 22,
                                ),
                              ),
                            ),
                            Text(
                              'Bons plans',
                              style: TextStyle(
                                color: AdaptiveColors.foreground(
                                  context,
                                  Colors.white,
                                ),
                                fontSize: 22,
                                fontFamily: 'Manjari',
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  titlePadding: EdgeInsets.zero,
                  title: isCollapsed
                      ? SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                GestureDetector(
                                  onTap: () => Navigator.pop(context),
                                  child: Icon(
                                    Icons.arrow_back,
                                    color: AdaptiveColors.foreground(
                                      context,
                                      Colors.white,
                                    ),
                                    size: 22,
                                  ),
                                ),
                                _buildNotifBubble(),
                              ],
                            ),
                          ),
                        )
                      : null,
                );
              },
            ),
            actions: [
              GestureDetector(
                onTap: () {
                  if (!GuestAccess.ensureAuthenticated(
                    context,
                    featureName: 'voir les récompenses',
                  )) {
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ProRewardScreen(),
                    ),
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AdaptiveColors.surface(
                      context,
                      const Color(0xFFFFF9E6),
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AdaptiveColors.border(
                        context,
                        const Color(0xFFFFD700),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/images/profil_pro/reward.png',
                        width: 12,
                        height: 12,
                      ),
                      SizedBox(width: 4),
                      Text(
                        UserSession().mys.toString(),
                        style: TextStyle(
                          color: AdaptiveColors.foreground(
                            context,
                            Color(0xFFFFD700),
                          ),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'My\'s',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: _buildNotifBubble(),
              ),
            ],
          ),

          // Search bar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AdaptiveColors.surface(context, Colors.white),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AdaptiveColors.border(
                            context,
                            Colors.grey,
                          ).withValues(alpha: 0.2),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search,
                            color: AdaptiveColors.foreground(
                              context,
                              Colors.grey[400],
                            ),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Rechercher un bon plan, une marque...',
                              style: TextStyle(
                                color: AdaptiveColors.foreground(
                                  context,
                                  Colors.grey[400],
                                ),
                                fontSize: 13,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    height: 44,
                    width: 44,
                    decoration: BoxDecoration(
                      color: AdaptiveColors.surface(context, Colors.white),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AdaptiveColors.border(
                          context,
                          Colors.grey,
                        ).withValues(alpha: 0.2),
                      ),
                    ),
                    child: Icon(
                      Icons.tune,
                      color: AdaptiveColors.foreground(
                        context,
                        Colors.grey[500],
                      ),
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Post cards
          if (_isLoading)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (_error != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(
                      _error!,
                      style: TextStyle(
                        color: AdaptiveColors.foreground(context, Colors.red),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _loadData,
                      child: const Text('Réessayer'),
                    ),
                  ],
                ),
              ),
            )
          else if (_items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: Center(
                  child: Text(
                    'Aucun bon plan disponible pour le moment.',
                    style: TextStyle(
                      color: AdaptiveColors.foreground(context, Colors.grey),
                    ),
                  ),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final item = _items[index];
                final resource =
                    item['resource'] as Map<String, dynamic>? ?? {};
                return _buildBonPlanCard(resource);
              }, childCount: _items.length),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
        ],
      ),
    );
  }

  int _calculateDiscount(dynamic originalPrice, dynamic finalPrice) {
    final original = double.tryParse(originalPrice.toString()) ?? 0;
    final finalP = double.tryParse(finalPrice.toString()) ?? 0;
    if (original <= 0 || finalP <= 0 || finalP >= original) return 0;
    final discount = ((original - finalP) / original * 100).round();
    return discount;
  }

  Widget _buildBonPlanCard(Map<String, dynamic> bp) {
    final bpId = bp['id']?.toString() ?? '';
    final title = bp['title']?.toString() ?? '';
    final category = bp['category']?.toString() ?? '';
    final subCategory = bp['sub_category']?.toString() ?? '';
    final type = bp['type']?.toString() ?? '';
    final merchantName = bp['available_at_name']?.toString() ?? '';
    final locationType = bp['available_location_type']?.toString() ?? '';
    final createdAt = bp['created_at']?.toString();
    // Support both media_files (from BonPlanController) and media (from FeedController)
    final mediaFilesFromFiles = bp['media_files'] as List? ?? [];
    final mediaFromMedia = bp['media'] as List? ?? [];
    final mediaFiles = [...mediaFilesFromFiles, ...mediaFromMedia];

    // Debug logging for image URLs
    debugPrint('=== BON PLAN #$bpId MEDIA DEBUG ===');
    debugPrint('media_files count: ${mediaFilesFromFiles.length}');
    debugPrint('media count: ${mediaFromMedia.length}');
    for (final m in mediaFiles) {
      debugPrint('Media item: $m');
    }

    final imageUrls = mediaFiles
        .where((m) => m['type'] == 'image' || m['type'] == null)
        .map((m) {
          final rawUrl = m['url']?.toString() ?? '';
          final resolvedUrl = _buildStorageUrl(rawUrl) ?? '';
          debugPrint('Raw URL: $rawUrl -> Resolved: $resolvedUrl');
          return resolvedUrl;
        })
        .where((url) => url.isNotEmpty)
        .toList();
    debugPrint('Final imageUrls: $imageUrls');
    debugPrint('=====================================');
    // Check if already favorited by current user
    final favoris = bp['bon_plan_favorites'] as List? ?? [];
    final currentUserId = UserSession().id;
    final bool initialIsFavorited =
        currentUserId != null &&
        favoris.any(
          (f) =>
              f is Map &&
              (f['user_id']?.toString() == currentUserId ||
                  f['user']?['id']?.toString() == currentUserId),
        );

    // Use ValueNotifier for state that persists across rebuilds
    final isFavoritedNotifier = ValueNotifier<bool>(initialIsFavorited);

    return StatefulBuilder(
      builder: (context, setState) {
        bool isLoading = false;

        Future<void> toggleFavorite() async {
          if (isLoading) return;

          // Toggle immediately for responsive UI
          isFavoritedNotifier.value = !isFavoritedNotifier.value;
          setState(() => isLoading = true);

          try {
            if (!isFavoritedNotifier.value) {
              // Remove from favorites
              await ApiClient().authenticatedDelete('/bonplans/$bpId/favorite');
              // Update underlying data to persist state across rebuilds
              if (bp['bon_plan_favorites'] is List) {
                (bp['bon_plan_favorites'] as List).removeWhere(
                  (f) =>
                      f is Map &&
                      (f['user_id']?.toString() == currentUserId ||
                          f['user']?['id']?.toString() == currentUserId),
                );
              }
            } else {
              // Add to favorites
              await ApiClient().authenticatedPost('/bonplans/$bpId/favorite');
              // Update underlying data to persist state across rebuilds
              if (bp['bon_plan_favorites'] is! List) {
                bp['bon_plan_favorites'] = [];
              }
              (bp['bon_plan_favorites'] as List).add({
                'user_id': currentUserId,
                'user': {'id': currentUserId},
              });
            }

            setState(() {
              isLoading = false;
            });

            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    isFavoritedNotifier.value
                        ? 'Ajouté aux favoris'
                        : 'Retiré des favoris',
                    style: TextStyle(
                      color: AdaptiveColors.foreground(context, Colors.white),
                    ),
                  ),
                  duration: const Duration(seconds: 2),
                  backgroundColor: AdaptiveColors.surface(
                    context,
                    Colors.green,
                  ),
                ),
              );
            }
          } catch (e) {
            debugPrint('Favorite toggle error: $e');
            // Revert on error
            isFavoritedNotifier.value = !isFavoritedNotifier.value;
            setState(() {
              isLoading = false;
            });

            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Erreur lors de la mise à jour des favoris'),
                  backgroundColor: AdaptiveColors.surface(context, Colors.red),
                ),
              );
            }
          }
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AdaptiveColors.surface(context, Colors.white),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Image carousel at top
                  if (imageUrls.isNotEmpty)
                    _buildBonPlanImageCarousel(imageUrls),

                  // Title
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      imageUrls.isNotEmpty ? 16 : 56,
                      100,
                      0,
                    ),
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AdaptiveColors.foreground(
                          context,
                          Color(0xFF333333),
                        ),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Description
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _buildBonPlanDescription(bp),
                  ),
                  const SizedBox(height: 12),

                  // Price instead of tags
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        bp['original_price'] != null && bp['price'] == null
                            ? Text(
                                '${bp['original_price']}€',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: AdaptiveColors.foreground(
                                    context,
                                    Color(0xFF2E9B5B),
                                  ),
                                ),
                              )
                            : (type == 'Infos pouvoir d\'achat'
                                  ? SizedBox.shrink()
                                  : Text(
                                      bp['price'] != null &&
                                              bp['price'].toString().isNotEmpty
                                          ? '${bp['price']}€'
                                          : 'Gratuit',
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: AdaptiveColors.foreground(
                                          context,
                                          Color(0xFF2E9B5B),
                                        ),
                                      ),
                                    )),
                        if (bp['price'] != null &&
                            bp['original_price'] != null &&
                            bp['original_price'].toString().isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            '${bp['original_price']}€',
                            style: TextStyle(
                              fontSize: 14,
                              color: AdaptiveColors.foreground(
                                context,
                                Colors.grey[500],
                              ),
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          // Discount badge
                          if (bp['price'] != null &&
                              bp['price'].toString().isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AdaptiveColors.surface(
                                  context,
                                  const Color(0xFFFF5722),
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '-${_calculateDiscount(bp['original_price'], bp['price'])}%',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AdaptiveColors.foreground(
                                    context,
                                    Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                        // Promo code as tag
                        if (bp['promo_code'] != null &&
                            bp['promo_code'].toString().isNotEmpty) ...[
                          Spacer(),
                          Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AdaptiveColors.surface(
                                  context,
                                  const Color(0xFF2E9B5B),
                                ).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: AdaptiveColors.border(
                                    context,
                                    const Color(0xFF2E9B5B),
                                  ),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.local_offer_outlined,
                                    size: 14,
                                    color: AdaptiveColors.foreground(
                                      context,
                                      Color(0xFF2E9B5B),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Code promo: ${bp['promo_code']}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: AdaptiveColors.foreground(
                                        context,
                                        Color(0xFF2E9B5B),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Merchant + time
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        if (merchantName.isNotEmpty) ...[
                          Icon(
                            Icons.store_outlined,
                            size: 14,
                            color: AdaptiveColors.foreground(
                              context,
                              Colors.grey[500],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '$locationType chez $merchantName',
                              style: TextStyle(
                                fontSize: 12,
                                color: AdaptiveColors.foreground(
                                  context,
                                  Colors.grey[600],
                                ),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ] else
                          const Spacer(),
                        if (createdAt != null) ...[
                          Icon(
                            Icons.access_time,
                            size: 14,
                            color: AdaptiveColors.foreground(
                              context,
                              Colors.grey[500],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _buildTimeAgo(createdAt),
                            style: TextStyle(
                              fontSize: 12,
                              color: AdaptiveColors.foreground(
                                context,
                                Colors.grey[600],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Divider(height: 1),
                  ),
                  const SizedBox(height: 10),
                  if (bpId.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildReactionBar(
                        'bon-plans',
                        bpId,
                        acceptedMessages: bp['accept_messages'] == true,
                        authorData: bp['user'] as Map<String, dynamic>?,
                      ),
                    ),
                  const SizedBox(height: 10),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Divider(height: 1),
                  ),
                  const SizedBox(height: 12),
                  // CTA Button
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _navigateToBonPlanDetail(bp),
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: const Text('VOIR LE BON PLAN'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AdaptiveColors.surface(
                            context,
                            const Color(0xFFFF9800),
                          ),
                          foregroundColor: AdaptiveColors.foreground(
                            context,
                            Colors.white,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              // Favorite button at top-left
              Positioned(
                top: 12,
                left: 12,
                child: GestureDetector(
                  onTap: isLoading ? null : toggleFavorite,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AdaptiveColors.surface(
                        context,
                        Colors.white,
                      ).withValues(alpha: 0.9),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: isLoading
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AdaptiveColors.foreground(
                                context,
                                Colors.grey[600],
                              ),
                            ),
                          )
                        : Icon(
                            isFavoritedNotifier.value
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: isFavoritedNotifier.value
                                ? AdaptiveColors.foreground(context, Colors.red)
                                : AdaptiveColors.foreground(
                                    context,
                                    Colors.grey[600],
                                  ),
                            size: 20,
                          ),
                  ),
                ),
              ),
              if (canReportResource(bp))
                Positioned(
                  top: 12,
                  left: 58,
                  child: GestureDetector(
                    onTap: () => showAnnouncementReportDialog(
                      context: context,
                      entityType: 'bonplans',
                      entityId: bpId,
                      title: title,
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AdaptiveColors.surface(
                          context,
                          Colors.white,
                        ).withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.report_outlined,
                        color: AdaptiveColors.foreground(
                          context,
                          Colors.redAccent,
                        ),
                        size: 20,
                      ),
                    ),
                  ),
                ),
              // Bon Plan tag at top-right
              Positioned(
                top: 12,
                right: 12,
                child: _buildTypeTag(
                  'Bon Plan',
                  AdaptiveColors.surface(context, const Color(0xFFFF9800)),
                  Icons.local_offer,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBonPlanImageCarousel(List<String> urls) {
    if (urls.length == 1) {
      return _buildBonPlanImage(urls.first);
    }

    return BonPlanCarousel(urls: urls);
  }

  Widget _buildBonPlanImage(String url) {
    return Image.network(
      url,
      width: double.infinity,
      height: 220,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return Container(
          height: 220,
          color: AdaptiveColors.surface(context, Colors.grey[100]),
          child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      },
      errorBuilder: (_, error, ___) {
        debugPrint('Image load error: $error');
        return Container(
          height: 220,
          color: AdaptiveColors.surface(context, Colors.grey[200]),
          child: Center(
            child: Icon(
              Icons.image_not_supported,
              color: AdaptiveColors.foreground(context, Colors.grey),
              size: 40,
            ),
          ),
        );
      },
    );
  }

  Widget _buildTypeTag(String label, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color, color.withValues(alpha: 0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(16),
          bottomLeft: Radius.circular(12),
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: AdaptiveColors.foreground(context, Colors.white),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: AdaptiveColors.foreground(context, Colors.white),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _buildTimeAgo(String? isoDate) {
    if (isoDate == null) return '';
    try {
      final created = DateTime.parse(isoDate).toLocal();
      final diff = DateTime.now().difference(created);
      if (diff.inMinutes < 1) return "à l'instant";
      if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
      if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
      if (diff.inDays < 7) return 'il y a ${diff.inDays} j';
      final weeks = (diff.inDays / 7).floor();
      if (weeks < 4) return 'il y a $weeks sem';
      final months = (diff.inDays / 30).floor();
      return 'il y a $months mois';
    } catch (_) {
      return '';
    }
  }

  Widget _buildBonPlanDescription(Map<String, dynamic> item) {
    final descriptionPlain = item['description']?.toString() ?? '';
    final cleanText = _stripHtml(descriptionPlain);

    if (cleanText.isEmpty) {
      return const SizedBox.shrink();
    }

    return _ExpandableDescription(text: cleanText);
  }

  final Map<String, _ReactionData> _reactions = {};

  String _reactionKey(String apiSlug, String entityId) =>
      '${apiSlug}_$entityId';

  int _asInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    if (value is double) return value.toInt();
    return 0;
  }

  _ReactionData _getReaction(String apiSlug, String entityId) {
    final key = _reactionKey(apiSlug, entityId);
    return _reactions.putIfAbsent(key, () => _ReactionData());
  }

  void _seedReactionFromResource(
    String apiSlug,
    String entityId,
    Map<String, dynamic> resource, {
    bool force = false,
  }) {
    final key = _reactionKey(apiSlug, entityId);
    if (!_reactions.containsKey(key) || force) {
      final apiReaction = resource['user_reaction']?.toString();
      // Prefer API value over cache - cache is for offline fallback only
      final userReaction =
          apiReaction ??
          (ReactionCacheService.isCached(apiSlug, entityId)
              ? ReactionCacheService.load(apiSlug, entityId)
              : null);
      final apiCount = _asInt(resource['likes_count']);
      final cachedCount = ReactionCacheService.loadCount(apiSlug, entityId);
      final apiCommentsCount = _asInt(resource['comments_count']);
      final cachedCommentsCount = ReactionCacheService.loadCommentsCount(
        apiSlug,
        entityId,
      );
      _reactions[key] = _ReactionData(
        likesCount: (cachedCount != null && cachedCount > apiCount)
            ? cachedCount
            : apiCount,
        commentsCount:
            (cachedCommentsCount != null &&
                cachedCommentsCount > apiCommentsCount)
            ? cachedCommentsCount
            : apiCommentsCount,
        userReaction: userReaction,
      );
    }
  }

  Future<void> _refreshReactionFromApi(String apiSlug, String entityId) async {
    try {
      final response = await ApiClient().authenticatedGet(
        '/$apiSlug/$entityId',
      );
      final data = response['data'] as Map<String, dynamic>?;
      if (data != null && mounted) {
        setState(() {
          final key = _reactionKey(apiSlug, entityId);
          _reactions[key] = _ReactionData(
            likesCount: _asInt(data['likes_count']),
            commentsCount: _asInt(data['comments_count']),
            userReaction: data['user_reaction']?.toString(),
          );
        });
      }
    } catch (e) {
      debugPrint('Error refreshing reaction: $e');
    }
  }

  Future<void> _toggleReaction(
    String apiSlug,
    String entityId,
    String type,
  ) async {
    final data = _getReaction(apiSlug, entityId);

    // Optimistic update
    final oldReaction = data.userReaction;
    final oldLikes = data.likesCount;

    setState(() {
      if (oldReaction == type) {
        data.userReaction = null;
        if (type == 'like') data.likesCount--;
      } else {
        if (oldReaction == 'like') data.likesCount--;
        data.userReaction = type;
        if (type == 'like') data.likesCount++;
      }
    });

    try {
      final response = await ApiClient().authenticatedPost(
        '/$apiSlug/$entityId/reactions',
        body: {'type': type},
      );
      final respData = response['data'] as Map<String, dynamic>?;
      if (respData != null && mounted) {
        final newReaction = respData['user_reaction']?.toString();
        setState(() {
          data.likesCount = _asInt(respData['likes_count']);
          data.userReaction = newReaction;
        });
        ReactionCacheService.save(apiSlug, entityId, newReaction);
        ReactionCacheService.saveCount(apiSlug, entityId, data.likesCount);
      }
    } catch (e) {
      debugPrint('Reaction error: $e');
      if (mounted) {
        setState(() {
          data.likesCount = oldLikes;
          data.userReaction = oldReaction;
        });
      }
    }
  }

  void _showEntityCommentsSheet(String apiSlug, String entityId) {
    List<Map<String, dynamic>> comments = [];
    bool isLoading = true;
    String? error;
    final commentCtrl = TextEditingController();
    int? replyingToId;
    String? replyingToName;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AdaptiveColors.surface(context, Colors.transparent),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, modalSetState) {
            // Load on first build
            if (isLoading && comments.isEmpty && error == null) {
              ApiClient()
                  .authenticatedGet('/$apiSlug/$entityId/comments?per_page=50')
                  .then((response) {
                    final data = response['data'];
                    List<Map<String, dynamic>> fetched = [];
                    if (data is Map && data['data'] is List) {
                      fetched = List<Map<String, dynamic>>.from(
                        data['data'] as List,
                      );
                    } else if (data is List) {
                      fetched = List<Map<String, dynamic>>.from(data);
                    }
                    modalSetState(() {
                      comments = fetched;
                      isLoading = false;
                    });
                  })
                  .catchError((e) {
                    modalSetState(() {
                      error = e.toString();
                      isLoading = false;
                    });
                  });
            }

            Future<void> submitComment() async {
              final text = commentCtrl.text.trim();
              if (text.isEmpty) return;

              try {
                Map<String, dynamic> response;
                if (replyingToId != null) {
                  response = await ApiClient().authenticatedPost(
                    '/$apiSlug/$entityId/comments/$replyingToId/reply',
                    body: {'body': text},
                  );
                } else {
                  response = await ApiClient().authenticatedPost(
                    '/$apiSlug/$entityId/comments',
                    body: {'body': text},
                  );
                }
                final newComment = response['data'] as Map<String, dynamic>?;
                if (newComment != null) {
                  modalSetState(() {
                    if (replyingToId != null) {
                      final parent = comments.firstWhere(
                        (c) => c['id'] == replyingToId,
                        orElse: () => <String, dynamic>{},
                      );
                      if (parent.isNotEmpty) {
                        final replies = List<Map<String, dynamic>>.from(
                          (parent['replies'] as List?) ?? [],
                        );
                        replies.add(newComment);
                        parent['replies'] = replies;
                        parent['replies_count'] =
                            (parent['replies_count'] as int? ?? 0) + 1;
                      }
                    } else {
                      comments.insert(0, newComment);
                    }
                    replyingToId = null;
                    replyingToName = null;
                  });
                  // Update local comments count in feed
                  setState(() {
                    final data = _getReaction(apiSlug, entityId);
                    data.commentsCount++;
                    ReactionCacheService.saveCommentsCount(
                      apiSlug,
                      entityId,
                      data.commentsCount,
                    );
                  });
                }
                commentCtrl.clear();
                FocusScope.of(ctx).unfocus();

                // Refresh reaction counts from API to ensure accuracy
                await _refreshReactionFromApi(apiSlug, entityId);

                // Award 1 My for posting a comment (silently, no modal)
                try {
                  final mysResponse = await MysEarningService().awardMys(
                    actionType: 'comment',
                    referenceId: newComment?['id']?.toString(),
                  );
                  if (mysResponse['success'] == true) {
                    final newBalance = mysResponse['earning']?['new_balance'];
                    if (newBalance != null) {
                      UserSession().updateMys(newBalance);
                    }
                  }
                } catch (e) {
                  debugPrint("Error awarding My's for comment: $e");
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
                }
              }
            }

            Future<void> toggleCommentReaction(
              Map<String, dynamic> comment,
              String type,
            ) async {
              final commentId = comment['id'];
              try {
                final response = await ApiClient().authenticatedPost(
                  '/comments/$commentId/reactions',
                  body: {'type': type},
                );
                final respData = response['data'] as Map<String, dynamic>?;
                if (respData != null) {
                  modalSetState(() {
                    comment['likes_count'] = respData['likes_count'];
                    comment['user_reaction'] = respData['user_reaction'];
                  });
                }
              } catch (e) {
                debugPrint('Comment reaction error: $e');
              }
            }

            Future<void> editComment(Map<String, dynamic> comment) async {
              final commentId = comment['id'];
              final currentBody = comment['body']?.toString() ?? '';
              final editController = TextEditingController(text: currentBody);

              final newText = await showDialog<String>(
                context: ctx,
                builder: (context) => AlertDialog(
                  title: const Text('Modifier le commentaire'),
                  content: TextField(
                    controller: editController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Votre commentaire...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        'Annuler',
                        style: TextStyle(
                          color: AdaptiveColors.foreground(
                            context,
                            Colors.grey[600],
                          ),
                        ),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () =>
                          Navigator.pop(context, editController.text),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AdaptiveColors.surface(
                          context,
                          const Color(0xFF3AAE5E),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        'Enregistrer',
                        style: TextStyle(
                          color: AdaptiveColors.foreground(
                            context,
                            Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );

              if (newText == null ||
                  newText.trim().isEmpty ||
                  newText == currentBody) {
                return;
              }

              try {
                final response = await ApiClient().authenticatedPut(
                  '/comments/$commentId',
                  body: {'body': newText.trim()},
                );
                final updatedComment =
                    response['data'] as Map<String, dynamic>?;
                if (updatedComment != null) {
                  modalSetState(() {
                    comment['body'] = updatedComment['body'];
                    comment['updated_at'] = updatedComment['updated_at'];
                  });
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Erreur lors de la modification: ${e.toString()}',
                      ),
                      backgroundColor: AdaptiveColors.surface(
                        context,
                        Colors.redAccent,
                      ),
                    ),
                  );
                }
              }
            }

            Future<void> deleteComment(
              Map<String, dynamic> comment,
              bool isReply,
            ) async {
              final commentId = comment['id'];
              final confirmed = await showDialog<bool>(
                context: ctx,
                builder: (context) => AlertDialog(
                  title: const Text('Supprimer le commentaire'),
                  content: const Text(
                    'Êtes-vous sûr de vouloir supprimer ce commentaire ?',
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(
                        'Annuler',
                        style: TextStyle(
                          color: AdaptiveColors.foreground(
                            context,
                            Colors.grey[600],
                          ),
                        ),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AdaptiveColors.surface(
                          context,
                          Colors.redAccent,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        'Supprimer',
                        style: TextStyle(
                          color: AdaptiveColors.foreground(
                            context,
                            Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );

              if (confirmed != true) return;

              try {
                await ApiClient().authenticatedDelete('/comments/$commentId');

                // Update local comments count in feed
                if (!isReply) {
                  setState(() {
                    final data = _getReaction(apiSlug, entityId);
                    if (data.commentsCount > 0) data.commentsCount--;
                  });
                }

                // Refresh reaction counts from API to ensure accuracy
                await _refreshReactionFromApi(apiSlug, entityId);

                modalSetState(() {
                  if (isReply) {
                    final parentId =
                        comment['parent_id'] ?? comment['comment_id'];
                    final parent = comments.firstWhere(
                      (c) => c['id'] == parentId,
                      orElse: () => <String, dynamic>{},
                    );
                    if (parent.isNotEmpty) {
                      final replies = List<Map<String, dynamic>>.from(
                        (parent['replies'] as List?) ?? [],
                      );
                      replies.removeWhere((r) => r['id'] == commentId);
                      parent['replies'] = replies;
                      parent['replies_count'] = replies.length;
                    }
                  } else {
                    comments.removeWhere((c) => c['id'] == commentId);
                  }
                });
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Erreur lors de la suppression: ${e.toString()}',
                      ),
                      backgroundColor: AdaptiveColors.surface(
                        context,
                        Colors.redAccent,
                      ),
                    ),
                  );
                }
              }
            }

            Widget buildCommentItem(
              Map<String, dynamic> comment, {
              bool isReply = false,
            }) {
              final user = comment['user'] as Map<String, dynamic>? ?? {};
              final userId = user['id']?.toString(); // Convertir en String
              final email = user['email']?.toString() ?? '';
              final displayName = (userId != null && userId == _currentUserId)
                  ? 'Vous'
                  : (user['display_name']?.toString() ??
                        user['name']?.toString() ??
                        (user['particulier_profile']
                                as Map<String, dynamic>?)?['pseudo']
                            ?.toString() ??
                        (user['pro_profile']
                                as Map<String, dynamic>?)?['company_name']
                            ?.toString() ??
                        email.split('@').first);
              final body = readableMentions(comment['body']?.toString() ?? '');
              final createdAt = comment['created_at']?.toString();
              final likes = _asInt(comment['likes_count']);
              final userReaction = comment['user_reaction']?.toString();
              final isOwner = userId != null && userId == _currentUserId;
              debugPrint("UserId: $userId");
              debugPrint("_currentUserId: $_currentUserId");
              debugPrint("isOwner: $isOwner");
              final replies =
                  (comment['replies'] as List?)
                      ?.map((r) => Map<String, dynamic>.from(r as Map))
                      .toList() ??
                  [];
              // Get avatar URL from user data - check nested profiles
              final particulierProfile =
                  user['particulier_profile'] as Map<String, dynamic>?;
              final proProfile = user['pro_profile'] as Map<String, dynamic>?;
              final avatarUrl =
                  particulierProfile?['avatar_url']?.toString() ??
                  proProfile?['avatar_url']?.toString() ??
                  proProfile?['logo_url']?.toString() ??
                  user['avatar_url']?.toString();

              return reportableCommentGesture(
                context: context,
                comment: comment,
                currentUserId: _currentUserId,
                child: Padding(
                  padding: EdgeInsets.only(left: isReply ? 32.0 : 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ReklamAvatar(
                            avatarUrl: avatarUrl,
                            displayName: displayName,
                            radius: isReply ? 14 : 18,
                            accountType: user['account_type']?.toString(),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      displayName,
                                      style: TextStyle(
                                        fontSize: isReply ? 12 : 13,
                                        fontWeight: FontWeight.w600,
                                        color: AdaptiveColors.foreground(
                                          context,
                                          const Color(0xFF333333),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _buildTimeAgo(createdAt),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AdaptiveColors.foreground(
                                          context,
                                          Colors.grey[400],
                                        ),
                                      ),
                                    ),
                                    if (isOwner) ...[
                                      const Spacer(),
                                      GestureDetector(
                                        onTapDown: (TapDownDetails details) {
                                          showMenu<String>(
                                            context: context,
                                            position: RelativeRect.fromLTRB(
                                              details.globalPosition.dx,
                                              details.globalPosition.dy,
                                              details.globalPosition.dx,
                                              details.globalPosition.dy,
                                            ),
                                            items: [
                                              const PopupMenuItem(
                                                value: 'edit',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.edit, size: 18),
                                                    SizedBox(width: 8),
                                                    Text('Modifier'),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuItem(
                                                value: 'delete',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons.delete,
                                                      size: 18,
                                                      color:
                                                          AdaptiveColors.foreground(
                                                            context,
                                                            Colors.redAccent,
                                                          ),
                                                    ),
                                                    SizedBox(width: 8),
                                                    Text(
                                                      'Supprimer',
                                                      style: TextStyle(
                                                        color:
                                                            AdaptiveColors.foreground(
                                                              context,
                                                              Colors.redAccent,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ).then((value) {
                                            if (value == 'edit') {
                                              editComment(comment);
                                            } else if (value == 'delete') {
                                              deleteComment(comment, isReply);
                                            }
                                          });
                                        },
                                        child: Icon(
                                          Icons.more_horiz,
                                          size: 18,
                                          color: AdaptiveColors.foreground(
                                            context,
                                            Colors.grey[400],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  body,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AdaptiveColors.foreground(
                                      context,
                                      Color(0xFF4F4F4F),
                                    ),
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    GestureDetector(
                                      onTap: () => toggleCommentReaction(
                                        comment,
                                        'like',
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            userReaction == 'like'
                                                ? Icons.thumb_up_alt
                                                : Icons.thumb_up_alt_outlined,
                                            size: 14,
                                            color: userReaction == 'like'
                                                ? AdaptiveColors.foreground(
                                                    context,
                                                    const Color(0xFF3AAE5E),
                                                  )
                                                : AdaptiveColors.foreground(
                                                    context,
                                                    Colors.grey[400],
                                                  ),
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            '$likes',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: userReaction == 'like'
                                                  ? AdaptiveColors.foreground(
                                                      context,
                                                      const Color(0xFF3AAE5E),
                                                    )
                                                  : AdaptiveColors.foreground(
                                                      context,
                                                      Colors.grey[500],
                                                    ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!isReply) ...[
                                      const SizedBox(width: 14),
                                      GestureDetector(
                                        onTap: () {
                                          modalSetState(() {
                                            replyingToId =
                                                comment['id'] as int?;
                                            replyingToName = displayName;
                                          });
                                          FocusScope.of(
                                            ctx,
                                          ).requestFocus(FocusNode());
                                        },
                                        child: Text(
                                          'Répondre',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AdaptiveColors.foreground(
                                              context,
                                              const Color(0xFF2E9B5B),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      // Nested replies
                      if (!isReply && replies.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ...replies.map(
                          (r) => Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: buildCommentItem(r, isReply: true),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom:
                    MediaQuery.of(ctx).viewInsets.bottom +
                    MediaQuery.of(ctx).padding.bottom,
              ),
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.75,
                ),
                decoration: BoxDecoration(
                  color: AdaptiveColors.surface(context, Colors.white),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(24),
                    topRight: Radius.circular(24),
                  ),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AdaptiveColors.surface(
                          context,
                          Colors.grey[300],
                        ),
                        borderRadius: BorderRadius.circular(50),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Commentaires',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AdaptiveColors.foreground(
                                  context,
                                  Color(0xFF2A2A2A),
                                ),
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(ctx),
                            child: Icon(
                              Icons.close,
                              color: AdaptiveColors.foreground(
                                context,
                                Colors.grey,
                              ),
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: AdaptiveColors.border(context, Colors.grey[200]),
                    ),
                    // Comment list
                    Expanded(
                      child: isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : error != null
                          ? Center(
                              child: Text(
                                'Erreur: $error',
                                style: TextStyle(
                                  color: AdaptiveColors.foreground(
                                    context,
                                    Colors.red,
                                  ),
                                ),
                              ),
                            )
                          : comments.isEmpty
                          ? Center(
                              child: Text(
                                'Aucun commentaire pour le moment.\nSoyez le premier à commenter !',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AdaptiveColors.foreground(
                                    context,
                                    Colors.grey,
                                  ),
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              itemCount: comments.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 16),
                              itemBuilder: (_, i) =>
                                  buildCommentItem(comments[i]),
                            ),
                    ),
                    Divider(
                      height: 1,
                      color: AdaptiveColors.border(context, Colors.grey[200]),
                    ),
                    // Reply indicator
                    if (replyingToId != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        color: AdaptiveColors.surface(
                          context,
                          const Color(0xFFF5F5F5),
                        ),
                        child: Row(
                          children: [
                            Text(
                              'Répondre à $replyingToName',
                              style: TextStyle(
                                fontSize: 12,
                                color: AdaptiveColors.foreground(
                                  context,
                                  Colors.grey,
                                ),
                              ),
                            ),
                            const Spacer(),
                            GestureDetector(
                              onTap: () => modalSetState(() {
                                replyingToId = null;
                                replyingToName = null;
                              }),
                              child: Icon(
                                Icons.close,
                                size: 16,
                                color: AdaptiveColors.foreground(
                                  context,
                                  Colors.grey,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    // Input
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                color: AdaptiveColors.surface(
                                  context,
                                  const Color(0xFFF5F5F5),
                                ),
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: TextField(
                                controller: commentCtrl,
                                decoration: InputDecoration(suffixIcon: MentionPickerButton(controller: commentCtrl),
                                  isCollapsed: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  border: InputBorder.none,
                                  hintText: 'Écrire un commentaire...',
                                  hintStyle: TextStyle(
                                    color: AdaptiveColors.foreground(
                                      context,
                                      Color(0xFF9E9E9E),
                                    ),
                                    fontSize: 14,
                                  ),
                                ),
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => submitComment(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: submitComment,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AdaptiveColors.surface(
                                  context,
                                  Color(0xFF3AAE5E),
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.send,
                                size: 18,
                                color: AdaptiveColors.foreground(
                                  context,
                                  Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildReactionBar(
    String apiSlug,
    String entityId, {
    bool? acceptedMessages,
    Map<String, dynamic>? authorData,
  }) {
    final data = _getReaction(apiSlug, entityId);
    final isLiked = data.userReaction == 'like';
    final isPost = apiSlug == 'posts';
    final isBonPlan = apiSlug == 'bon-plans';

    return Row(
      children: [
        // Like
        GestureDetector(
          onTap: () => _toggleReaction(apiSlug, entityId, 'like'),
          child: Row(
            children: [
              Icon(
                isLiked ? Icons.thumb_up_alt : Icons.thumb_up_alt_outlined,
                size: 18,
                color: isLiked
                    ? AdaptiveColors.foreground(
                        context,
                        const Color(0xFF3AAE5E),
                      )
                    : AdaptiveColors.foreground(context, Colors.grey[500]),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () => showLikersSheet(context, apiSlug, entityId),
                child: Text(
                  data.likesCount.toString(),
                  style: TextStyle(
                    fontSize: 12,
                    color: isLiked
                        ? AdaptiveColors.foreground(
                            context,
                            const Color(0xFF3AAE5E),
                          )
                        : AdaptiveColors.foreground(context, Colors.grey[600]),
                    fontWeight: isLiked ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 18),
        // Comments
        GestureDetector(
          onTap: () => _showEntityCommentsSheet(apiSlug, entityId),
          child: Row(
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 17,
                color: AdaptiveColors.foreground(context, Colors.grey[500]),
              ),
              const SizedBox(width: 4),
              Text(
                data.commentsCount.toString(),
                style: TextStyle(
                  fontSize: 12,
                  color: AdaptiveColors.foreground(context, Colors.grey[600]),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Partager',
          icon: const Icon(Icons.share_outlined, size: 20),
          onPressed: () => ShareService.shareEntity(apiSlug, entityId),
        ),
        // For bon plans: show author avatar and name on the left
        if (isBonPlan && authorData != null) ...[
          const Spacer(),
          GestureDetector(
            onTap: () {
              final userId = authorData['id']?.toString();
              final accountType = authorData['account_type']?.toString();
              if (userId != null && userId.isNotEmpty) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => accountType?.toLowerCase() == 'pro'
                        ? ProPublicViewScreen(userId: userId)
                        : ParticulierPublicViewScreen(userId: userId),
                  ),
                );
              }
            },
            child: _buildAuthorInfo(authorData),
          ),
        ],
      ],
    );
  }

  Widget _buildAuthorInfo(Map<String, dynamic> authorData) {
    // Extract profile data based on account type
    final accountType = authorData['account_type']?.toString();
    final proProfile = authorData['pro_profile'] as Map<String, dynamic>?;
    final particulierProfile =
        authorData['particulier_profile'] as Map<String, dynamic>?;

    // Get the appropriate profile
    final profile = accountType == 'pro' ? proProfile : particulierProfile;

    // Name by account type: company name for pros, pseudo for particuliers.
    // (Particulier profiles carry an employment `company_name` that must NOT be
    // used as their display name.)
    final String name = accountType == 'pro'
        ? (proProfile?['company_name']?.toString().trim().isNotEmpty == true
              ? proProfile!['company_name'].toString()
              : '${proProfile?['first_name']?.toString() ?? ''} ${proProfile?['last_name']?.toString() ?? ''}'
                    .trim())
        : (particulierProfile?['pseudo']?.toString() ?? '');

    // Extract avatar from profile or fallback to direct fields
    final avatarUrl =
        profile?['avatar_url']?.toString() ?? profile?['avatar']?.toString();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AdaptiveColors.surface(context, Colors.grey[300]),
            image:
                avatarUrl != null &&
                    avatarUrl.isNotEmpty &&
                    (avatarUrl.startsWith("https") ||
                        avatarUrl.startsWith("http"))
                ? DecorationImage(
                    image: NetworkImage(avatarUrl),
                    fit: BoxFit.cover,
                  )
                : (avatarUrl != null && avatarUrl.isNotEmpty
                      ? DecorationImage(
                          image: NetworkImage(
                            "${ApiConfig.baseUrl.replaceAll("/api", "")}/storage/$avatarUrl",
                          ),
                          fit: BoxFit.cover,
                        )
                      : null),
          ),
          child: avatarUrl == null || avatarUrl.isEmpty
              ? Icon(
                  Icons.person,
                  size: 16,
                  color: AdaptiveColors.foreground(context, Colors.grey[600]),
                )
              : null,
        ),
        const SizedBox(width: 8),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name.isNotEmpty ? name : 'Utilisateur',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AdaptiveColors.foreground(context, Colors.grey[800]),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (accountType == 'pro')
              Container(
                margin: const EdgeInsets.only(top: 2),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: AdaptiveColors.surface(
                    context,
                    const Color(0xFF3AAE5E),
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'PRO',
                  style: TextStyle(
                    fontSize: 7,
                    fontWeight: FontWeight.bold,
                    color: AdaptiveColors.foreground(context, Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // Expandable description widget with "voir plus" functionality
  Widget _ExpandableDescription({required String text}) {
    return _ExpandableDescriptionStateful(text: text);
  }
}

class _ExpandableDescriptionStateful extends StatefulWidget {
  final String text;

  const _ExpandableDescriptionStateful({required this.text});

  @override
  State<_ExpandableDescriptionStateful> createState() =>
      _ExpandableDescriptionStatefulState();
}

class _ExpandableDescriptionStatefulState
    extends State<_ExpandableDescriptionStateful> {
  bool isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final text = widget.text;

    return GestureDetector(
      onTap: () {
        setState(() {
          isExpanded = !isExpanded;
        });
      },
      child: AnimatedCrossFade(
        firstChild: RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: text.length > 100
                    ? '${text.substring(0, 100)}... '
                    : text,
                style: TextStyle(
                  fontSize: 14,
                  color: AdaptiveColors.foreground(context, Color(0xFF666666)),
                  height: 1.4,
                ),
              ),
              if (text.length > 100)
                TextSpan(
                  text: 'voir plus',
                  style: TextStyle(
                    fontSize: 14,
                    color: AdaptiveColors.foreground(
                      context,
                      Color(0xFF3AAE5E),
                    ),
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        secondChild: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            color: AdaptiveColors.foreground(context, Color(0xFF666666)),
            height: 1.4,
          ),
        ),
        crossFadeState: isExpanded
            ? CrossFadeState.showSecond
            : CrossFadeState.showFirst,
        duration: const Duration(milliseconds: 200),
      ),
    );
  }
}
