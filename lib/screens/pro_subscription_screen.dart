import 'package:myreklam/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:myreklam/models/delegation.dart';
import 'package:myreklam/services/delegation_manager.dart';
import 'package:myreklam/screens/particulier_main_screen.dart';
import 'package:myreklam/services/api_client.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:myreklam/services/subscription_service.dart';

class ProSubscriptionScreen extends StatelessWidget {
  /// When true (e.g. right after creating a pro account), the user MUST pick a
  /// plan (free or premium) — back navigation is disabled.
  final bool forceChoice;

  const ProSubscriptionScreen({super.key, this.forceChoice = false});

  /// Back that never lands on a black screen: pop if there's something
  /// underneath, otherwise fall back to the main screen. This screen is often
  /// reached via `pushAndRemoveUntil` (empty stack below), so a plain
  /// `Navigator.pop` would pop the only route and leave a black screen.
  void _safeBack(BuildContext context) {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const ParticulierMainScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (forceChoice) return; // must pick a plan — block back
        _safeBack(context);
      },
      child: Scaffold(
        backgroundColor: AdaptiveColors.surface(context, Colors.white),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: forceChoice
              ? null
              : IconButton(
                  icon: Icon(
                    Icons.arrow_back,
                    color: AdaptiveColors.foreground(context, Colors.grey),
                  ),
                  onPressed: () => _safeBack(context),
                ),
          elevation: 0,
          backgroundColor: AdaptiveColors.surface(context, Colors.white),
          title: Text(
            'Choisissez votre abonnement',
            style: TextStyle(
              color: AdaptiveColors.foreground(context, Colors.black),
              fontSize: 20,
              fontWeight: FontWeight.bold,
              fontFamily: 'Manjari',
            ),
          ),
          centerTitle: true,
        ),
        body: Column(
          children: [
            SizedBox(height: 14),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Développez votre activité avec Myreklam : choisissez l\'offre qui correspond à vos ambitions.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AdaptiveColors.foreground(context, Color(0xFF8D8D8D)),
                ),
              ),
            ),
            SizedBox(height: 18),
            Expanded(child: _PremiumPlan()),
          ],
        ),
      ),
    );
  }
}

class _PremiumPlan extends StatefulWidget {
  const _PremiumPlan();

  @override
  State<_PremiumPlan> createState() => _PremiumPlanState();
}

enum _BillingCycle { monthly, annual }

class _PremiumPlanState extends State<_PremiumPlan> with WidgetsBindingObserver {
  _BillingCycle _cycle = _BillingCycle.annual;
  bool _isProcessingPayment = false;
  bool _confirming = false;
  String? _sessionId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _confirmReturn();
  }

  Future<void> _confirmReturn() async {
    final id = _sessionId;
    if (id == null || _confirming) return;
    _confirming = true;
    try {
      final result = await ApiClient().authenticatedPost(
        '/payments/checkout-session/confirm', body: {'session_id': id},
      );
      if (result['success'] != true) return;
      await SubscriptionService().getCurrentSubscription();
      if (!mounted) return;
      _sessionId = null;
      Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const ParticulierMainScreen()), (_) => false);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Le paiement n’est pas encore confirmé. Vous pouvez reprendre le paiement.'),
      ));
    } finally {
      _confirming = false;
    }
  }

  bool _ensureCanManageSubscription() {
    if (DelegationManager.instance.can(
      DelegationPermission.manageSubscription,
    )) {
      return true;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          "Vous n'avez pas l'autorisation de gérer l'abonnement de ce compte.",
        ),
      ),
    );
    return false;
  }

  Future<void> _processStripePayment() async {
    if (_isProcessingPayment || _confirming || !_ensureCanManageSubscription()) return;
    setState(() => _isProcessingPayment = true);
    try {
      final session = await ApiClient().authenticatedPost(
        '/payments/checkout-session',
        body: {'billing_cycle': _cycle == _BillingCycle.monthly ? 'monthly' : 'annual'},
      );
      final url = Uri.tryParse(session['url']?.toString() ?? '');
      final id = session['session_id'];
      if (url == null || url.scheme != 'https' || url.host != 'checkout.stripe.com' || id is! String || id.isEmpty) {
        throw const FormatException('Session Stripe invalide');
      }
      _sessionId = id;
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw StateError('Ouverture de Stripe impossible');
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Impossible d’ouvrir le paiement Stripe. Réessayez dans un instant.'),
      ));
    } finally {
      if (mounted) setState(() => _isProcessingPayment = false);
    }
  }

  static final Map<_BillingCycle, _PremiumPricing> _pricing = {
    _BillingCycle.monthly: const _PremiumPricing(
      price: '6,90 € HT',
      cadence: '/mois',
      subLabel: '8,28 € TTC par mois (TVA de 20 %)',
      savingsLabel: null,
    ),
    _BillingCycle.annual: const _PremiumPricing(
      price: '59,90 € HT',
      cadence: '/an',
      subLabel: '71,88 € TTC par an (TVA de 20 %)',
      savingsLabel: 'Économisez 22,90 € HT',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final pricing = _pricing[_cycle]!;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: AdaptiveColors.surface(context, Colors.white),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: AdaptiveColors.border(context, const Color(0xFFE2F3EA)),
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2E9B5B).withValues(alpha: 0.12),
                  blurRadius: 30,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _PremiumPlanHeader(),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(30, 36, 30, 32),
                    decoration: BoxDecoration(
                      color: AdaptiveColors.surface(context, Colors.white),
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(0),
                        topRight: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _BillingToggle(
                          activeCycle: _cycle,
                          onChanged: (cycle) => setState(() => _cycle = cycle),
                        ),
                        const SizedBox(height: 28),
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    pricing.price,
                                    style: TextStyle(
                                      fontSize: 40,
                                      fontWeight: FontWeight.bold,
                                      color: AdaptiveColors.foreground(
                                        context,
                                        Color(0xFF2E9B5B),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Text(
                                      pricing.cadence,
                                      style: TextStyle(
                                        color: AdaptiveColors.foreground(
                                          context,
                                          Color(0xFF6D7278),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                pricing.subLabel,
                                style: TextStyle(
                                  color: AdaptiveColors.foreground(
                                    context,
                                    Color(0xFF6D7278),
                                  ),
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (pricing.savingsLabel != null) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AdaptiveColors.surface(
                                      context,
                                      const Color(0xFFE0F7EA),
                                    ),
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                  child: Text(
                                    pricing.savingsLabel!,
                                    style: TextStyle(
                                      color: AdaptiveColors.foreground(
                                        context,
                                        Color(0xFF2E9B5B),
                                      ),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        const _CenteredPremiumIntro(),
                        const SizedBox(height: 24),
                        _buildFeatureGroup(
                          context,
                          title: 'TROUVER',
                          items: const [
                            FeatureItem(
                              'Consulter les annonces (illimité)',
                              FeatureStatus.available,
                            ),
                            FeatureItem(
                              'Commenter et réagir aux annonces (illimité)',
                              FeatureStatus.available,
                            ),
                            FeatureItem(
                              'Obtenir un numéro ou email de contact',
                              FeatureStatus.available,
                            ),
                            FeatureItem(
                              'Voir les documents partagés',
                              FeatureStatus.available,
                            ),
                            FeatureItem(
                              'Télécharger les programmes de formations',
                              FeatureStatus.available,
                            ),
                          ],
                          headerColor: AdaptiveColors.surface(
                            context,
                            const Color(0xFF2E9B5B),
                          ),
                        ),
                        _buildFeatureGroup(
                          context,
                          title: 'PROMOUVOIR',
                          items: const [
                            FeatureItem(
                              'Poster une annonce (illimité)',
                              FeatureStatus.available,
                            ),
                            FeatureItem(
                              'Partager mes coordonnées sur mes annonces',
                              FeatureStatus.available,
                            ),
                          ],
                          headerColor: AdaptiveColors.surface(
                            context,
                            const Color(0xFF2E9B5B),
                          ),
                        ),
                        _buildFeatureGroup(
                          context,
                          title: 'COMMUNIQUER',
                          items: const [
                            FeatureItem(
                              'Accès à la messagerie',
                              FeatureStatus.available,
                            ),
                            FeatureItem(
                              'Convertir mes My\'s en récompense',
                              FeatureStatus.available,
                            ),
                          ],
                          headerColor: AdaptiveColors.surface(
                            context,
                            const Color(0xFF2E9B5B),
                          ),
                        ),
                        _buildFeatureGroup(
                          context,
                          title: 'DIFFUSER',
                          items: const [
                            FeatureItem(
                              'Profil (Premium)',
                              FeatureStatus.available,
                            ),
                            FeatureItem(
                              'Badge Premium sur le profil',
                              FeatureStatus.available,
                            ),
                            FeatureItem(
                              'Répondre aux avis',
                              FeatureStatus.available,
                            ),
                          ],
                          headerColor: AdaptiveColors.surface(
                            context,
                            const Color(0xFF2E9B5B),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _GradientButton(
                          label: 'Continuer en Premium',
                          gradient: LinearGradient(
                            colors: [
                              AdaptiveColors.surface(
                                context,
                                Color(0xFF04BC7B),
                              ),
                              AdaptiveColors.surface(
                                context,
                                Color(0xFF03CD85),
                              ),
                            ],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          onTap: _processStripePayment,
                        ),
                        const SizedBox(height: 10),
                        // Free plan option (limited features).
                        Center(
                          child: TextButton(
                            onPressed: _isProcessingPayment
                                ? null
                                : _continueFree,
                            child: Text(
                              'Continuer avec la version gratuite',
                              style: TextStyle(
                                color: AdaptiveColors.foreground(
                                  context,
                                  Color(0xFF616161),
                                ),
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),
                        Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              "Gratuit : consultez les annonces. Publier et commenter sont possibles 30 jours, puis réservés au Premium. Messagerie, contacts et documents restent Premium.",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AdaptiveColors.foreground(
                                  context,
                                  Color(0xFF9E9E9E),
                                ),
                                height: 1.4,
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
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Future<void> _continueFree() async {
    if (!_ensureCanManageSubscription()) return;
    if (_isProcessingPayment) return;

    setState(() => _isProcessingPayment = true);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      await SubscriptionService().subscribe(plan: 'free');
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Version gratuite activée.'),
            backgroundColor: AdaptiveColors.surface(context, Color(0xFF3AAE5E)),
          ),
        );
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const ParticulierMainScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AdaptiveColors.surface(context, Colors.red),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessingPayment = false);
    }
  }
}

class _PremiumPricing {
  const _PremiumPricing({
    required this.price,
    required this.cadence,
    required this.subLabel,
    this.savingsLabel,
  });

  final String price;
  final String cadence;
  final String subLabel;
  final String? savingsLabel;
}

class _BillingToggle extends StatelessWidget {
  const _BillingToggle({required this.activeCycle, required this.onChanged});

  final _BillingCycle activeCycle;
  final ValueChanged<_BillingCycle> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AdaptiveColors.surface(context, const Color(0xFFEAF7F0)),
        borderRadius: BorderRadius.circular(32),
      ),
      child: Row(
        children: [
          _buildOption(
            context,
            label: 'Mensuel',
            isActive: activeCycle == _BillingCycle.monthly,
            onTap: () => onChanged(_BillingCycle.monthly),
          ),
          const SizedBox(width: 8),
          _buildOption(
            context,
            label: 'Annuel',
            isActive: activeCycle == _BillingCycle.annual,
            onTap: () => onChanged(_BillingCycle.annual),
          ),
        ],
      ),
    );
  }

  Expanded _buildOption(
    BuildContext context, {
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isActive
                ? AdaptiveColors.surface(context, Colors.white)
                : AdaptiveColors.surface(context, Colors.transparent),
            borderRadius: BorderRadius.circular(26),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: isActive
                    ? AdaptiveColors.foreground(
                        context,
                        const Color(0xFF2E9B5B),
                      )
                    : AdaptiveColors.foreground(
                        context,
                        const Color(0xFF6D7278),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CenteredPremiumIntro extends StatelessWidget {
  const _CenteredPremiumIntro();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'Choisissez une formule et un moyen de paiement pour activer Premium.',
          style: TextStyle(
            color: AdaptiveColors.foreground(context, Color(0xFF6D7278)),
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        const _PremiumHighlights(),
      ],
    );
  }
}

class _PremiumHighlights extends StatelessWidget {
  const _PremiumHighlights();

  static const List<_HighlightItem> _items = [
    _HighlightItem(Icons.visibility_outlined, 'Visibilité maximale'),
    _HighlightItem(Icons.trending_up_outlined, 'Croissance accélérée'),
    _HighlightItem(Icons.headset_mic_outlined, 'Support dédié'),
    _HighlightItem(Icons.workspace_premium_outlined, 'Badge Premium'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: AdaptiveColors.surface(context, const Color(0xFFE9F9F0)),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: AdaptiveColors.border(context, const Color(0xFFB8E4CF)),
        ),
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _items.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 16,
          mainAxisSpacing: 20,
          childAspectRatio: 2.8,
        ),
        itemBuilder: (context, index) => _HighlightTile(item: _items[index]),
      ),
    );
  }
}

class _HighlightItem {
  const _HighlightItem(this.icon, this.label);

  final IconData icon;
  final String label;
}

class _HighlightTile extends StatelessWidget {
  const _HighlightTile({required this.item});

  final _HighlightItem item;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          height: 40,
          width: 40,
          decoration: BoxDecoration(
            color: AdaptiveColors.surface(context, const Color(0xFFDFF5E8)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AdaptiveColors.border(
                context,
                const Color(0xFF2E9B5B),
              ).withValues(alpha: 0.25),
            ),
          ),
          child: Icon(
            item.icon,
            color: AdaptiveColors.foreground(context, const Color(0xFF24A05B)),
            size: 16,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            item.label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w400,
              color: AdaptiveColors.foreground(context, Color(0xFF1F4830)),
            ),
          ),
        ),
      ],
    );
  }
}

class _GradientButton extends StatelessWidget {
  const _GradientButton({
    required this.label,
    required this.gradient,
    required this.onTap,
  });

  final String label;
  final LinearGradient gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: AdaptiveColors.surface(context, Colors.transparent),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: gradient.colors.last.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: AdaptiveColors.foreground(context, Colors.white),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PremiumPlanHeader extends StatelessWidget {
  const _PremiumPlanHeader();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(20),
        topRight: Radius.circular(20),
      ),
      child: Container(
        height: 170,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AdaptiveColors.surface(context, Color(0xFF04BC7B)),
              AdaptiveColors.surface(context, Color(0xFF03CD85)),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -40,
              top: -20,
              child: SizedBox(
                width: 200,
                height: 200,
                child: CustomPaint(painter: _SwirlPainter(opacity: 0.18)),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AdaptiveColors.surface(
                      context,
                      Colors.white,
                    ).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/images/solar_star-fall-line-duotone.png',
                        width: 18,
                        height: 18,
                        color: AdaptiveColors.surface(context, Colors.white),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Recommandée pour les pros',
                        style: TextStyle(
                          color: AdaptiveColors.foreground(
                            context,
                            Colors.white,
                          ),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '| Version PREMIUM',
                  style: TextStyle(
                    color: AdaptiveColors.foreground(context, Colors.white),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Maximisez votre visibilité et développez votre activité sans limites.',
                  style: TextStyle(
                    color: AdaptiveColors.foreground(context, Colors.white),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SwirlPainter extends CustomPainter {
  _SwirlPainter({this.opacity = 0.3});

  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: opacity);

    final center = Offset(size.width / 2, size.height / 2);
    double radius = size.width * 0.15;
    for (int i = 0; i < 4; i++) {
      canvas.drawCircle(center, radius, paint);
      radius += 22;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class FeatureItem {
  const FeatureItem(this.label, this.status, {this.strike = false});

  final String label;
  final FeatureStatus status;
  final bool strike;
}

enum FeatureStatus { available, warning, unavailable }

Widget _buildFeatureGroup(
  BuildContext context, {
  required String title,
  required List<FeatureItem> items,
  required Color headerColor,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AdaptiveColors.surface(context, Color(0xFF04BC7B)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            title,
            style: TextStyle(
              color: AdaptiveColors.foreground(context, Colors.white),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 10),
        ...items.map((value) => _buildFeatureLine(context, value)),
      ],
    ),
  );
}

Widget _buildFeatureLine(BuildContext context, FeatureItem item) {
  late final IconData icon;
  late final Color iconColor;
  late final Color backgroundColor;

  switch (item.status) {
    case FeatureStatus.available:
      icon = Icons.check_rounded;
      iconColor = AdaptiveColors.foreground(context, Colors.white);
      backgroundColor = AdaptiveColors.surface(
        context,
        const Color(0xFFFFC433),
      );
      break;
    case FeatureStatus.warning:
      icon = Icons.warning_amber_rounded;
      iconColor = AdaptiveColors.foreground(context, const Color(0xFFB97B00));
      backgroundColor = AdaptiveColors.surface(
        context,
        const Color(0xFFFFF0D9),
      );
      break;
    case FeatureStatus.unavailable:
      icon = Icons.close;
      iconColor = AdaptiveColors.foreground(context, const Color(0xFFD32F2F));
      backgroundColor = AdaptiveColors.surface(
        context,
        const Color(0xFFFDE5E5),
      );
      break;
  }

  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 22,
          width: 22,
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 12),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            item.label,
            style: TextStyle(
              fontSize: 12,
              color: AdaptiveColors.foreground(
                context,
                const Color(0xFF4A4A4A),
              ),
              decoration: item.strike
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
            ),
          ),
        ),
      ],
    ),
  );
}
