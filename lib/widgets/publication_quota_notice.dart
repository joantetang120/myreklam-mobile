import 'package:flutter/material.dart';
import 'package:myreklam/services/subscription_service.dart';
import 'package:myreklam/utils/user_session.dart';

class PublicationQuotaNotice extends StatefulWidget {
  const PublicationQuotaNotice(this.category, {super.key});

  final String category;

  @override
  State<PublicationQuotaNotice> createState() => _PublicationQuotaNoticeState();
}

class _PublicationQuotaNoticeState extends State<PublicationQuotaNotice> {
  late final quotas = UserSession().isPro
      ? SubscriptionService().getPublicationQuotas()
      : Future<Map<String, dynamic>?>.value(null);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: quotas,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data?['limited'] != true) return const SizedBox.shrink();
        final remaining = data?['categories']?[widget.category]?['remaining'];
        final label = const {
          'announcement': 'annonce',
          'post': 'post',
          'story': 'story',
          'reel': 'reel',
        }[widget.category];
        if (remaining is! int || label == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Text(remaining == 0
              ? 'Quota atteint pour ce format. Passez Premium ou attendez le premier jour du mois prochain.'
              : 'Disponible ce mois-ci : $remaining $label.'),
        );
      },
    );
  }
}
