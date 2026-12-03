import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/commande_vente.dart';
import '../../../theme/app_theme.dart';

class CommandeVenteCard extends StatelessWidget {
  final CommandeVente commande;
  final VoidCallback? onEncaisser;
  final VoidCallback? onTerminerPrestation;
  final VoidCallback? onPrint;
  final VoidCallback? onTap;

  const CommandeVenteCard({
    super.key,
    required this.commande,
    this.onEncaisser,
    this.onTerminerPrestation,
    this.onPrint,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final currencyFormatter = NumberFormat.currency(
      locale: 'fr_FR',
      symbol: 'Ar',
      decimalDigits: 0,
    );

    final isEnCours = commande.isEnCours;
    final isAnnulee = commande.isAnnulee;
    final estPaye = commande.estPaye;

    final Color statusColor;
    final Color statusBg;
    final String statusLabel;
    if (isEnCours) {
      statusColor = AppTheme.warning;
      statusBg = AppTheme.warningBg;
      statusLabel = 'EN COURS';
    } else if (isAnnulee) {
      statusColor = AppTheme.textSecondary;
      statusBg = const Color(0xFFF3F4F6);
      statusLabel = 'ANNULÉE';
    } else if (estPaye) {
      statusColor = AppTheme.success;
      statusBg = AppTheme.successBg;
      statusLabel = 'ENCAISSÉ';
    } else {
      statusColor = AppTheme.danger;
      statusBg = AppTheme.dangerBg;
      statusLabel = 'CRÉANCE CLIENT';
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isEnCours
                ? AppTheme.warning.withValues(alpha: 0.45)
                : (!estPaye && !isAnnulee ? AppTheme.danger.withValues(alpha: 0.3) : AppTheme.border),
            width: (isEnCours || (!estPaye && !isAnnulee)) ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isEnCours ? AppTheme.warningBg : const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isEnCours ? Icons.content_cut_rounded : Icons.point_of_sale_rounded,
                          size: 18,
                          color: isEnCours ? AppTheme.warning : Colors.black87,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              commande.numeroCommande,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.textPrimary),
                            ),
                            Text(
                              commande.dateCommande,
                              style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    if (onPrint != null && !isEnCours && !isAnnulee) ...[
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: onPrint,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.print_outlined, size: 16, color: Colors.black87),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFF3F4F6)),
            const SizedBox(height: 10),

            // Client & Articles
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        commande.clientNom ?? 'Client Comptoir',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isEnCours && commande.notes != null && commande.notes!.isNotEmpty
                            ? commande.notes!
                            : '${commande.lignesCount} prestation(s) / article(s)',
                        style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        currencyFormatter.format(commande.montantTtc),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (!estPaye && !isEnCours && !isAnnulee) ...[
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Reste: ${currencyFormatter.format(commande.resteAPayer)}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),

            // Section Horodatage (Début, Fin) & Durée d'exécution
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFF3F4F6)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.access_time_rounded, size: 13, color: AppTheme.textSecondary),
                  const SizedBox(width: 6),
                  // Expanded(
                    // child: Text(
                      // 'Début : ${commande.dateHeureDebutFormatted}  •  Fin : ${commande.dateHeureFinFormatted}',
                      // style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
                      // overflow: TextOverflow.ellipsis,
                    // ),
                  // ),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isEnCours ? AppTheme.warningBg : const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '⏱️ ${commande.dureeExecutionFormatted}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isEnCours ? AppTheme.warning : AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Bouton FIN si prestation en cours
            if (isEnCours && onTerminerPrestation != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onTerminerPrestation,
                  icon: const Icon(Icons.check_circle_rounded, size: 16),
                  label: const Text('FIN (TERMINER & ENCAISSER)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ]
            // Bouton Encaisser si impayé (et terminée)
            else if (!estPaye && !isAnnulee && onEncaisser != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onEncaisser,
                  icon: const Icon(Icons.payments_rounded, size: 16),
                  label: const Text('ENCAISSER CETTE CRÉANCE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
