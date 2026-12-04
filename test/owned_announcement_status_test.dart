import 'package:flutter_test/flutter_test.dart';
import 'package:myreklam/utils/owned_announcement_status.dart';

void main() {
  test('counts the published, expired and permanent deals exactly once', () {
    final now = DateTime.utc(2026, 12, 3, 12);
    final items = [
      {
        'status': 'published',
        'validity_type': 'dates',
        'valid_until': '2026-11-30',
      },
      {
        'status': 'published',
        'validity_type': 'dates',
        'valid_until': '2026-12-03',
      },
      {
        'status': 'published',
        'validity_type': 'permanent',
        'valid_until': '2026-11-30',
      },
      {'status': 'published', 'is_expired': true},
      {
        'status': 'draft',
        'validity_type': 'dates',
        'valid_until': '2026-11-30',
      },
    ];

    expect(items.map((item) => ownedAnnouncementStatus(item, now: now)), [
      OwnedAnnouncementStatus.expired,
      OwnedAnnouncementStatus.published,
      OwnedAnnouncementStatus.published,
      OwnedAnnouncementStatus.expired,
      OwnedAnnouncementStatus.other,
    ]);
  });
}
