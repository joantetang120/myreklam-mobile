import 'package:myreklam/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:myreklam/widgets/premium_seal.dart';
import 'package:myreklam/services/profile_service.dart';
import 'package:myreklam/screens/profile_particulier/particulier_public_view_screen.dart';
import 'package:myreklam/screens/profile_pro/pro_publicView_Screen.dart';
import 'package:myreklam/config/api_config.dart';
import 'package:myreklam/widgets/reklam_avatar.dart';

class SuggestedUsersScreen extends StatefulWidget {
  const SuggestedUsersScreen({super.key});

  @override
  State<SuggestedUsersScreen> createState() => _SuggestedUsersScreenState();
}

class _SuggestedUsersScreenState extends State<SuggestedUsersScreen> {
  final ProfileService _profileService = ProfileService();
  final TextEditingController _searchController = TextEditingController();
  List<dynamic> _users = [];
  bool _isLoading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    try {
      final users = await _profileService.getSuggestions(query: _query);
      if (mounted) {
        setState(() {
          // Hide users who haven't defined their display identity
          // (pseudo for particuliers, company name for pros).
          _users = users.where(_hasUsableName).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur: ${e.toString()}')));
      }
    }
  }

  void _onSearch(String value) {
    setState(() {
      _query = value;
    });
    _loadUsers();
  }

  Future<void> _toggleFollow(int index) async {
    final user = _users[index];
    try {
      await _profileService.followUser(user['id'].toString());
      if (mounted) {
        setState(() {
          _users.removeAt(index);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Vous suivez maintenant ${user['particulier_profile']?['pseudo'] ?? user['pro_profile']?['company_name'] ?? 'cet utilisateur'}',
            ),
            backgroundColor: AdaptiveColors.surface(
              context,
              const Color(0xFF3AAE5E),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur: ${e.toString()}')));
      }
    }
  }

  /// Whether a suggested user has a usable display name — pseudo for
  /// particuliers, company name for pros. Incomplete profiles are hidden.
  bool _hasUsableName(dynamic user) {
    final isPro = user['account_type'] == 'pro';
    final profile = isPro ? user['pro_profile'] : user['particulier_profile'];
    final name = isPro ? (profile?['company_name']) : (profile?['pseudo']);
    return name != null && name.toString().trim().isNotEmpty;
  }

  String? _buildStorageUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http')) return url;
    final serverBase = ApiConfig.baseUrl.replaceAll('/api', '');
    return '$serverBase/storage/$url';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdaptiveColors.surface(context, Colors.white),
      appBar: AppBar(
        title: Text(
          'Profils suggérés',
          style: TextStyle(
            color: AdaptiveColors.foreground(context, Colors.black),
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AdaptiveColors.surface(context, Colors.white),
        elevation: 0,
        iconTheme: IconThemeData(
          color: AdaptiveColors.foreground(context, Colors.black),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearch,
              decoration: InputDecoration(
                hintText: 'Rechercher un utilisateur...',
                prefixIcon: Icon(
                  Icons.search,
                  color: AdaptiveColors.foreground(context, Colors.grey),
                ),
                filled: true,
                fillColor: AdaptiveColors.surface(
                  context,
                  const Color(0xFFF5F5F5),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          Expanded(
            child: _isLoading && _users.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _users.isEmpty
                ? const Center(child: Text('Aucun utilisateur trouvé'))
                : GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.75,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                    itemCount: _users.length,
                    itemBuilder: (context, index) {
                      final user = _users[index];
                      final isPro = user['account_type'] == 'pro';
                      final profile = isPro
                          ? user['pro_profile']
                          : user['particulier_profile'];
                      final name = isPro
                          ? (profile?['company_name'] ?? 'Pro')
                          : (profile?['pseudo'] ?? 'Utilisateur');
                      final avatar =
                          profile?['avatar_url'] ?? profile?['logo_url'];
                      final avatarUrl =
                          _buildStorageUrl(avatar) ??
                          'assets/images/dashboard_particulier/Ellipse 10.png';

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AdaptiveColors.surface(
                            context,
                            const Color(0xFFFAFAFA),
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AdaptiveColors.border(
                              context,
                              Colors.grey,
                            ).withValues(alpha: 0.1),
                          ),
                        ),
                        child: Column(
                          children: [
                            GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => isPro
                                        ? ProPublicViewScreen(
                                            userId: user['id'].toString(),
                                          )
                                        : ParticulierPublicViewScreen(
                                            userId: user['id'].toString(),
                                          ),
                                  ),
                                ).then((_) => _loadUsers());
                              },
                              child: Column(
                                children: [
                                  ReklamAvatar(
                                    avatarUrl: avatarUrl,
                                    displayName: name,
                                    radius: 26,
                                    accountType: isPro ? 'pro' : 'particulier',
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Flexible(child: Text(
                                        name,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                      )),
                                      if (isPro && user['is_premium'] == true) ...[
                                        const SizedBox(width: 6),
                                        const PremiumSeal(size: 18),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    isPro ? 'Pro' : 'Particulier',
                                    style: TextStyle(
                                      color: AdaptiveColors.foreground(
                                        context,
                                        Colors.grey,
                                      ),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: () => _toggleFollow(index),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: AdaptiveColors.border(
                                      context,
                                      Color(0xFF3AAE5E),
                                    ),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: Text(
                                  'Suivre',
                                  style: TextStyle(
                                    color: AdaptiveColors.foreground(
                                      context,
                                      Color(0xFF3AAE5E),
                                    ),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
