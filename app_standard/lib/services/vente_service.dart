import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import '../database/db_helper.dart';
import '../models/client.dart';
import '../models/commande_vente.dart';

class LigneVenteInput {
  final int idArticle;
  final String designation;
  final double quantite;
  final double prixUnitaire;
  final double tauxRemise;

  LigneVenteInput({
    required this.idArticle,
    required this.designation,
    required this.quantite,
    required this.prixUnitaire,
    this.tauxRemise = 0.0,
  });

  double get montantTotal => quantite * prixUnitaire * (1.0 - (tauxRemise / 100.0));
}

class VenteSummary {
  final double totalVentesMois;
  final int nombreVentes;
  final double totalCreancesClients;
  final double totalMargeBrute;

  VenteSummary({
    required this.totalVentesMois,
    required this.nombreVentes,
    required this.totalCreancesClients,
    required this.totalMargeBrute,
  });
}

class VenteService {
  final DbHelper _dbHelper = DbHelper.instance;

  // Liste des clients
  Future<List<Client>> getClients() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'client',
      where: 'actif = 1',
      orderBy: 'nom_complet ASC',
    );
    return maps.map((m) => Client.fromMap(m)).toList();
  }

  // Ajouter un nouveau client
  Future<int> ajouterClient({
    required String nomComplet,
    String? telephone,
    String? email,
    String? adresse,
    String? ville,
    int idTypeClient = 1,
    double soldeCreditMax = 0.0,
  }) async {
    final db = await _dbHelper.database;
    final code = 'CLI-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    return await db.insert('client', {
      'code': code,
      'nom_complet': nomComplet.trim(),
      'id_type_client': idTypeClient,
      'telephone': telephone?.trim(),
      'email': email?.trim(),
      'adresse': adresse?.trim(),
      'ville': ville?.trim(),
      'solde_credit_max': soldeCreditMax,
      'actif': 1,
    });
  }

  // Liste des commandes de vente avec filtre obligatoire de date
  Future<List<CommandeVente>> getCommandesVente({
    bool? onlyUnpaid,
    bool? onlyInProgress,
    DateTime? dateDebut,
    DateTime? dateFin,
  }) async {
    final db = await _dbHelper.database;
    final DateFormat formatter = DateFormat('yyyy-MM-dd');

    String whereClause = '';
    List<dynamic> args = [];

    if (dateDebut != null) {
      whereClause += ' WHERE DATE(cv.date_commande) >= ?';
      args.add(formatter.format(dateDebut));
    }
    if (dateFin != null) {
      if (whereClause.isEmpty) {
        whereClause += ' WHERE DATE(cv.date_commande) <= ?';
      } else {
        whereClause += ' AND DATE(cv.date_commande) <= ?';
      }
      args.add(formatter.format(dateFin));
    }

    final query = '''
      SELECT 
        cv.*,
        c.nom_complet as client_nom,
        s.numero as statut_numero,
        s.code as statut_code,
        s.libelle as statut_libelle,
        COUNT(cvl.id) as lignes_count,
        COALESCE(fc.montant_paye, 0.0) as montant_paye,
        fc.id as id_facture,
        fc.numero_facture as numero_facture
      FROM commande_vente cv
      JOIN client c ON cv.id_client = c.id
      JOIN statut s ON cv.id_statut = s.id
      LEFT JOIN commande_vente_ligne cvl ON cv.id = cvl.id_commande_vente
      LEFT JOIN facture_client fc ON cv.id = fc.id_commande_vente
      $whereClause
      GROUP BY cv.id
      ORDER BY cv.id DESC
    ''';

    final List<Map<String, dynamic>> maps = await db.rawQuery(query, args);
    final list = maps.map((m) => CommandeVente.fromMap(m)).toList();

    if (onlyInProgress == true) {
      return list.where((c) => c.isEnCours).toList();
    }
    if (onlyUnpaid == true) {
      return list.where((c) => !c.estPaye && !c.isEnCours && !c.isAnnulee).toList();
    }
    return list;
  }

  // Détails des lignes d'une commande de vente
  Future<List<CommandeVenteLigne>> getLignesCommande(int idCommandeVente) async {
    final db = await _dbHelper.database;
    final query = '''
      SELECT 
        cvl.*,
        a.reference as article_reference,
        a.designation as article_designation,
        a.image_url as article_image_url,
        u.code as unite_code
      FROM commande_vente_ligne cvl
      JOIN article a ON cvl.id_article = a.id
      LEFT JOIN unite_mesure u ON a.id_unite = u.id
      WHERE cvl.id_commande_vente = ?
      ORDER BY cvl.id ASC
    ''';

    final List<Map<String, dynamic>> maps = await db.rawQuery(query, [idCommandeVente]);
    return maps.map((m) => CommandeVenteLigne.fromMap(m)).toList();
  }

  // Obtenir une commande de vente par ID avec ses infos de facturation complètes
  Future<CommandeVente?> getCommandeById(int id) async {
    final db = await _dbHelper.database;
    final query = '''
      SELECT 
        cv.*,
        c.nom_complet as client_nom,
        s.numero as statut_numero,
        s.code as statut_code,
        s.libelle as statut_libelle,
        COUNT(cvl.id) as lignes_count,
        COALESCE(fc.montant_paye, 0.0) as montant_paye,
        fc.id as id_facture,
        fc.numero_facture as numero_facture
      FROM commande_vente cv
      JOIN client c ON cv.id_client = c.id
      JOIN statut s ON cv.id_statut = s.id
      LEFT JOIN commande_vente_ligne cvl ON cv.id = cvl.id_commande_vente
      LEFT JOIN facture_client fc ON cv.id = fc.id_commande_vente
      WHERE cv.id = ?
      GROUP BY cv.id
    ''';

    final List<Map<String, dynamic>> maps = await db.rawQuery(query, [id]);
    if (maps.isEmpty) return null;
    return CommandeVente.fromMap(maps.first);
  }

  // Obtenir les détails des règlements d'une commande
  Future<List<Map<String, dynamic>>> getPaiementsCommande(int idCommande) async {
    final db = await _dbHelper.database;
    final query = '''
      SELECT 
        pv.*,
        mp.libelle as mode_paiement_libelle,
        c.nom as caisse_nom
      FROM paiement_vente pv
      JOIN facture_client fc ON pv.id_facture_client = fc.id
      JOIN mode_paiement mp ON pv.id_mode_paiement = mp.id
      LEFT JOIN caisse c ON pv.id_caisse = c.id
      WHERE fc.id_commande_vente = ?
      ORDER BY pv.id ASC
    ''';
    return await db.rawQuery(query, [idCommande]);
  }

  // Obtenir un client par ID
  Future<Client?> getClientById(int idClient) async {
    final db = await _dbHelper.database;
    final maps = await db.query('client', where: 'id = ?', whereArgs: [idClient]);
    if (maps.isEmpty) return null;
    return Client.fromMap(maps.first);
  }

  // Synthèse financière des ventes (KPIs)
  Future<VenteSummary> getVenteSummary() async {
    final db = await _dbHelper.database;
    final now = DateTime.now();
    final firstDayOfMonth = DateFormat('yyyy-MM-01').format(now);
    final lastDayOfMonth = DateFormat('yyyy-MM-dd').format(DateTime(now.year, now.month + 1, 0));

    // Ventes et marges du mois en cours (hors commandes en cours ou annulées)
    final resMois = await db.rawQuery('''
      SELECT 
        COALESCE(SUM(montant_ttc), 0.0) as total_ventes,
        COALESCE(SUM(marge_brute), 0.0) as total_marge,
        COUNT(id) as nb_ventes
      FROM commande_vente
      WHERE DATE(date_commande) >= ? AND DATE(date_commande) <= ?
        AND id_statut NOT IN (1, 3)
    ''', [firstDayOfMonth, lastDayOfMonth]);

    final totalVentes = (resMois.first['total_ventes'] as num?)?.toDouble() ?? 0.0;
    final totalMarge = (resMois.first['total_marge'] as num?)?.toDouble() ?? 0.0;
    final nbVentes = (resMois.first['nb_ventes'] as num?)?.toInt() ?? 0;

    // Créances clients globales en cours (factures non soldées)
    final resCreances = await db.rawQuery('''
      SELECT 
        COALESCE(SUM(montant_ttc - montant_paye), 0.0) as total_creances
      FROM facture_client
      WHERE montant_ttc > montant_paye
    ''');

    final totalCreances = (resCreances.first['total_creances'] as num?)?.toDouble() ?? 0.0;

    return VenteSummary(
      totalVentesMois: totalVentes,
      nombreVentes: nbVentes,
      totalCreancesClients: totalCreances,
      totalMargeBrute: totalMarge,
    );
  }

  // Enregistrer une vente complète (transaction atomique : vente, lignes, décrément stock, CUMP/marge, caisse si comptant)
  Future<int> enregistrerVente({
    required int idClient,
    required List<LigneVenteInput> articlesVendus,
    required bool payeImmediatement,
    int? idCaisse,
    int? idModePaiement,
    String? notes,
    int? idUtilisateur,
    int idDepot = 1,
  }) async {
    if (articlesVendus.isEmpty) {
      throw Exception('Veuillez ajouter au moins un article au panier de vente');
    }

    final db = await _dbHelper.database;

    return await db.transaction((txn) async {
      // 0. Contrôle obligatoire : Aucun mouvement ni vente si aucun journal de caisse n'est ouvert
      final openJc = await txn.query('journal_caisse', columns: ['id'], where: "statut = 'OUVERT'", limit: 1);
      if (openJc.isEmpty) {
        throw Exception("Vente impossible : Aucun journal de caisse n'est actuellement ouvert. Veuillez d'abord ouvrir la caisse du jour.");
      }
      final idJournal = openJc.first['id'] as int;

      // 1. Vérification de disponibilité des stocks pour chaque article (si suivi_stock = 1)
      double margeBruteTotale = 0.0;
      double totalHt = 0.0;

      for (var item in articlesVendus) {
        final articleRows = await txn.query('article', where: 'id = ?', whereArgs: [item.idArticle]);
        final suiviStock = articleRows.isNotEmpty
            ? ((articleRows.first['suivi_stock'] as int? ?? 1) == 1)
            : true;

        if (suiviStock) {
          final stockRows = await txn.query(
            'stock_depot',
            where: 'id_depot = ? AND id_article = ?',
            whereArgs: [idDepot, item.idArticle],
          );

          final stockActuel = stockRows.isNotEmpty
              ? (stockRows.first['quantite_reelle'] as num).toDouble()
              : 0.0;

          if (stockActuel < item.quantite) {
            throw Exception(
              'Stock insuffisant pour "${item.designation}". Disponible: ${stockActuel.toStringAsFixed(0)}, Requis: ${item.quantite.toStringAsFixed(0)}',
            );
          }
        }

        final cump = articleRows.isNotEmpty
            ? (articleRows.first['cout_moyen_unitaire'] as num?)?.toDouble() ?? 0.0
            : 0.0;

        final itemTotal = item.montantTotal;
        totalHt += itemTotal;
        margeBruteTotale += (itemTotal - (item.quantite * cump));
      }

      final totalTtc = totalHt;
      final numCommande = 'BCV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      // Statut 5: SOLDE (si payé immédiatement) ou 2: VALIDE (si paiement à crédit / différé)
      final statutId = payeImmediatement ? 5 : 2;

      // 2. Insertion de la commande de vente
      final idCommande = await txn.insert('commande_vente', {
        'numero_commande': numCommande,
        'id_client': idClient,
        'id_depot_source': idDepot,
        'id_statut': statutId,
        'id_utilisateur': idUtilisateur ?? 1,
        'date_commande': DateTime.now().toIso8601String().substring(0, 10),
        'montant_ht': totalHt,
        'montant_tva': 0.0,
        'montant_ttc': totalTtc,
        'marge_brute': margeBruteTotale,
        'notes': notes,
      });

      // 3. Traitement de chaque ligne :
      // -> Insertion commande_vente_ligne
      // -> Décrémentation STOCK (stock_depot) et MOUVEMENT STOCK si suivi_stock = 1
      for (var item in articlesVendus) {
        await txn.insert('commande_vente_ligne', {
          'id_commande_vente': idCommande,
          'id_article': item.idArticle,
          'quantite': item.quantite,
          'prix_unitaire': item.prixUnitaire,
          'taux_remise': item.tauxRemise,
          'montant_ht': item.montantTotal,
          'montant_ttc': item.montantTotal,
        });

        await _decrementerStockSiSuivi(
          txn: txn,
          idDepot: idDepot,
          idArticle: item.idArticle,
          quantite: item.quantite,
          prixUnitaire: item.prixUnitaire,
          numCommande: numCommande,
          idUtilisateur: idUtilisateur,
        );
      }

      // 4. Traitement financier :
      final numFacture = 'FC-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

      if (payeImmediatement) {
        if (idCaisse == null) {
          throw Exception('Veuillez sélectionner un compte ou tiroir-caisse pour l\'encaissement');
        }

        // Lecture du solde de la caisse
        final caisseRows = await txn.query('caisse', where: 'id = ?', whereArgs: [idCaisse]);
        if (caisseRows.isEmpty) throw Exception('Caisse introuvable');
        final soldeAvant = (caisseRows.first['solde_actuel'] as num).toDouble();
        final soldeApres = soldeAvant + totalTtc;

        // Mise à jour du solde de caisse (Crédit)
        await txn.update('caisse', {'solde_actuel': soldeApres}, where: 'id = ?', whereArgs: [idCaisse]);

        // Enregistrement MOUVEMENT DE CAISSE (ENCAISSEMENT_VENTE = id 1)
        await txn.insert('mouvement_caisse', {
          'id_caisse': idCaisse,
          'id_type_mouvement': 1, // ENCAISSEMENT_VENTE
          'id_mode_paiement': idModePaiement ?? 1,
          'id_utilisateur': idUtilisateur ?? 1,
          'id_journal_caisse': idJournal,
          'montant': totalTtc,
          'solde_avant': soldeAvant,
          'solde_apres': soldeApres,
          'date_mouvement': DateTime.now().toIso8601String().substring(0, 19).replaceAll('T', ' '),
          'reference_piece': numCommande,
          'description': 'Vente comptant $numCommande',
        });

        // Facture client acquittée (SOLDE = id 5)
        final idFacture = await txn.insert('facture_client', {
          'numero_facture': numFacture,
          'id_client': idClient,
          'id_commande_vente': idCommande,
          'id_statut': 5, // SOLDE
          'date_facture': DateTime.now().toIso8601String().substring(0, 10),
          'montant_ht': totalHt,
          'montant_tva': 0.0,
          'montant_ttc': totalTtc,
          'montant_paye': totalTtc,
        });

        // Paiement vente
        await txn.insert('paiement_vente', {
          'numero_paiement': 'PV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
          'id_facture_client': idFacture,
          'id_caisse': idCaisse,
          'id_mode_paiement': idModePaiement ?? 1,
          'id_utilisateur': idUtilisateur ?? 1,
          'date_paiement': DateTime.now().toIso8601String().substring(0, 10),
          'montant': totalTtc,
          'reference_transaction': numCommande,
          'notes': 'Règlement au comptant vente $numCommande',
        });
      } else {
        // Vente à crédit / paiement différé : création facture en attente (VALIDE = id 2)
        await txn.insert('facture_client', {
          'numero_facture': numFacture,
          'id_client': idClient,
          'id_commande_vente': idCommande,
          'id_statut': 2, // VALIDE (en cours / non soldée)
          'date_facture': DateTime.now().toIso8601String().substring(0, 10),
          'montant_ht': totalHt,
          'montant_tva': 0.0,
          'montant_ttc': totalTtc,
          'montant_paye': 0.0,
        });
      }

      return idCommande;
    });
  }

  // Règlement d'une créance client (encaissement différé)
  Future<void> reglerCreanceClient({
    required int idFactureClient,
    required int idCaisse,
    required int idModePaiement,
    required double montantRegle,
    String? notes,
    int? idUtilisateur,
  }) async {
    if (montantRegle <= 0) {
      throw Exception('Le montant réglé doit être supérieur à zéro');
    }

    final db = await _dbHelper.database;

    await db.transaction((txn) async {
      // 1. Lire la facture client
      final factureRows = await txn.query(
        'facture_client',
        where: 'id = ?',
        whereArgs: [idFactureClient],
      );
      if (factureRows.isEmpty) throw Exception('Facture client introuvable');

      final facture = factureRows.first;
      final montantTtc = (facture['montant_ttc'] as num).toDouble();
      final montantDejaPaye = (facture['montant_paye'] as num).toDouble();
      final resteAPayer = montantTtc - montantDejaPaye;

      if (montantRegle > resteAPayer) {
        throw Exception(
          'Le montant (${montantRegle.toStringAsFixed(0)} Ar) dépasse le reste dû (${resteAPayer.toStringAsFixed(0)} Ar)',
        );
      }

      final nouveauMontantPaye = montantDejaPaye + montantRegle;
      final estTotalementSolde = nouveauMontantPaye >= montantTtc;

      // 2. Mettre à jour la facture client
      await txn.update(
        'facture_client',
        {
          'montant_paye': nouveauMontantPaye,
          'id_statut': estTotalementSolde ? 5 : 2, // 5 = SOLDE, 2 = VALIDE
        },
        where: 'id = ?',
        whereArgs: [idFactureClient],
      );

      // Si la commande de vente est liée, mettre à jour son statut si soldée
      final idCommande = facture['id_commande_vente'] as int?;
      if (idCommande != null && estTotalementSolde) {
        await txn.update(
          'commande_vente',
          {'id_statut': 5},
          where: 'id = ?',
          whereArgs: [idCommande],
        );
      }

      // 3. Mettre à jour le solde de la caisse (Crédit)
      final caisseRows = await txn.query('caisse', where: 'id = ?', whereArgs: [idCaisse]);
      if (caisseRows.isEmpty) throw Exception('Caisse introuvable');
      final soldeAvant = (caisseRows.first['solde_actuel'] as num).toDouble();
      final soldeApres = soldeAvant + montantRegle;

      await txn.update('caisse', {'solde_actuel': soldeApres}, where: 'id = ?', whereArgs: [idCaisse]);

      final numFacture = facture['numero_facture'] as String;

      // Contrôle obligatoire : Aucun mouvement de caisse si aucun journal n'est ouvert
      final openJc = await txn.query('journal_caisse', columns: ['id'], where: "statut = 'OUVERT'", limit: 1);
      if (openJc.isEmpty) {
        throw Exception("Règlement impossible : Aucun journal de caisse n'est actuellement ouvert. Veuillez d'abord ouvrir la caisse du jour.");
      }
      final idJournal = openJc.first['id'] as int;

      // 4. Enregistrement MOUVEMENT DE CAISSE (ENCAISSEMENT_VENTE = id 1)
      await txn.insert('mouvement_caisse', {
        'id_caisse': idCaisse,
        'id_type_mouvement': 1, // ENCAISSEMENT_VENTE
        'id_mode_paiement': idModePaiement,
        'id_utilisateur': idUtilisateur ?? 1,
        'id_journal_caisse': idJournal,
        'montant': montantRegle,
        'solde_avant': soldeAvant,
        'solde_apres': soldeApres,
        'date_mouvement': DateTime.now().toIso8601String().substring(0, 19).replaceAll('T', ' '),
        'reference_piece': numFacture,
        'description': 'Règlement créance client $numFacture',
      });

      // 5. Enregistrement paiement_vente
      await txn.insert('paiement_vente', {
        'numero_paiement': 'PV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
        'id_facture_client': idFactureClient,
        'id_caisse': idCaisse,
        'id_mode_paiement': idModePaiement,
        'id_utilisateur': idUtilisateur ?? 1,
        'date_paiement': DateTime.now().toIso8601String().substring(0, 10),
        'montant': montantRegle,
        'reference_transaction': numFacture,
        'notes': notes ?? 'Règlement créance client',
      });
    });
  }

  /// Helper partagé : décrémente le stock et enregistre le mouvement uniquement si suivi_stock == 1.
  Future<void> _decrementerStockSiSuivi({
    required Transaction txn,
    required int idDepot,
    required int idArticle,
    required double quantite,
    required double prixUnitaire,
    required String numCommande,
    int? idUtilisateur,
  }) async {
    final articleRows = await txn.query('article', where: 'id = ?', whereArgs: [idArticle]);
    final suiviStock = articleRows.isNotEmpty
        ? ((articleRows.first['suivi_stock'] as int? ?? 1) == 1)
        : true;
    if (!suiviStock) return;

    final stockRows = await txn.query(
      'stock_depot',
      where: 'id_depot = ? AND id_article = ?',
      whereArgs: [idDepot, idArticle],
    );
    final stockAvant = stockRows.isNotEmpty
        ? (stockRows.first['quantite_reelle'] as num).toDouble()
        : 0.0;
    if (stockAvant < quantite) {
      final nom = articleRows.isNotEmpty ? articleRows.first['designation'] : 'Article #$idArticle';
      throw Exception('Stock insuffisant pour "$nom". Disponible: ${stockAvant.toStringAsFixed(0)}');
    }
    final stockApres = stockAvant - quantite;

    if (stockRows.isNotEmpty) {
      await txn.update(
        'stock_depot',
        {'quantite_reelle': stockApres, 'derniere_mise_a_jour': DateTime.now().toIso8601String()},
        where: 'id_depot = ? AND id_article = ?',
        whereArgs: [idDepot, idArticle],
      );
    }

    await txn.insert('mouvement_stock', {
      'id_depot': idDepot,
      'id_article': idArticle,
      'id_type_mouvement': 2, // SORTIE_VENTE
      'id_utilisateur': idUtilisateur ?? 1,
      'quantite': quantite,
      'prix_unitaire': prixUnitaire,
      'stock_avant': stockAvant,
      'stock_apres': stockApres,
      'reference_document': numCommande,
      'date_mouvement': DateTime.now().toIso8601String().substring(0, 19).replaceAll('T', ' '),
      'remarque': 'Vente client $numCommande',
    });
  }

  /// Module Commande (début) : démarre une prestation en cours (statut CREE = 1).
  Future<int> demarrerPrestation({
    required int idClient,
    required List<LigneVenteInput> articles,
    String? notes,
    int? idUtilisateur,
    int idDepot = 1,
  }) async {
    if (articles.isEmpty) {
      throw Exception('Veuillez sélectionner une prestation avant de débuter');
    }

    final db = await _dbHelper.database;
    return await db.transaction((txn) async {
      double totalHt = 0.0;
      double margeBruteTotale = 0.0;

      for (final item in articles) {
        final articleRows = await txn.query('article', where: 'id = ?', whereArgs: [item.idArticle]);
        final suiviStock = articleRows.isNotEmpty
            ? ((articleRows.first['suivi_stock'] as int? ?? 1) == 1)
            : true;
        if (suiviStock) {
          final stockRows = await txn.query(
            'stock_depot',
            where: 'id_depot = ? AND id_article = ?',
            whereArgs: [idDepot, item.idArticle],
          );
          final stockActuel = stockRows.isNotEmpty
              ? (stockRows.first['quantite_reelle'] as num).toDouble()
              : 0.0;
          if (stockActuel < item.quantite) {
            throw Exception(
              'Stock insuffisant pour "${item.designation}". Disponible: ${stockActuel.toStringAsFixed(0)}',
            );
          }
        }
        final cump = articleRows.isNotEmpty
            ? (articleRows.first['cout_moyen_unitaire'] as num?)?.toDouble() ?? 0.0
            : 0.0;
        totalHt += item.montantTotal;
        margeBruteTotale += (item.montantTotal - (item.quantite * cump));
      }

      final now = DateTime.now();
      final numCommande = 'BCV-${now.millisecondsSinceEpoch.toString().substring(7)}';
      final heureDebut = DateFormat('HH:mm').format(now);
      final noteFinale = notes != null && notes.trim().isNotEmpty
          ? 'Début: $heureDebut • ${notes.trim()}'
          : 'Début: $heureDebut';

      final idCommande = await txn.insert('commande_vente', {
        'numero_commande': numCommande,
        'id_client': idClient,
        'id_depot_source': idDepot,
        'id_statut': 1, // CREE = Commande débutée / Prestation en cours
        'id_utilisateur': idUtilisateur ?? 1,
        'date_commande': now.toIso8601String().substring(0, 10),
        'montant_ht': totalHt,
        'montant_tva': 0.0,
        'montant_ttc': totalHt,
        'marge_brute': margeBruteTotale,
        'notes': noteFinale,
      });

      for (final item in articles) {
        await txn.insert('commande_vente_ligne', {
          'id_commande_vente': idCommande,
          'id_article': item.idArticle,
          'quantite': item.quantite,
          'prix_unitaire': item.prixUnitaire,
          'taux_remise': item.tauxRemise,
          'montant_ht': item.montantTotal,
          'montant_ttc': item.montantTotal,
        });
      }

      return idCommande;
    });
  }

  /// Module Livraison (fin) & Facture : termine la prestation, décrémente les stocks éventuels et génère la facture client.
  Future<int> terminerPrestation({
    required int idCommande,
    int? idUtilisateur,
  }) async {
    final db = await _dbHelper.database;
    return await db.transaction((txn) async {
      final cmdRows = await txn.query('commande_vente', where: 'id = ?', whereArgs: [idCommande]);
      if (cmdRows.isEmpty) {
        throw Exception('Commande introuvable');
      }
      final cmd = cmdRows.first;
      final idStatut = cmd['id_statut'] as int;
      final idClient = cmd['id_client'] as int;
      final idDepot = (cmd['id_depot_source'] as int?) ?? 1;
      final numCommande = cmd['numero_commande'] as String;
      final totalHt = (cmd['montant_ht'] as num?)?.toDouble() ?? 0.0;
      final totalTtc = (cmd['montant_ttc'] as num?)?.toDouble() ?? 0.0;

      // Si déjà terminée et facture existante, renvoyer l'id de la facture existante
      final existingFactures = await txn.query(
        'facture_client',
        where: 'id_commande_vente = ?',
        whereArgs: [idCommande],
        limit: 1,
      );
      if (idStatut != 1 && existingFactures.isNotEmpty) {
        return existingFactures.first['id'] as int;
      }

      // Décrémenter stock si nécessaire pour les lignes suivies en stock
      final lignes = await txn.query(
        'commande_vente_ligne',
        where: 'id_commande_vente = ?',
        whereArgs: [idCommande],
      );
      for (final l in lignes) {
        await _decrementerStockSiSuivi(
          txn: txn,
          idDepot: idDepot,
          idArticle: l['id_article'] as int,
          quantite: (l['quantite'] as num).toDouble(),
          prixUnitaire: (l['prix_unitaire'] as num).toDouble(),
          numCommande: numCommande,
          idUtilisateur: idUtilisateur,
        );
      }

      final now = DateTime.now();
      final finStr = DateFormat('yyyy-MM-dd HH:mm').format(now);
      await txn.update(
        'commande_vente',
        {
          'id_statut': 2, // VALIDE = Livraison terminée, en attente d'encaissement
          'date_livraison_souhaitee': finStr,
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [idCommande],
      );

      if (existingFactures.isNotEmpty) {
        return existingFactures.first['id'] as int;
      }

      final numFacture = 'FC-${now.millisecondsSinceEpoch.toString().substring(7)}';
      return await txn.insert('facture_client', {
        'numero_facture': numFacture,
        'id_client': idClient,
        'id_commande_vente': idCommande,
        'id_statut': 2, // VALIDE (non soldée)
        'date_facture': now.toIso8601String().substring(0, 10),
        'montant_ht': totalHt,
        'montant_tva': 0.0,
        'montant_ttc': totalTtc,
        'montant_paye': 0.0,
      });
    });
  }

  /// Annuler une prestation en cours avant sa fin
  Future<void> annulerPrestationEnCours(int idCommande) async {
    final db = await _dbHelper.database;
    await db.update(
      'commande_vente',
      {'id_statut': 3, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ? AND id_statut = 1',
      whereArgs: [idCommande],
    );
  }
}
