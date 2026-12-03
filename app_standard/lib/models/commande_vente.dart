import 'package:intl/intl.dart';

class CommandeVente {
  final int id;
  final String numeroCommande;
  final int idClient;
  final String? clientNom;
  final int idDepotSource;
  final int idStatut;
  final String? statutLibelle;
  final String? statutCode;
  final int? idUtilisateur;
  final String dateCommande;
  final String? dateLivraisonSouhaitee;
  final String? createdAt;
  final String? updatedAt;
  final double montantHt;
  final double montantTva;
  final double montantTtc;
  final double margeBrute;
  final String? notes;
  final int lignesCount;
  final bool estPaye;
  final double montantPaye;
  final double resteAPayer;
  final int? idFacture;
  final String? numeroFacture;

  CommandeVente({
    required this.id,
    required this.numeroCommande,
    required this.idClient,
    this.clientNom,
    this.idDepotSource = 1,
    required this.idStatut,
    this.statutLibelle,
    this.statutCode,
    this.idUtilisateur,
    required this.dateCommande,
    this.dateLivraisonSouhaitee,
    this.createdAt,
    this.updatedAt,
    required this.montantHt,
    required this.montantTva,
    required this.montantTtc,
    this.margeBrute = 0.0,
    this.notes,
    this.lignesCount = 0,
    this.estPaye = false,
    this.montantPaye = 0.0,
    this.resteAPayer = 0.0,
    this.idFacture,
    this.numeroFacture,
  });

  factory CommandeVente.fromMap(Map<String, dynamic> map) {
    final montantTotal = (map['montant_ttc'] as num?)?.toDouble() ?? 0.0;
    final paye = (map['montant_paye'] as num?)?.toDouble() ?? 0.0;
    final statutNum = map['statut_numero'] as int? ?? 1;

    return CommandeVente(
      id: map['id'] as int,
      numeroCommande: map['numero_commande'] as String,
      idClient: map['id_client'] as int,
      clientNom: map['client_nom'] as String?,
      idDepotSource: (map['id_depot_source'] as int?) ?? 1,
      idStatut: map['id_statut'] as int,
      statutLibelle: map['statut_libelle'] as String?,
      statutCode: map['statut_code'] as String?,
      idUtilisateur: map['id_utilisateur'] as int?,
      dateCommande: map['date_commande'] as String? ?? '',
      dateLivraisonSouhaitee: map['date_livraison_souhaitee'] as String?,
      createdAt: map['created_at'] as String?,
      updatedAt: map['updated_at'] as String?,
      montantHt: (map['montant_ht'] as num?)?.toDouble() ?? 0.0,
      montantTva: (map['montant_tva'] as num?)?.toDouble() ?? 0.0,
      montantTtc: montantTotal,
      margeBrute: (map['marge_brute'] as num?)?.toDouble() ?? 0.0,
      notes: map['notes'] as String?,
      lignesCount: (map['lignes_count'] as int?) ?? 0,
      estPaye: paye >= montantTotal && montantTotal > 0 || statutNum == 41,
      montantPaye: paye,
      resteAPayer: (montantTotal - paye) > 0 ? (montantTotal - paye) : 0.0,
      idFacture: map['id_facture'] as int?,
      numeroFacture: map['numero_facture'] as String?,
    );
  }

  bool get isEnCours => statutCode == 'CREE' || idStatut == 1;
  bool get isAnnulee => statutCode == 'ANNULE' || idStatut == 3;
  bool get isPrestationTermineeNonPayee => !isEnCours && !isAnnulee && !estPaye;

  /// Utilitaire de parsing des dates (support format ISO et SQLite `YYYY-MM-DD HH:mm:ss`)
  static DateTime? _parseDate(String? str) {
    if (str == null || str.trim().isEmpty) return null;
    try {
      return DateTime.parse(str);
    } catch (_) {
      try {
        final normalized = str.trim().replaceAll(' ', 'T');
        return DateTime.parse(normalized);
      } catch (_) {
        return null;
      }
    }
  }

  /// Date & Heure de début de la vente / prestation
  DateTime? get dateHeureDebut {
    final dtCreated = _parseDate(createdAt);
    if (dtCreated != null) return dtCreated;

    final dtCmd = _parseDate(dateCommande);
    if (dtCmd != null) return dtCmd;

    return null;
  }

  /// Date & Heure de fin de la vente / prestation (null si en cours)
  DateTime? get dateHeureFin {
    if (isEnCours) return null;

    final dtLiv = _parseDate(dateLivraisonSouhaitee);
    if (dtLiv != null) return dtLiv;

    final dtUpdated = _parseDate(updatedAt);
    if (dtUpdated != null) return dtUpdated;

    return null;
  }

  /// Formatage de la date/heure de début (ex: "01/03/2026 14:30")
  String get dateHeureDebutFormatted {
    final dt = dateHeureDebut;
    if (dt == null) return dateCommande;
    return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  }

  /// Formatage de la date/heure de fin (ex: "01/03/2026 15:45" ou "En cours...")
  String get dateHeureFinFormatted {
    if (isEnCours) return 'En cours...';
    final dt = dateHeureFin;
    if (dt == null) return '-';
    return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  }

  /// Calcul et formatage de la durée d'exécution (ex: "45 min", "1h 20min", "2j 3h")
  String get dureeExecutionFormatted {
    final debut = dateHeureDebut;
    if (debut == null) return '-';

    final fin = isEnCours ? DateTime.now() : (dateHeureFin ?? debut);
    final diff = fin.difference(debut);

    if (diff.isNegative) return '0 min';

    final minutes = diff.inMinutes;
    final hours = diff.inHours;
    final days = diff.inDays;

    final String suffix = isEnCours ? ' (en cours)' : '';

    if (days > 0) {
      final remHours = hours % 24;
      return '${days}j ${remHours}h$suffix';
    } else if (hours > 0) {
      final remMin = minutes % 60;
      return remMin > 0 ? '${hours}h ${remMin}min$suffix' : '${hours}h$suffix';
    } else if (minutes > 0) {
      return '$minutes min$suffix';
    } else {
      return '< 1 min$suffix';
    }
  }
}

class CommandeVenteLigne {
  final int id;
  final int idCommandeVente;
  final int idArticle;
  final String? articleReference;
  final String? articleDesignation;
  final String? articleImageUrl;
  final String? uniteCode;
  final double quantite;
  final double prixUnitaire;
  final double tauxRemise;
  final double montantHt;
  final double montantTtc;

  CommandeVenteLigne({
    required this.id,
    required this.idCommandeVente,
    required this.idArticle,
    this.articleReference,
    this.articleDesignation,
    this.articleImageUrl,
    this.uniteCode,
    required this.quantite,
    required this.prixUnitaire,
    this.tauxRemise = 0.0,
    required this.montantHt,
    required this.montantTtc,
  });

  factory CommandeVenteLigne.fromMap(Map<String, dynamic> map) {
    return CommandeVenteLigne(
      id: map['id'] as int,
      idCommandeVente: map['id_commande_vente'] as int,
      idArticle: map['id_article'] as int,
      articleReference: map['article_reference'] as String?,
      articleDesignation: map['article_designation'] as String?,
      articleImageUrl: map['article_image_url'] as String?,
      uniteCode: map['unite_code'] as String?,
      quantite: (map['quantite'] as num).toDouble(),
      prixUnitaire: (map['prix_unitaire'] as num).toDouble(),
      tauxRemise: (map['taux_remise'] as num?)?.toDouble() ?? 0.0,
      montantHt: (map['montant_ht'] as num).toDouble(),
      montantTtc: (map['montant_ttc'] as num).toDouble(),
    );
  }
}
