import 'package:myreklam/theme/app_theme.dart';
import 'package:myreklam/widgets/publication_quota_notice.dart';
import 'package:flutter/material.dart';
import 'package:myreklam/models/delegation.dart';
import 'package:myreklam/services/delegation_manager.dart';
import 'package:myreklam/services/subscription_service.dart';
import 'package:myreklam/screens/creer_demande_screen.dart';
import 'package:myreklam/screens/creer_evenement_screen.dart';
import 'package:myreklam/screens/creer_formation_screen.dart';
import 'package:myreklam/screens/creer_offre_emploi_screen.dart';
import 'package:myreklam/screens/notifications_screen.dart';
import 'package:myreklam/widgets/publish_option_card.dart';
import 'package:myreklam/screens/particulier_main_screen.dart';
import 'package:myreklam/screens/creer_bon_plan_screen.dart';
import 'package:myreklam/utils/user_session.dart';
import 'package:myreklam/utils/guest_access.dart';
import 'package:myreklam/utils/subscription_helper.dart';
import 'package:myreklam/screens/profile_pro/pro_reward_screen.dart';

class PublishOptionsScreen extends StatefulWidget {
  const PublishOptionsScreen({super.key});

  @override
  State<PublishOptionsScreen> createState() => _PublishOptionsScreenState();
}

class _PublishOptionsScreenState extends State<PublishOptionsScreen> {
  final UserSession _userSession = UserSession();

  bool _checkingAccess = false;
  int _quotaRevision = 0;

  Future<void> _navigateIfAllowed(BuildContext context, Widget screen) async {
    if (_checkingAccess) return;
    _checkingAccess = true;
    try {
      if (_userSession.isPro) {
        final quotas = await SubscriptionService().getPublicationQuotas();
        if (!context.mounted) return;
        final remaining = quotas?['categories']?['announcement']?['remaining'];
        final denied = quotas == null
            ? !SubscriptionHelper.canAccessFeature(ProFeature.postAnnouncement)
            : quotas['limited'] == true && remaining == 0;
        if (denied) {
          setState(() => _quotaRevision++);
          SubscriptionHelper.showPremiumRequiredDialog(
            context,
            featureName: quotas == null ? "Publication d’annonces" : "Une annonce supplémentaire ce mois-ci",
          );
          return;
        }
      }
      await Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
      if (mounted) setState(() => _quotaRevision++);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Impossible de vérifier vos droits de publication. Réessayez dans un instant.'),
        ));
      }
    } finally {
      _checkingAccess = false;
    }
  }

  Widget _buildNotifBubble(BuildContext context) {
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
    return Scaffold(
      backgroundColor: AdaptiveColors.surface(context, const Color(0xFFF9F9FB)),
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
                        padding: const EdgeInsets.only(left: 16, right: 16),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Image.asset(
                              "assets/images/LOGO VERT.png",
                              width: 130,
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
                                  onTap: () {
                                    Navigator.pushReplacement(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            const ParticulierMainScreen(
                                              initialIndex: 0,
                                            ),
                                      ),
                                    );
                                  },
                                  child: Icon(
                                    Icons.arrow_back,
                                    color: AdaptiveColors.foreground(
                                      context,
                                      Colors.white,
                                    ),
                                    size: 22,
                                  ),
                                ),
                                _buildNotifBubble(context),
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
                child: _buildNotifBubble(context),
              ),
            ],
          ),

          SliverToBoxAdapter(
            child: Column(
              children: [
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Que Souhaitez vous publier ?',
                    style: TextStyle(
                      color: AdaptiveColors.foreground(
                        context,
                        Color(0xFF616161),
                      ),
                      fontSize: 20,
                      fontFamily: 'Manjari',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (DelegationManager.instance.can(DelegationPermission.announcements))
                  PublicationQuotaNotice('announcement', key: ValueKey(_quotaRevision)),
                if (!DelegationManager.instance.can(
                  DelegationPermission.announcements,
                ))
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      "Vous n'avez pas l'autorisation de publier des annonces sur ce compte.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AdaptiveColors.foreground(context, Colors.grey),
                        fontSize: 14,
                      ),
                    ),
                  ),
                if (DelegationManager.instance.can(
                  DelegationPermission.announcements,
                ))
                  PublishOptionCard(
                    backgroundColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFFFF3E0),
                    ),
                    borderColor: AdaptiveColors.border(
                      context,
                      const Color(0xFFFF9800),
                    ),
                    titleColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFFF9800),
                    ),
                    title: 'Publier un bon plan',
                    description:
                        'Partagez les meilleures offres, promotions et bons plans avec la communauté.',
                    icon: Icons.card_giftcard_outlined,
                    iconColor: AdaptiveColors.foreground(
                      context,
                      const Color(0xFFFF9800),
                    ),
                    onTap: () =>
                        _navigateIfAllowed(context, const CreerBonPlanScreen()),
                  ),
                // Show Offre d'emploi and Formation only for professionals
                if (_userSession.isPro &&
                    DelegationManager.instance.can(
                      DelegationPermission.announcements,
                    )) ...[
                  PublishOptionCard(
                    backgroundColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFE0F7FA),
                    ),
                    borderColor: AdaptiveColors.border(
                      context,
                      Colors.lightBlueAccent,
                    ),
                    titleColor: AdaptiveColors.surface(
                      context,
                      Colors.lightBlueAccent,
                    ),
                    title: "Publier une offre d'emploi",
                    description:
                        'Déposez vos offres de recrutement ou trouvez des opportunités professionnelles.',
                    icon: Icons.work_outline,
                    iconColor: AdaptiveColors.foreground(
                      context,
                      Colors.lightBlueAccent,
                    ),
                    onTap: () => _navigateIfAllowed(
                      context,
                      const CreerOffreEmploiScreen(),
                    ),
                  ),
                  PublishOptionCard(
                    backgroundColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFE6F7EF),
                    ),
                    borderColor: AdaptiveColors.border(
                      context,
                      const Color(0xFF3AAE5E),
                    ),
                    titleColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFF3AAE5E),
                    ),
                    title: 'Publier une Formation',
                    description:
                        'Proposez vos formations et partagez vos connaissances avec les membres.',
                    icon: Icons.school_outlined,
                    iconColor: AdaptiveColors.foreground(
                      context,
                      const Color(0xFF3AAE5E),
                    ),
                    onTap: () => _navigateIfAllowed(
                      context,
                      const CreerFormationScreen(),
                    ),
                  ),
                ],
                if (DelegationManager.instance.can(
                  DelegationPermission.announcements,
                ))
                  PublishOptionCard(
                    backgroundColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFE0F2F1),
                    ),
                    borderColor: AdaptiveColors.border(
                      context,
                      const Color(0xFF00897B),
                    ),
                    titleColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFF00897B),
                    ),
                    title: 'Publier un Évènement',
                    description:
                        'Organisez et annoncez vos événements, rencontres et activités.',
                    icon: Icons.event_outlined,
                    iconColor: AdaptiveColors.foreground(
                      context,
                      const Color(0xFF00897B),
                    ),
                    onTap: () => _navigateIfAllowed(
                      context,
                      const CreerEvenementScreen(),
                    ),
                  ),
                if (DelegationManager.instance.can(
                  DelegationPermission.announcements,
                ))
                  PublishOptionCard(
                    backgroundColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFFFF9C4),
                    ),
                    borderColor: AdaptiveColors.border(
                      context,
                      const Color(0xFFFFA000),
                    ),
                    titleColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFFFA000),
                    ),
                    title: 'Publier une Demande',
                    description:
                        'Exprimez vos besoins et recevez des réponses de la communauté.',
                    icon: Icons.chat_bubble_outline,
                    iconColor: AdaptiveColors.foreground(
                      context,
                      const Color(0xFFFFA000),
                    ),
                    onTap: () =>
                        _navigateIfAllowed(context, CreerDemandeScreen()),
                  ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
