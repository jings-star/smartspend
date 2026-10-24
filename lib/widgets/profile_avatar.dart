import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// The round profile picture.
///   1) the picture the user saved   (photoBytes)
///   2) else their Google picture    (photoUrl)
///   3) else the first letter of their name
class ProfileAvatar extends StatelessWidget {
  final String initial;
  final Uint8List? photoBytes;
  final String? photoUrl;
  final double size;
  final bool showEditBadge;
  final VoidCallback? onTap;

  const ProfileAvatar({
    super.key,
    required this.initial,
    this.photoBytes,
    this.photoUrl,
    this.size = 56,
    this.showEditBadge = false,
    this.onTap,
  });

  Widget _initialBox() {
    return Container(
      color: AppTheme.resolveColor(AppColors.backgroundDeep),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: AppTheme.heading(size * 0.36, color: AppTheme.resolveColor(AppColors.terracottaDark)),
      ),
    );
  }

  Widget _picture() {
    final bytes = photoBytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
    }

    final url = photoUrl;
    if (url != null && url.isNotEmpty) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        // If the picture cannot load, show the letter instead.
        errorBuilder: (_, __, ___) => _initialBox(),
      );
    }

    return _initialBox();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipOval(
            child: SizedBox(width: size, height: size, child: _picture()),
          ),
          if (showEditBadge)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.terracotta),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.camera_alt,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}