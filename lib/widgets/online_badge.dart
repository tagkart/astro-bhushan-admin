import 'package:flutter/material.dart';
import '../core/app_colors.dart';

class OnlineBadge extends StatelessWidget {
  final bool isOnline;
  final double size;

  const OnlineBadge({super.key, required this.isOnline, this.size = 10});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isOnline ? AppColors.online : AppColors.offline,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
    );
  }
}
