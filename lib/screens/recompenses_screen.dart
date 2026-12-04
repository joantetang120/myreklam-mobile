import 'package:url_launcher/url_launcher.dart';
import 'package:myreklam/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:myreklam/constants/reward_action_labels.dart';
import 'package:myreklam/widgets/app_layout.dart';
import 'package:myreklam/screens/particulier_main_screen.dart';
import 'package:myreklam/screens/mys_history_screen.dart';
import 'package:myreklam/services/mys_earning_service.dart';
import 'package:myreklam/utils/subscription_helper.dart';
import 'package:myreklam/utils/user_session.dart';
import 'package:myreklam/services/api_client.dart';
import 'package:intl/intl.dart';

class RecompensesScreen extends StatefulWidget {
  const RecompensesScreen({super.key});

  @override
  State<RecompensesScreen> createState() => _RecompensesScreenState();
}

class _RecompensesScreenState extends State<RecompensesScreen> {
  // Historique state
  List<Map<String, dynamic>> _earnings = [];
  bool _isLoadingEarnings = true;
  bool _isConverting = false;
  double _currentMys = 0;
  Map<String, dynamic>? _ambassadorStatus;

  // Level thresholds
  static const int silverMin = 0;
  static const int silverMax = 50;
  static const int goldMin = 51;
  static const int goldMax = 200;
  static const int platinumMin = 201;

  // Calculate current level based on My's count
  Map<String, dynamic> _calculateLevel(double mys) {
    String level;
    Color color;
    int currentMin;
    int currentMax;
    int nextLevelMin;
    String nextLevel;

    final serverStatus = _ambassadorStatus;
    final serverLevel = serverStatus?['level'];
    if (serverLevel == 'Silver' || (serverLevel == null && mys < goldMin)) {
      level = 'Silver';
      color = AdaptiveColors.foreground(context, Colors.grey[400]!);
      currentMin = silverMin;
      currentMax = silverMax;
      nextLevelMin = goldMin;
      nextLevel = 'Gold';
    } else if (serverLevel == 'Gold' ||
        (serverLevel == null && mys < platinumMin)) {
      level = 'Gold';
      color = AdaptiveColors.foreground(context, const Color(0xFFFF9800));
      currentMin = goldMin;
      currentMax = goldMax;
      nextLevelMin = platinumMin;
      nextLevel = 'Platinum';
    } else {
      level = 'Platinum';
      color = AdaptiveColors.foreground(context, const Color(0xFF4DB6AC));
      currentMin = platinumMin;
      currentMax = platinumMin + 300; // Arbitrary max for display
      nextLevelMin = currentMax;
      nextLevel = 'Max';
    }

    // Calculate progress within current level
    double progress;
    double remaining;
    if (level == 'Platinum') {
      progress = 1.0;
      remaining = 0;
    } else {
      double levelRange = (currentMax - currentMin + 1).toDouble();
      double currentProgress = mys - currentMin;
      progress = currentProgress / levelRange;
      remaining = nextLevelMin - mys;
    }

    if (serverStatus != null) {
      progress = (serverStatus['progress'] as num).toDouble();
      remaining = (serverStatus['remaining'] as num).toDouble();
    }
    final protection = serverStatus?['protection'];
    String? protectionMessage;
    if (protection is Map) {
      final deadline = DateTime.tryParse(protection['deadline'].toString());
      final reference = protection['reference_balance'];
      if (deadline != null && reference is num) {
        final localDate = MaterialLocalizations.of(
          context,
        ).formatFullDate(deadline.toLocal());
        final target = NumberFormat.decimalPattern('fr_FR').format(reference);
        protectionMessage =
            'Niveau conservé jusqu’au $localDate. Revenez à $target My’s pour le garder.';
      }
    }

    return {
      'level': level,
      'color': color,
      'progress': progress,
      'remaining': remaining,
      'protectionMessage': protectionMessage,
      'nextLevel': nextLevel,
      'currentMin': currentMin,
      'currentMax': currentMax,
      'mys': mys,
    };
  }

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
    _loadEarningsHistory();
  }

  Future<void> _loadUserProfile() async {
    try {
      final response = await ApiClient().authenticatedGet('/profile/me');
      if (response['user'] != null) {
        final mys = response['user']['mys'];
        if (mys != null) {
          final mysValue = mys is int
              ? mys.toDouble()
              : double.tryParse(mys.toString()) ?? 0.0;
          setState(() => _currentMys = mysValue);
          UserSession().updateMys(mysValue);
        }
      }
    } catch (e) {
      debugPrint('Error loading user profile: $e');
    }
  }

  Future<void> _loadEarningsHistory() async {
    setState(() => _isLoadingEarnings = true);
    try {
      final response = await ApiClient().authenticatedGet(
        '/mys/history?per_page=5',
      );
      if (response['success'] == true) {
        final status = response['ambassador_status'];
        if (status is Map<String, dynamic>) _ambassadorStatus = status;
        final earningsData = response['earnings'];
        if (earningsData is Map && earningsData.containsKey('data')) {
          _earnings = List<Map<String, dynamic>>.from(earningsData['data']);
        } else if (earningsData is List) {
          _earnings = List<Map<String, dynamic>>.from(earningsData);
        }
      }
    } catch (e) {
      debugPrint('Error loading earnings history: $e');
    } finally {
      if (mounted) setState(() => _isLoadingEarnings = false);
    }
  }

  Future<void> _handleConvertMys() async {
    if (!SubscriptionHelper.canAccessFeature(ProFeature.convertMysToRewards)) {
      SubscriptionHelper.showPremiumRequiredDialog(
        context,
        featureName: 'Conversion des My\'s en récompense',
      );
      return;
    }

    final availableMys = _currentMys > 0 ? _currentMys : UserSession().mys;
    if (availableMys < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Vous devez avoir au moins 1 My\'s à convertir.'),
          backgroundColor: AdaptiveColors.surface(context, Colors.orange),
        ),
      );
      return;
    }

    final controller = TextEditingController(
      text: availableMys.toStringAsFixed(availableMys % 1 == 0 ? 0 : 2),
    );

    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Convertir vos My\'s'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Solde disponible: $availableMys My\'s'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Montant à convertir',
                suffixText: 'My\'s',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () {
              final parsed = double.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (parsed == null || parsed < 1 || parsed > availableMys) {
                return;
              }
              Navigator.pop(ctx, parsed);
            },
            child: const Text('Convertir'),
          ),
        ],
      ),
    );

    controller.dispose();
    if (amount == null) return;

    setState(() => _isConverting = true);
    try {
      final response = await MysEarningService().convertMys(amount: amount);
      final conversion = response['conversion'];
      final newBalance = conversion is Map
          ? double.tryParse(conversion['new_balance'].toString())
          : null;

      if (newBalance != null) {
        setState(() => _currentMys = newBalance);
        UserSession().updateMys(newBalance);
      }

      await _loadEarningsHistory();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            response['message']?.toString() ??
                'Conversion enregistrée avec succès.',
          ),
          backgroundColor: AdaptiveColors.surface(
            context,
            const Color(0xFF3AAE5E),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.firstError),
          backgroundColor: AdaptiveColors.surface(context, Colors.red),
        ),
      );
    } finally {
      if (mounted) setState(() => _isConverting = false);
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return '';
    try {
      final date = DateTime.parse(dateStr);
      return DateFormat('dd/MM/yyyy').format(date);
    } catch (e) {
      return dateStr;
    }
  }

  String _getActionLabel(String? actionType) =>
      RewardActionLabels.label(actionType);

  @override
  Widget build(BuildContext context) {
    final double userMys = _currentMys > 0 ? _currentMys : UserSession().mys;
    final levelInfo = _calculateLevel(userMys);
    return AppLayout(
      currentIndex: 4,
      onTabTapped: (index) {
        if (index != 4) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => ParticulierMainScreen(initialIndex: index),
            ),
          );
        }
      },
      body: Scaffold(
        backgroundColor: AdaptiveColors.surface(context, Colors.grey[50]),
        appBar: AppBar(
          backgroundColor: AdaptiveColors.surface(context, Colors.white),
          elevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios,
              color: AdaptiveColors.foreground(context, Color(0xFF616161)),
              size: 18,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            'Vos récompenses',
            style: TextStyle(
              color: AdaptiveColors.foreground(context, Color(0xFF2D2D2D)),
              fontFamily: 'Manjari',
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 4),
              Text(
                'Gagnez des My\'s en parrainant vos amis et débloquez des\nrécompenses exclusives',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: AdaptiveColors.foreground(context, Colors.grey[500]),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),

              // Balance card
              _buildBalanceCard(levelInfo, userMys),

              const SizedBox(height: 12),

              Text(
                'Echangez vos My\'s contre des avantages exclusifs',
                style: TextStyle(
                  fontSize: 11,
                  color: AdaptiveColors.foreground(context, Colors.grey[600]),
                ),
              ),

              const SizedBox(height: 12),

              // Convert button
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isConverting ? null : _handleConvertMys,
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: Text(
                      _isConverting
                          ? 'Conversion...'
                          : 'Convertir en récompenses',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AdaptiveColors.surface(
                        context,
                        const Color(0xFFFF9800),
                      ),
                      foregroundColor: AdaptiveColors.foreground(
                        context,
                        Colors.white,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Tier badges row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _buildTierBadge(
                      icon: Icons.show_chart,
                      label: '${(levelInfo['progress'] * 100).toInt()}%',
                      sublabel: 'Progression',
                      color: AdaptiveColors.surface(
                        context,
                        const Color(0xFF2196F3),
                      ),
                      borderColor: AdaptiveColors.border(
                        context,
                        const Color(0xFFBBDEFB),
                      ),
                      iconBg: AdaptiveColors.surface(
                        context,
                        const Color(0xFFE3F2FD),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildTierBadge(
                      icon: Icons.emoji_events_outlined,
                      label: levelInfo['level'],
                      sublabel: 'Niveau actuel',
                      color: levelInfo['color'],
                      borderColor: levelInfo['level'] == 'Silver'
                          ? AdaptiveColors.border(context, Colors.grey[300]!)
                          : (levelInfo['level'] == 'Gold'
                                ? AdaptiveColors.border(
                                    context,
                                    const Color(0xFFFFE0B2),
                                  )
                                : AdaptiveColors.border(
                                    context,
                                    const Color(0xFFB2DFDB),
                                  )),
                      iconBg: levelInfo['level'] == 'Silver'
                          ? AdaptiveColors.surface(
                              context,
                              const Color(0xFFF0F0F0),
                            )
                          : (levelInfo['level'] == 'Gold'
                                ? AdaptiveColors.surface(
                                    context,
                                    const Color(0xFFFFF3E0),
                                  )
                                : AdaptiveColors.surface(
                                    context,
                                    const Color(0xFFE8F5F3),
                                  )),
                    ),
                    const SizedBox(width: 8),
                    _buildTierBadge(
                      icon: levelInfo['nextLevel'] == 'Max'
                          ? Icons.star
                          : Icons.diamond_outlined,
                      label: levelInfo['nextLevel'],
                      sublabel: levelInfo['nextLevel'] == 'Max'
                          ? 'Niveau max'
                          : 'Prochain niveau',
                      color: levelInfo['nextLevel'] == 'Max'
                          ? AdaptiveColors.surface(
                              context,
                              const Color(0xFF4DB6AC),
                            )
                          : AdaptiveColors.surface(
                              context,
                              const Color(0xFFFFD600),
                            ),
                      borderColor: levelInfo['nextLevel'] == 'Max'
                          ? AdaptiveColors.border(
                              context,
                              const Color(0xFFB2DFDB),
                            )
                          : AdaptiveColors.border(
                              context,
                              const Color(0xFFFFF9C4),
                            ),
                      iconBg: levelInfo['nextLevel'] == 'Max'
                          ? AdaptiveColors.surface(
                              context,
                              const Color(0xFFE8F5F3),
                            )
                          : AdaptiveColors.surface(
                              context,
                              const Color(0xFFFFFDE7),
                            ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Ambassador section with tier cards
              _buildAmbassadorSection(levelInfo),

              const SizedBox(height: 24),

              // Tab bar (moved or adjusted if needed, but the user image shows history below)
              _buildHistoriqueTab(userMys),

              const SizedBox(height: 24),

              // How to earn more section
              _buildEarnMoreSection(),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBalanceCard(Map<String, dynamic> levelInfo, double userMys) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
            decoration: BoxDecoration(
              color: AdaptiveColors.surface(context, const Color(0xFFFFF8F1)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AdaptiveColors.border(context, const Color(0xFFFFCC80)),
                width: 1,
              ),
            ),
            child: Column(
              children: [
                Text(
                  'Votre Solde',
                  style: TextStyle(
                    fontSize: 13,
                    color: AdaptiveColors.foreground(context, Colors.grey[600]),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      userMys.toString(),
                      style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: AdaptiveColors.foreground(
                          context,
                          Color(0xFFFF9800),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: AdaptiveColors.surface(context, Colors.amber),
                        shape: BoxShape.circle,
                      ),
                      child: Image.asset(
                        'assets/images/image-removebg-preview 2.png',
                        width: 14,
                        height: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Niveau ${levelInfo['level']}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AdaptiveColors.foreground(
                          context,
                          Colors.grey[500],
                        ),
                      ),
                    ),
                    Text(
                      levelInfo['protectionMessage'] as String? ??
                          (levelInfo['remaining'] > 0
                              ? '${levelInfo['remaining']} My\'s jusqu\'au ${levelInfo['nextLevel'].toUpperCase()}'
                              : 'Niveau maximum atteint'),
                      style: TextStyle(
                        fontSize: 11,
                        color: AdaptiveColors.foreground(
                          context,
                          Colors.grey[500],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: levelInfo['progress'],
                    minHeight: 8,
                    backgroundColor: AdaptiveColors.surface(
                      context,
                      Colors.white,
                    ),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      levelInfo['color'],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${levelInfo['currentMin']} My\'s',
                      style: TextStyle(
                        fontSize: 11,
                        color: levelInfo['color'],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '${levelInfo['currentMax']} My\'s',
                      style: TextStyle(
                        fontSize: 11,
                        color: levelInfo['color'],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            top: -24,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AdaptiveColors.surface(context, Color(0xFFFF9800)),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                Icons.emoji_events,
                color: AdaptiveColors.foreground(context, Colors.white),
                size: 28,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTierBadge({
    required IconData icon,
    required String label,
    required String sublabel,
    required Color color,
    required Color borderColor,
    required Color iconBg,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AdaptiveColors.surface(context, Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AdaptiveColors.foreground(
                        context,
                        Colors.grey[700],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              sublabel,
              style: TextStyle(
                fontSize: 10,
                color: AdaptiveColors.foreground(context, Colors.grey[500]),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAmbassadorSection(Map<String, dynamic> levelInfo) {
    final double userMys = UserSession().mys;
    final String currentLevel = levelInfo['level'];
    final bool isSilver = currentLevel == 'Silver';
    final bool isGold = currentLevel == 'Gold';
    final bool isPlatinum = currentLevel == 'Platinum';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AdaptiveColors.surface(context, const Color(0xFFF9F9F9)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AdaptiveColors.border(context, Colors.grey[200]!),
          ),
        ),
        child: Column(
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AdaptiveColors.surface(context, Color(0xFFFFF3E0)),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.emoji_events_outlined,
                    color: AdaptiveColors.foreground(
                      context,
                      Color(0xFFFF9800),
                    ),
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Votre Statut ambassadeur',
                  style: TextStyle(
                    fontSize: 12,
                    color: AdaptiveColors.foreground(context, Colors.grey[500]),
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Large White Circle
            Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                color: AdaptiveColors.surface(context, Colors.white),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Orange ring
                  Container(
                    width: 165,
                    height: 165,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AdaptiveColors.border(
                          context,
                          const Color(0xFFFF9800),
                        ).withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Gold coin image/icon
                      Image.asset(
                        'assets/images/image-removebg-preview 2.png',
                        width: 50,
                        height: 50,
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: AdaptiveColors.surface(
                              context,
                              Colors.amber,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.monetization_on,
                            color: AdaptiveColors.foreground(
                              context,
                              Colors.white,
                            ),
                            size: 35,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '$userMys My\'s',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: AdaptiveColors.foreground(
                            context,
                            Color(0xFFFF9800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Silver Card
            isSilver
                ? _buildActiveTierCard(levelInfo)
                : _buildTierStatusCard(
                    title: 'Silver',
                    subtitle: '0 - 50 My\'s',
                    icon: userMys > silverMax
                        ? Icons.check_circle
                        : Icons.lock_outline,
                    color: userMys > silverMax
                        ? AdaptiveColors.surface(context, Colors.grey[400]!)
                        : AdaptiveColors.surface(context, Colors.grey[300]!),
                    bgColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFF0F0F0),
                    ),
                    borderColor: AdaptiveColors.border(
                      context,
                      Colors.grey[300]!,
                    ),
                  ),
            const SizedBox(height: 12),

            // Gold Card
            isGold
                ? _buildActiveTierCard(levelInfo)
                : _buildTierStatusCard(
                    title: 'Gold',
                    subtitle: '51 - 200 My\'s',
                    icon: userMys > goldMax
                        ? Icons.check_circle
                        : Icons.lock_outline,
                    color: userMys > goldMax
                        ? AdaptiveColors.surface(
                            context,
                            const Color(0xFFFF9800),
                          )
                        : AdaptiveColors.surface(context, Colors.grey[300]!),
                    bgColor: userMys > goldMax
                        ? AdaptiveColors.surface(
                            context,
                            const Color(0xFFFFF7EE),
                          )
                        : AdaptiveColors.surface(
                            context,
                            const Color(0xFFF0F0F0),
                          ),
                    borderColor: userMys > goldMax
                        ? AdaptiveColors.border(
                            context,
                            const Color(0xFFFFE0B2),
                          )
                        : AdaptiveColors.border(context, Colors.grey[300]!),
                  ),

            const SizedBox(height: 12),

            // Platinum Card
            isPlatinum
                ? _buildActiveTierCard(levelInfo)
                : _buildTierStatusCard(
                    title: 'PLATINUM',
                    subtitle: '201+ My\'s',
                    icon: Icons.lock_outline,
                    color: AdaptiveColors.surface(context, Colors.grey[300]!),
                    bgColor: AdaptiveColors.surface(
                      context,
                      const Color(0xFFF0F0F0),
                    ),
                    borderColor: AdaptiveColors.border(
                      context,
                      Colors.grey[300]!,
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildTierStatusCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color:
                      color ==
                          AdaptiveColors.foreground(
                            context,
                            const Color(0xFF4DB6AC),
                          )
                      ? AdaptiveColors.foreground(
                          context,
                          const Color(0xFF26A69A),
                        )
                      : AdaptiveColors.foreground(context, Colors.grey[700]),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: AdaptiveColors.foreground(context, Colors.grey[500]),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTierCard(Map<String, dynamic> levelInfo) {
    final String level = levelInfo['level'];
    final Color color = levelInfo['color'];
    final double progress = levelInfo['progress'];
    final double remaining = levelInfo['remaining'];
    final String nextLevel = levelInfo['nextLevel'];
    final int currentMin = levelInfo['currentMin'];
    final int currentMax = levelInfo['currentMax'];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: level == 'Silver'
                ? AdaptiveColors.surface(context, const Color(0xFFF0F0F0))
                : (level == 'Gold'
                      ? AdaptiveColors.surface(context, const Color(0xFFFFF7EE))
                      : AdaptiveColors.surface(
                          context,
                          const Color(0xFFE8F5F3),
                        )),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle, color: color, size: 28),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        level,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        level == 'Platinum'
                            ? '201+ My\'s'
                            : '$currentMin - $currentMax My\'s',
                        style: TextStyle(
                          fontSize: 11,
                          color: AdaptiveColors.foreground(
                            context,
                            Colors.grey[600],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: AdaptiveColors.surface(
                    context,
                    Colors.white,
                  ),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                levelInfo['protectionMessage'] as String? ??
                    (remaining > 0
                        ? 'Plus que $remaining My\'s pour ${nextLevel.toUpperCase()}'
                        : 'Niveau maximum atteint !'),
                style: TextStyle(
                  fontSize: 11,
                  color: AdaptiveColors.foreground(context, Colors.grey[500]),
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: -8,
          right: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              'Plan Actuel',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AdaptiveColors.foreground(context, Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoriqueTab(double userMys) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AdaptiveColors.surface(context, Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AdaptiveColors.border(context, Colors.grey[200]!),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.emoji_events_outlined,
                      size: 20,
                      color: AdaptiveColors.foreground(context, Colors.grey),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Historique de Recompenses',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AdaptiveColors.foreground(
                              context,
                              Color(0xFF424242),
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$userMys My\'s gagnés',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AdaptiveColors.foreground(
                              context,
                              Color(0xFF3AAE5E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            Divider(
              height: 1,
              color: AdaptiveColors.border(context, Colors.grey[100]),
            ),
            const SizedBox(height: 16),

            // History rows
            if (_isLoadingEarnings)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_earnings.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Aucun historique disponible',
                    style: TextStyle(
                      color: AdaptiveColors.foreground(
                        context,
                        Colors.grey[500],
                      ),
                      fontSize: 13,
                    ),
                  ),
                ),
              )
            else
              ..._earnings.asMap().entries.map((entry) {
                final earning = entry.value;
                final isLast = entry.key == _earnings.length - 1;
                return Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
                  child: _buildHistoryRow(
                    earning['description'] ??
                        _getActionLabel(earning['action_type']),
                    _formatDate(earning['created_at']),
                    _formatMysAmount(earning['amount']),
                    _getActionLabel(earning['action_type']),
                  ),
                );
              }),

            const SizedBox(height: 16),

            // Voir plus
            if (_earnings.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            MysHistoryScreen(totalMys: userMys),
                      ),
                    );
                  },
                  child: Text(
                    'Voir plus',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AdaptiveColors.foreground(
                        context,
                        Color(0xFF2D2D2D),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryRow(
    String name,
    String date,
    String amount,
    String type,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AdaptiveColors.surface(context, const Color(0xFFF2F2F2)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AdaptiveColors.surface(
                context,
                Colors.grey[350],
              ).withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.person,
              color: AdaptiveColors.foreground(context, Colors.grey[500]),
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AdaptiveColors.foreground(
                      context,
                      Color(0xFF555555),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  date,
                  style: TextStyle(
                    fontSize: 10,
                    color: AdaptiveColors.foreground(context, Colors.grey[500]),
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                amount,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AdaptiveColors.foreground(context, Color(0xFFFF9800)),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                type,
                style: TextStyle(
                  fontSize: 10,
                  color: AdaptiveColors.foreground(context, Colors.grey[500]),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatMysAmount(dynamic rawAmount) {
    final amount = double.tryParse(rawAmount.toString()) ?? 0;
    final formatted = amount.abs().toStringAsFixed(amount % 1 == 0 ? 0 : 2);
    return amount < 0 ? '- $formatted My\'s' : '+ $formatted My\'s';
  }

  Widget _buildEarnMoreSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: AdaptiveColors.surface(context, Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AdaptiveColors.border(context, const Color(0xFFFF9800)),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    color: AdaptiveColors.foreground(
                      context,
                      Color(0xFFFFCCBC),
                    ),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Comment gagner plus de My\'s',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AdaptiveColors.foreground(
                        context,
                        Color(0xFFFF9800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse('https://www.myreklam.fr/reglement'),
                mode: LaunchMode.inAppBrowserView,
              ),
              child: const Text('Règlement du jeu'),
            ),
            // Tips row
            Padding(
              padding: const EdgeInsets.only(left: 40, bottom: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    color: AdaptiveColors.foreground(context, Colors.grey),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Tips',
                    style: TextStyle(
                      fontSize: 13,
                      color: AdaptiveColors.foreground(context, Colors.grey),
                    ),
                  ),
                ],
              ),
            ),

            _buildEarnItem(
              icon: Icons.person_outline,
              title: 'Compléter son profil',
              subtitle: 'Un profil complet, c\'est toujours plus avantageux.',
              reward: '2 My\'s',
              index: 0,
            ),
            _buildEarnItem(
              icon: Icons.campaign_outlined,
              title: 'Publication d\'une annonce',
              subtitle:
                  'Publiez une annonce et recevez une récompense immédiate !',
              reward: '2 My\'s',
              index: 1,
            ),
            _buildEarnItem(
              icon: Icons.chat_bubble_outline,
              title: 'Commenter une annonce',
              subtitle:
                  'Laissez un commentaire et gagnez des points à chaque interaction !',
              reward: '1 My\'s',
              index: 2,
            ),
            _buildEarnItem(
              icon: Icons.star_outline,
              title: 'Laisser un avis sur un profil entreprise',
              subtitle:
                  'Donnez votre avis sur une entreprise et soyez récompensé pour votre contribution !',
              reward: '1 My\'s',
              index: 3,
            ),
            _buildEarnItem(
              icon: Icons.smartphone_outlined,
              title: 'Recommander une annonce',
              subtitle:
                  'Partagez une annonce sur vos réseaux et empochez des points en un clic !',
              reward: '1 My\'s',
              index: 4,
            ),
            _buildEarnItem(
              icon: Icons.email_outlined,
              title: 'Postuler à une offre d\'emploi ou de formation',
              subtitle:
                  'Postulez à une offre et recevez des points pour chaque candidature !',
              reward: '1 My\'s',
              index: 5,
            ),
            _buildEarnItem(
              icon: Icons.calendar_today_outlined,
              title: 'Participer à un événement',
              subtitle:
                  'Inscrivez-vous à un événement et gagnez des récompenses en participant !',
              reward: '1 My\'s',
              index: 6,
            ),
            _buildEarnItem(
              icon: Icons.group_outlined,
              title: 'Parrainage particulier',
              subtitle:
                  'Parrainez un particulier et gagnez à chaque nouvelle inscription !',
              reward: '2 My\'s',
              index: 7,
            ),
            _buildEarnItem(
              icon: Icons.card_giftcard_outlined,
              title: 'Parrainage d\'entreprise version gratuite',
              subtitle:
                  'Parrainez une entreprise et gagnez vos premiers My\'s dès son inscription !',
              reward: '2 My\'s',
              index: 8,
            ),
            _buildEarnItem(
              icon: Icons.diamond_outlined,
              title: 'Parrainage d\'entreprise Premium',
              subtitle:
                  'Parrainez une entreprise Premium et recevez un bonus renforce.',
              reward: '5 My\'s',
              index: 9,
              isLast: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEarnItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required String reward,
    required int index,
    bool isLast = false,
  }) {
    final bool isEven = index % 2 == 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isEven
            ? AdaptiveColors.surface(
                context,
                const Color(0xFFFFF3E0),
              ).withValues(alpha: 0.3)
            : AdaptiveColors.surface(context, Colors.white),
        borderRadius: isLast
            ? const BorderRadius.only(
                bottomLeft: Radius.circular(11),
                bottomRight: Radius.circular(11),
              )
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: AdaptiveColors.foreground(context, const Color(0xFFFF9800)),
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AdaptiveColors.foreground(
                      context,
                      Color(0xFFFF9800),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: AdaptiveColors.foreground(context, Colors.grey[500]),
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            reward,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AdaptiveColors.foreground(context, Color(0xFFFF9800)),
            ),
          ),
        ],
      ),
    );
  }
}
