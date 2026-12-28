import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'common.dart';

/// صف رحلة (يُستخدم في الرئيسية وصفحة التشغيل).
class TripTile extends StatelessWidget {
  const TripTile({super.key, required this.trip, this.onEdit, this.onDelete});

  final TodayTrip trip;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final direction = statusLabel(kTripDirectionLabel, trip.direction, fallback: 'رحلة');
    final title = trip.routeName.isNotEmpty ? trip.routeName : trip.vehicleName;
    final capacityText = trip.capacity > 0 ? ' / ${trip.capacity}' : '';
    final extra = <String>[
      if (trip.routeName.isNotEmpty) 'الحافلة: ${trip.vehicleName}',
      if (trip.driverName.isNotEmpty) 'السائق: ${trip.driverName}',
      if (trip.groupName.isNotEmpty && trip.groupName != trip.routeName)
        'المجموعة: ${trip.groupName}',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.directions_bus_filled_rounded, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '$direction — $title',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    if (trip.startedLate)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.warningSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'متأخرة',
                          style: TextStyle(
                            color: AppColors.warning,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'لوحة ${trip.plateNumber} • المشتركون: ${trip.subscribersCount}$capacityText • ${formatTime(trip.startTime)}',
                  style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12.5),
                ),
                if (extra.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    extra.join(' • '),
                    style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(
            label: statusLabel(kTripStatusLabel, trip.status),
            tone: tripTone(trip.status),
          ),
          if (onEdit != null || onDelete != null) ...[
            const SizedBox(width: 4),
            if (onEdit != null)
              IconButton(
                tooltip: 'تعديل الرحلة',
                onPressed: onEdit,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  minimumSize: const Size(36, 36),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            if (onDelete != null)
              IconButton(
                tooltip: 'حذف الرحلة',
                onPressed: onDelete,
                visualDensity: VisualDensity.compact,
                color: AppColors.error,
                style: IconButton.styleFrom(
                  minimumSize: const Size(36, 36),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
              ),
          ],
        ],
      ),
    );
  }
}
