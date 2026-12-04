enum OwnedAnnouncementStatus { published, expired, other }

OwnedAnnouncementStatus ownedAnnouncementStatus(
  Map<String, dynamic> item, {
  DateTime? now,
}) {
  final status = item['status']?.toString().trim().toUpperCase();
  if (status == 'EXPIRED') return OwnedAnnouncementStatus.expired;
  if (status != 'PUBLISHED') return OwnedAnnouncementStatus.other;
  if (item['is_expired'] == true) return OwnedAnnouncementStatus.expired;

  final validity = item['validity_type'];
  final duration = item['duration_type'];
  final end = validity == 'dates'
      ? item['valid_until']
      : duration != null && duration != 'permanent'
      ? item['end_date'] ?? item['event_date'] ?? item['start_date']
      : null;
  final date = DateTime.tryParse(end?.toString().split('T').first ?? '');
  if (date != null) {
    final nextDay = DateTime.utc(date.year, date.month, date.day + 1);
    if (!(now ?? DateTime.now()).isBefore(nextDay)) {
      return OwnedAnnouncementStatus.expired;
    }
  }
  return OwnedAnnouncementStatus.published;
}
