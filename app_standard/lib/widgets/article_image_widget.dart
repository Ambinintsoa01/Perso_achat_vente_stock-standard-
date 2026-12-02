import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Métadonnées d'un visuel prédéfini pour les prestations / articles.
class PrestationVisualPreset {
  final String key;
  final String label;
  final IconData primaryIcon;
  final IconData? secondaryIcon;
  final Color bgColor;
  final Color accentColor;
  final String badge;

  const PrestationVisualPreset({
    required this.key,
    required this.label,
    required this.primaryIcon,
    this.secondaryIcon,
    required this.bgColor,
    required this.accentColor,
    required this.badge,
  });
}

/// Catalogue des visuels prédéfinis disponibles pour les coupes, barbes et shampoings.
const List<PrestationVisualPreset> kPrestationVisualPresets = [
  PrestationVisualPreset(
    key: 'preset:coupe_classique',
    label: 'Coupe Classique',
    primaryIcon: Icons.content_cut_rounded,
    bgColor: Color(0xFF18181B),
    accentColor: Colors.white,
    badge: 'COUPE',
  ),
  PrestationVisualPreset(
    key: 'preset:coupe_degrade',
    label: 'Coupe Dégradé',
    primaryIcon: Icons.content_cut_rounded,
    secondaryIcon: Icons.auto_awesome_rounded,
    bgColor: Color(0xFF111827),
    accentColor: Color(0xFFE5E7EB),
    badge: 'FADE',
  ),
  PrestationVisualPreset(
    key: 'preset:coupe_taper',
    label: 'Coupe Taper / Afro',
    primaryIcon: Icons.face_retouching_natural_rounded,
    secondaryIcon: Icons.content_cut_rounded,
    bgColor: Color(0xFF27272A),
    accentColor: Colors.white,
    badge: 'TAPER',
  ),
  PrestationVisualPreset(
    key: 'preset:coupe_enfant',
    label: 'Coupe Enfant',
    primaryIcon: Icons.child_care_rounded,
    secondaryIcon: Icons.content_cut_rounded,
    bgColor: Color(0xFF374151),
    accentColor: Colors.white,
    badge: 'ENFANT',
  ),
  PrestationVisualPreset(
    key: 'preset:coupe_barbe_classique',
    label: 'Coupe + Barbe',
    primaryIcon: Icons.face_rounded,
    secondaryIcon: Icons.content_cut_rounded,
    bgColor: Color(0xFF0F172A),
    accentColor: Color(0xFFF3F4F6),
    badge: 'C+B',
  ),
  PrestationVisualPreset(
    key: 'preset:coupe_barbe_sculptee',
    label: 'Dégradé + Barbe Sculptée',
    primaryIcon: Icons.face_6_rounded,
    secondaryIcon: Icons.auto_fix_high_rounded,
    bgColor: Color(0xFF1E293B),
    accentColor: Colors.white,
    badge: 'SCULPT',
  ),
  PrestationVisualPreset(
    key: 'preset:barbe_simple',
    label: 'Taille de Barbe',
    primaryIcon: Icons.face_5_rounded,
    bgColor: Color(0xFF292524),
    accentColor: Colors.white,
    badge: 'BARBE',
  ),
  PrestationVisualPreset(
    key: 'preset:forfait_complet',
    label: 'Coupe + Barbe + Shampoing',
    primaryIcon: Icons.spa_rounded,
    secondaryIcon: Icons.content_cut_rounded,
    bgColor: Color(0xFF09090B),
    accentColor: Color(0xFF86EFAC),
    badge: 'COMPLET',
  ),
  PrestationVisualPreset(
    key: 'preset:forfait_vip',
    label: 'Forfait VIP + Soin',
    primaryIcon: Icons.workspace_premium_rounded,
    secondaryIcon: Icons.spa_rounded,
    bgColor: Color(0xFF171717),
    accentColor: Color(0xFFFDE047),
    badge: 'VIP',
  ),
  PrestationVisualPreset(
    key: 'preset:shampoing',
    label: 'Shampoing & Coiffage',
    primaryIcon: Icons.water_drop_rounded,
    secondaryIcon: Icons.clean_hands_rounded,
    bgColor: Color(0xFF1E3A8A),
    accentColor: Colors.white,
    badge: 'SHAMP',
  ),
];

PrestationVisualPreset? findPrestationPreset(String? imageUrl) {
  if (imageUrl == null) return null;
  for (final p in kPrestationVisualPresets) {
    if (p.key == imageUrl) return p;
  }
  return null;
}

/// Affiche l'image d'un article/prestation à partir d'un preset, d'un fichier local, d'un asset ou d'une URL.
class ArticleImageWidget extends StatelessWidget {
  final String? imageUrl;
  final String title;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final bool isLargePlaceholder;

  const ArticleImageWidget({
    super.key,
    required this.imageUrl,
    required this.title,
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.isLargePlaceholder = false,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: _buildContent(),
      ),
    );
  }

  Widget _buildContent() {
    final url = imageUrl?.trim();
    if (url != null && url.isNotEmpty) {
      final preset = findPrestationPreset(url);
      if (preset != null) {
        return _buildPresetVisual(preset);
      }

      if (url.startsWith('asset:')) {
        final assetPath = url.substring(6);
        return Image.asset(
          assetPath,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackVisual(),
        );
      }

      if (url.startsWith('http://') || url.startsWith('https://')) {
        return Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackVisual(),
        );
      }

      final file = File(url);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackVisual(),
        );
      }
    }

    return _buildFallbackVisual();
  }

  Widget _buildPresetVisual(PrestationVisualPreset preset) {
    final iconSize = isLargePlaceholder ? 54.0 : 28.0;
    final secondarySize = isLargePlaceholder ? 22.0 : 13.0;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            preset.bgColor,
            preset.bgColor.withValues(alpha: 0.82),
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Motif décoratif discret en arrière-plan
          Positioned(
            right: -12,
            bottom: -12,
            child: Icon(
              preset.primaryIcon,
              size: isLargePlaceholder ? 110 : 56,
              color: Colors.white.withValues(alpha: 0.06),
            ),
          ),
          // Icône principale centrée
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: EdgeInsets.all(isLargePlaceholder ? 16 : 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.2),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        preset.primaryIcon,
                        size: iconSize,
                        color: preset.accentColor,
                      ),
                    ),
                    if (preset.secondaryIcon != null)
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: Container(
                          padding: EdgeInsets.all(isLargePlaceholder ? 6 : 3),
                          decoration: BoxDecoration(
                            color: Colors.black,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white30, width: 1),
                          ),
                          child: Icon(
                            preset.secondaryIcon,
                            size: secondarySize,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                if (isLargePlaceholder) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      preset.badge,
                      style: TextStyle(
                        color: preset.accentColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!isLargePlaceholder)
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  preset.badge,
                  style: TextStyle(
                    color: preset.accentColor,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFallbackVisual() {
    final lower = title.toLowerCase();
    IconData icon = Icons.content_cut_rounded;
    if (lower.contains('barbe')) {
      icon = Icons.face_rounded;
    } else if (lower.contains('shamp') || lower.contains('soin')) {
      icon = Icons.spa_rounded;
    } else if (!lower.contains('coupe') && !lower.contains('forfait')) {
      icon = Icons.inventory_2_outlined;
    }

    return Container(
      color: isLargePlaceholder ? const Color(0xFF18181B) : const Color(0xFFF3F4F6),
      child: Center(
        child: Icon(
          icon,
          size: isLargePlaceholder ? 52 : 26,
          color: isLargePlaceholder ? Colors.white : AppTheme.textPrimary,
        ),
      ),
    );
  }
}
