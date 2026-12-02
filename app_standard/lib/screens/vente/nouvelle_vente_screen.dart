import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/article.dart';
import '../../models/caisse.dart';
import '../../models/categorie.dart';
import '../../models/client.dart';
import '../../models/commande_vente.dart';
import '../../models/journal_caisse.dart';
import '../../models/mode_paiement.dart';
import '../../services/auth_service.dart';
import '../../services/caisse_service.dart';
import '../../services/stock_service.dart';
import '../../services/vente_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/article_image_widget.dart';
import '../caisse/widgets/ouvrir_caisse_dialog.dart';
import 'widgets/nouveau_client_dialog.dart';
import 'widgets/thermal_printer_config_dialog.dart';
import 'widgets/vente_succes_dialog.dart';

class NouvelleVenteScreen extends StatefulWidget {
  final CommandeVente? initialCommande;

  const NouvelleVenteScreen({super.key, this.initialCommande});

  @override
  State<NouvelleVenteScreen> createState() => _NouvelleVenteScreenState();
}

class _NouvelleVenteScreenState extends State<NouvelleVenteScreen> {
  final VenteService _venteService = VenteService();
  final StockService _stockService = StockService();
  final CaisseService _caisseService = CaisseService();

  final currencyFormatter = NumberFormat.currency(
    locale: 'fr_FR',
    symbol: 'Ar',
    decimalDigits: 0,
  );

  List<Client> _clients = [];
  List<Categorie> _categories = [];
  List<Article> _articles = [];
  List<Caisse> _caisses = [];
  List<ModePaiement> _modesPaiement = [];
  JournalCaisse? _journalOuvert;

  int? _selectedClientId;
  int? _selectedCategorieId;
  int? _selectedArticleId;
  final TextEditingController _quantiteController = TextEditingController(text: '1');
  final TextEditingController _prixUnitaireController = TextEditingController();
  final TextEditingController _remiseController = TextEditingController(text: '0');
  final TextEditingController _notesController = TextEditingController();

  final List<LigneVenteInput> _panier = [];
  bool _payeImmediatement = true;
  int? _selectedCaisseId;
  int? _selectedModePaiementId;

  // État du flux Prestation : Sélection -> Placeholder (Retour/Débuter) -> En cours (Fin) -> Paiement
  Article? _previewArticle;
  int? _activeCommandeId;
  String? _activeNumeroCommande;
  int? _activeFactureId;
  String? _heureDebutPrestation;
  bool _modeLibreManuel = false;

  bool _isLoading = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadDependencies();
  }

  @override
  void dispose() {
    _quantiteController.dispose();
    _prixUnitaireController.dispose();
    _remiseController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadDependencies() async {
    setState(() => _isLoading = true);
    try {
      final clients = await _venteService.getClients();
      final categories = await _stockService.getCategories();
      final articles = await _stockService.getArticles();
      final caisses = await _caisseService.getCaisses();
      final modes = await _caisseService.getModesPaiement();
      final journal = await _caisseService.getJournalOuvert();

      List<CommandeVenteLigne> initialLignes = [];
      if (widget.initialCommande != null) {
        initialLignes = await _venteService.getLignesCommande(widget.initialCommande!.id);
      }

      if (mounted) {
        setState(() {
          _clients = clients;
          _categories = categories;
          _articles = articles;
          _caisses = caisses;
          _modesPaiement = modes;
          _journalOuvert = journal;

          if (clients.isNotEmpty) {
            _selectedClientId = widget.initialCommande?.idClient ?? clients.first.id;
          }
          if (categories.isNotEmpty && _selectedCategorieId == null) {
            _selectedCategorieId = categories.first.id;
          }
          if (articles.isNotEmpty) {
            _selectedArticleId = articles.first.id;
            _prixUnitaireController.text = articles.first.prixVenteStandard.toStringAsFixed(0);
          }
          if (caisses.isNotEmpty) {
            _selectedCaisseId = caisses.first.id;
          }
          if (modes.isNotEmpty) {
            _selectedModePaiementId = modes.first.id;
          }

          // Reprise d'une prestation en cours ou terminée en attente de paiement
          final initCmd = widget.initialCommande;
          if (initCmd != null) {
            _activeCommandeId = initCmd.id;
            _activeNumeroCommande = initCmd.numeroCommande;
            _activeFactureId = initCmd.isEnCours ? null : initCmd.idFacture;
            _heureDebutPrestation = initCmd.notes;
            _panier.clear();
            for (final l in initialLignes) {
              _panier.add(
                LigneVenteInput(
                  idArticle: l.idArticle,
                  designation: l.articleDesignation ?? 'Prestation',
                  quantite: l.quantite,
                  prixUnitaire: l.prixUnitaire,
                  tauxRemise: l.tauxRemise,
                ),
              );
            }
            if (initialLignes.isNotEmpty) {
              final firstId = initialLignes.first.idArticle;
              _previewArticle = articles.where((a) => a.id == firstId).firstOrNull;
              if (_previewArticle?.idCategorie != null) {
                _selectedCategorieId = _previewArticle!.idCategorie;
              }
            }
          }

          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.danger, content: Text('Erreur: $e')),
        );
      }
    }
  }

  // Clic sur une image de coupe/barbe/shampoing -> l'afficher en placeholder
  void _selectionnerImageArticle(Article article) {
    setState(() {
      _previewArticle = article;
      _selectedArticleId = article.id;
      _prixUnitaireController.text = article.prixVenteStandard.toStringAsFixed(0);
      _quantiteController.text = '1';
      _remiseController.text = '0';
    });
  }

  // Bouton Retour depuis le placeholder
  void _retourSelectionPrestation() {
    setState(() {
      _previewArticle = null;
    });
  }

  // Bouton Débuter : crée la Commande (début) et passe à l'état Prestation en cours
  Future<void> _debuterPrestation() async {
    final article = _previewArticle;
    if (article == null) return;

    if (_selectedClientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez sélectionner un client')),
      );
      return;
    }

    final prix = double.tryParse(_prixUnitaireController.text.replaceAll(' ', '').replaceAll(',', '.')) ??
        article.prixVenteStandard;
    final remise = double.tryParse(_remiseController.text.replaceAll(' ', '').replaceAll(',', '.')) ?? 0;

    if (prix < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Le prix unitaire doit être positif')),
      );
      return;
    }

    final ligne = LigneVenteInput(
      idArticle: article.id,
      designation: article.designation,
      quantite: 1,
      prixUnitaire: prix,
      tauxRemise: remise,
    );

    setState(() => _isSubmitting = true);
    try {
      final currentUser = AuthService.instance.currentUser;
      final idCommande = await _venteService.demarrerPrestation(
        idClient: _selectedClientId!,
        articles: [ligne],
        notes: _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
        idUtilisateur: currentUser?.id,
      );
      final cmd = await _venteService.getCommandeById(idCommande);

      if (mounted) {
        setState(() {
          _panier
            ..clear()
            ..add(ligne);
          _activeCommandeId = idCommande;
          _activeNumeroCommande = cmd?.numeroCommande ?? 'BCV-$idCommande';
          _heureDebutPrestation = DateFormat('HH:mm').format(DateTime.now());
          _activeFactureId = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.darkCard,
            content: Text('Prestation "${article.designation}" débutée ($_activeNumeroCommande)'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.danger, content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // Bouton Fin : termine la prestation (Livraison fin + Facture) et affiche la partie paiement
  Future<void> _terminerPrestation() async {
    if (_activeCommandeId == null) return;

    setState(() => _isSubmitting = true);
    try {
      final currentUser = AuthService.instance.currentUser;
      final idFacture = await _venteService.terminerPrestation(
        idCommande: _activeCommandeId!,
        idUtilisateur: currentUser?.id,
      );

      if (mounted) {
        setState(() {
          _activeFactureId = idFacture;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.success,
            content: Text('Prestation terminée ! Procédez maintenant au paiement.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.danger, content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _annulerPrestationEnCours() async {
    if (_activeCommandeId == null) return;
    setState(() => _isSubmitting = true);
    try {
      await _venteService.annulerPrestationEnCours(_activeCommandeId!);
      if (mounted) {
        _reinitialiserVente();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Prestation en cours annulée')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.danger, content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // Paiement final après la fin de la prestation (ou mode libre direct)
  Future<void> _validerVente() async {
    if (_payeImmediatement && _journalOuvert == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text('Vente impossible : Aucun journal de caisse n\'est ouvert. Veuillez d\'abord ouvrir la session de caisse.'),
        ),
      );
      return;
    }
    if (_panier.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Le panier est vide. Veuillez ajouter au moins un produit ou prestation.')),
      );
      return;
    }
    if (_selectedClientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez sélectionner un client')),
      );
      return;
    }
    if (_payeImmediatement && _selectedCaisseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez sélectionner un compte ou caisse pour l\'encaissement')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final currentUser = AuthService.instance.currentUser;
      late int idCommande;

      if (_activeCommandeId != null && _activeFactureId != null) {
        idCommande = _activeCommandeId!;
        double totalPanier = 0;
        for (final l in _panier) {
          totalPanier += l.montantTotal;
        }
        if (_payeImmediatement) {
          await _venteService.reglerCreanceClient(
            idFactureClient: _activeFactureId!,
            idCaisse: _selectedCaisseId!,
            idModePaiement: _selectedModePaiementId ?? 1,
            montantRegle: totalPanier,
            notes: _notesController.text.trim().isNotEmpty
                ? _notesController.text.trim()
                : 'Paiement prestation',
            idUtilisateur: currentUser?.id,
          );
        }
      } else {
        idCommande = await _venteService.enregistrerVente(
          idClient: _selectedClientId!,
          articlesVendus: _panier,
          payeImmediatement: _payeImmediatement,
          idCaisse: _selectedCaisseId,
          idModePaiement: _selectedModePaiementId,
          notes: _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
          idUtilisateur: currentUser?.id,
        );
      }

      final commande = await _venteService.getCommandeById(idCommande);
      final lignes = await _venteService.getLignesCommande(idCommande);
      Client? client;
      if (_selectedClientId != null) {
        client = await _venteService.getClientById(_selectedClientId!);
      }
      String? modeNom;
      if (_selectedModePaiementId != null) {
        final m = _modesPaiement.where((m) => m.id == _selectedModePaiementId).firstOrNull;
        modeNom = m?.libelle;
      }
      final caissierNom = currentUser != null ? '${currentUser.prenom ?? ''} ${currentUser.nom}'.trim() : null;

      if (mounted) {
        if (commande != null) {
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (dialogCtx) => VenteSuccesDialog(
              commande: commande,
              lignes: lignes,
              client: client,
              caissierNom: caissierNom,
              modePaiementNom: modeNom,
              onNouvelleVente: () {
                Navigator.pop(dialogCtx);
                _reinitialiserVente();
              },
              onFermer: () {
                Navigator.pop(dialogCtx);
                Navigator.pop(context, true);
              },
            ),
          );
        } else {
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.danger, content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _ajouterArticleAuPanier() {
    if (_selectedArticleId == null) return;
    final article = _articles.firstWhere((a) => a.id == _selectedArticleId);
    final qte = double.tryParse(_quantiteController.text.replaceAll(' ', '').replaceAll(',', '.')) ?? 0;
    final prix = double.tryParse(_prixUnitaireController.text.replaceAll(' ', '').replaceAll(',', '.')) ?? 0;
    final remise = double.tryParse(_remiseController.text.replaceAll(' ', '').replaceAll(',', '.')) ?? 0;

    if (qte <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez entrer une quantité supérieure à 0')),
      );
      return;
    }

    if (article.suiviStock) {
      double qteDejaDansPanier = 0;
      for (var l in _panier) {
        if (l.idArticle == article.id) {
          qteDejaDansPanier += l.quantite;
        }
      }

      if ((qte + qteDejaDansPanier) > article.quantiteStock) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.danger,
            content: Text(
              'Stock insuffisant pour "${article.designation}". En stock: ${article.quantiteStock.toStringAsFixed(0)}',
            ),
          ),
        );
        return;
      }
    }

    if (prix < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Le prix unitaire doit être positif')),
      );
      return;
    }

    setState(() {
      _panier.add(
        LigneVenteInput(
          idArticle: article.id,
          designation: article.designation,
          quantite: qte,
          prixUnitaire: prix,
          tauxRemise: remise,
        ),
      );
      _quantiteController.text = '1';
      _remiseController.text = '0';
    });
  }

  void _supprimerLigne(int index) {
    setState(() => _panier.removeAt(index));
  }

  void _ouvrirNouveauClient() {
    showDialog(
      context: context,
      builder: (context) => NouveauClientDialog(
        onClientCreated: (newId) async {
          final clients = await _venteService.getClients();
          setState(() {
            _clients = clients;
            _selectedClientId = newId;
          });
        },
      ),
    );
  }

  void _ouvrirCaisseSession() {
    showDialog(
      context: context,
      builder: (context) => OuvrirCaisseDialog(
        caisses: _caisses,
        onSuccess: () async {
          final j = await _caisseService.getJournalOuvert();
          if (mounted) setState(() => _journalOuvert = j);
        },
      ),
    );
  }

  void _reinitialiserVente() {
    setState(() {
      _panier.clear();
      _previewArticle = null;
      _activeCommandeId = null;
      _activeNumeroCommande = null;
      _activeFactureId = null;
      _heureDebutPrestation = null;
      _quantiteController.text = '1';
      _remiseController.text = '0';
      _notesController.clear();
      if (_articles.isNotEmpty) {
        _prixUnitaireController.text = _articles.first.prixVenteStandard.toStringAsFixed(0);
      }
    });
    _loadDependencies();
  }

  @override
  Widget build(BuildContext context) {
    double totalPanier = 0;
    for (var l in _panier) {
      totalPanier += l.montantTotal;
    }

    final bool isPrestationEnCours = _activeCommandeId != null && _activeFactureId == null;
    final bool isPrestationTermineePourPaiement = _activeCommandeId != null && _activeFactureId != null;
    final bool afficherPaiement = _modeLibreManuel || isPrestationTermineePourPaiement;

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text(
          'NOUVELLE VENTE',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 0.5),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.print_rounded),
            tooltip: 'Paramètres Imprimante Thermique',
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => const ThermalPrinterConfigDialog(),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.black))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_journalOuvert == null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.danger.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.lock_rounded, color: AppTheme.danger, size: 22),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'JOURNAL DE CAISSE FERMÉ',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.danger,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Aucune vente ne peut être encaissée sans session de caisse ouverte.',
                                  style: TextStyle(fontSize: 11, color: Colors.black87),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: _ouvrirCaisseSession,
                            icon: const Icon(Icons.wb_sunny_outlined, size: 14, color: Colors.white),
                            label: const Text(
                              'OUVRIR',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.danger,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 1. CLIENT SECTION (conservé à l'identique)
                  _buildSectionHeader('1. CLIENT & FACTURATION'),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: _selectedClientId,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'Client sélectionné *'),
                                items: _clients.map((cli) {
                                  return DropdownMenuItem<int>(
                                    value: cli.id,
                                    child: Text(
                                      cli.nomComplet,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  );
                                }).toList(),
                                onChanged: _activeCommandeId != null
                                    ? null
                                    : (val) {
                                        if (val != null) setState(() => _selectedClientId = val);
                                      },
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Ajouter un client',
                              icon: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.black,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.person_add_rounded, size: 18, color: Colors.white),
                              ),
                              onPressed: _activeCommandeId != null ? null : _ouvrirNouveauClient,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 2. CHOIX DE LA PRESTATION / ARTICLES
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: _buildSectionHeader(
                          isPrestationEnCours
                              ? '2. PRESTATION EN COURS'
                              : isPrestationTermineePourPaiement
                                  ? '2. PRESTATION TERMINÉE'
                                  : '2. CHOIX DE LA PRESTATION',
                        ),
                      ),
                      if (_activeCommandeId == null && _categories.isNotEmpty)
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _modeLibreManuel = !_modeLibreManuel;
                              _previewArticle = null;
                            });
                          },
                          icon: Icon(
                            _modeLibreManuel ? Icons.grid_view_rounded : Icons.tune_rounded,
                            size: 15,
                            color: AppTheme.textSecondary,
                          ),
                          label: Text(
                            _modeLibreManuel ? 'Vue Prestations' : 'Mode libre',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (isPrestationEnCours)
                    _buildPrestationEnCoursCard(totalPanier)
                  else if (isPrestationTermineePourPaiement)
                    _buildPrestationTermineeCard(totalPanier)
                  else if (!_modeLibreManuel && _categories.isNotEmpty)
                    _buildPrestationSelectorSection()
                  else
                    _buildClassicArticleSelectorSection(),

                  // Panier affiché uniquement en mode libre (sans casser l'interface existante)
                  if (_modeLibreManuel) ...[
                    const SizedBox(height: 20),
                    _buildSectionHeader('3. ARTICLES DANS LE PANIER (${_panier.length})'),
                    const SizedBox(height: 10),
                    if (_panier.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.shopping_cart_outlined, size: 36, color: Colors.grey.shade400),
                            const SizedBox(height: 8),
                            const Text(
                              'Aucun article dans le panier',
                              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _panier.length,
                          separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF3F4F6)),
                          itemBuilder: (context, index) {
                            final item = _panier[index];
                            return ListTile(
                              title: Text(
                                item.designation,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              subtitle: Text(
                                '${item.quantite.toStringAsFixed(0)} x ${currencyFormatter.format(item.prixUnitaire)}${item.tauxRemise > 0 ? " (-${item.tauxRemise}%)" : ""}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    currencyFormatter.format(item.montantTotal),
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.danger, size: 20),
                                    onPressed: () => _supprimerLigne(index),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],

                  // 4. MODALITÉS DE PAIEMENT & TOTAL (affichés après FIN ou en mode libre)
                  if (afficherPaiement) ...[
                    const SizedBox(height: 20),
                    _buildSectionHeader(isPrestationTermineePourPaiement
                        ? '3. RÈGLEMENT & TRÉSORERIE'
                        : '4. RÈGLEMENT & TRÉSORERIE'),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ChoiceChip(
                                  label: const Text('Comptant (Payé immédiatement)'),
                                  selected: _payeImmediatement,
                                  selectedColor: Colors.black,
                                  labelStyle: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _payeImmediatement ? Colors.white : AppTheme.textPrimary,
                                  ),
                                  onSelected: (val) => setState(() => _payeImmediatement = true),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ChoiceChip(
                                  label: const Text('À crédit (Différé)'),
                                  selected: !_payeImmediatement,
                                  selectedColor: AppTheme.danger,
                                  labelStyle: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: !_payeImmediatement ? Colors.white : AppTheme.textPrimary,
                                  ),
                                  onSelected: (val) => setState(() => _payeImmediatement = false),
                                ),
                              ),
                            ],
                          ),

                          if (_payeImmediatement) ...[
                            const SizedBox(height: 16),
                            DropdownButtonFormField<int>(
                              initialValue: _selectedCaisseId,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Compte / Caisse qui reçoit le paiement *'),
                              items: _caisses.map((c) {
                                return DropdownMenuItem<int>(
                                  value: c.id,
                                  child: Text(
                                    '${c.nom} (${currencyFormatter.format(c.soldeActuel)})',
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                );
                              }).toList(),
                              onChanged: (val) {
                                if (val != null) setState(() => _selectedCaisseId = val);
                              },
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<int>(
                              initialValue: _selectedModePaiementId,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Moyen de règlement *'),
                              items: _modesPaiement.map((mp) {
                                return DropdownMenuItem<int>(
                                  value: mp.id,
                                  child: Text(mp.libelle, overflow: TextOverflow.ellipsis, maxLines: 1),
                                );
                              }).toList(),
                              onChanged: (val) {
                                if (val != null) setState(() => _selectedModePaiementId = val);
                              },
                            ),
                          ] else ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.dangerBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.info_outline_rounded, color: AppTheme.danger, size: 20),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'La vente restera en créance au nom du client pour un encaissement ultérieur.',
                                      style: TextStyle(fontSize: 12, color: AppTheme.danger, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _notesController,
                            decoration: const InputDecoration(
                              labelText: 'Notes / Remarques (Optionnel)',
                              hintText: 'ex: Coiffeur, remarque client...',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // CARTE NOIRE TOTAUX ET VALIDATION
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'TOTAL À PAYER',
                                style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  currencyFormatter.format(totalPanier),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isSubmitting ? null : _validerVente,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                    )
                                  : Text(
                                      _payeImmediatement ? 'ENCAISSER & VALIDER LA VENTE' : 'ENREGISTRER À CRÉDIT',
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.5),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  /// Section principale Prestations : Liste des catégories -> Liste des coupes/barbes/shampoings -> Placeholder
  Widget _buildPrestationSelectorSection() {
    final articlesDeCategorie = _articles.where((a) {
      if (_selectedCategorieId == null) return true;
      return a.idCategorie == _selectedCategorieId;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Liste de toutes les prestations possibles (Coupe, Coupe + Barbe, Coupe + Barbe + Shampoing...)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PRESTATIONS DISPONIBLES',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textSecondary,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _categories.map((cat) {
                  final selected = cat.id == _selectedCategorieId;
                  return InkWell(
                    onTap: () {
                      setState(() {
                        _selectedCategorieId = cat.id;
                        _previewArticle = null;
                      });
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: selected ? Colors.black : const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? Colors.black : AppTheme.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _iconForPrestation(cat.nom),
                            size: 16,
                            color: selected ? Colors.white : AppTheme.textPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            cat.nom,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : AppTheme.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Placeholder si une image a été cliquée, sinon liste des coupes/barbes/shampoings existants
        if (_previewArticle != null)
          _buildPlaceholderSelectionCard(_previewArticle!)
        else
          _buildArticlesImagesGrid(articlesDeCategorie),
      ],
    );
  }

  /// Grille des images des coupes / barbes / shampoings existants pour la prestation choisie
  Widget _buildArticlesImagesGrid(List<Article> articles) {
    final selectedCat = _categories.where((c) => c.id == _selectedCategorieId).firstOrNull;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  selectedCat != null
                      ? 'MODÈLES : ${selectedCat.nom.toUpperCase()}'
                      : 'MODÈLES DISPONIBLES',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textSecondary,
                    letterSpacing: 0.6,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${articles.length} choix',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Cliquez sur une image pour l\'afficher en aperçu et débuter la prestation.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 12),
          if (articles.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: const Text(
                'Aucun modèle disponible dans cette prestation.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final crossAxisCount = constraints.maxWidth >= 600 ? 3 : 2;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.85,
                  ),
                  itemCount: articles.length,
                  itemBuilder: (context, index) {
                    final art = articles[index];
                    return InkWell(
                      onTap: () => _selectionnerImageArticle(art),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.border),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: ArticleImageWidget(
                                  imageUrl: art.imageUrl,
                                  title: art.designation,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    art.designation,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      currencyFormatter.format(art.prixVenteStandard),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
        ],
      ),
    );
  }

  /// Placeholder affichant l'image cliquée + boutons RETOUR et DÉBUTER
  Widget _buildPlaceholderSelectionCard(Article article) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.black, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  (article.categorieNom ?? 'PRESTATION').toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Text(
                article.reference,
                style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Placeholder visuel grand format de l'image cliquée
          Container(
            height: 180,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.border),
            ),
            child: ArticleImageWidget(
              imageUrl: article.imageUrl,
              title: article.designation,
              borderRadius: BorderRadius.circular(13),
              isLargePlaceholder: true,
            ),
          ),
          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      article.designation,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (article.description != null && article.description!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        article.description!,
                        style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  currencyFormatter.format(article.prixVenteStandard),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Ajustement rapide prix / remise si besoin
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _prixUnitaireController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tarif (Ar)',
                    suffixText: 'Ar',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 1,
                child: TextFormField(
                  controller: _remiseController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Remise',
                    suffixText: '%',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Boutons RETOUR et DÉBUTER
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : _retourSelectionPrestation,
                  icon: const Icon(Icons.arrow_back_rounded, size: 18, color: Colors.black),
                  label: const Text(
                    'RETOUR',
                    style: TextStyle(fontWeight: FontWeight.w800, color: Colors.black, fontSize: 13),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.black, width: 1.5),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _debuterPrestation,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 20, color: Colors.white),
                  label: const Text(
                    'DÉBUTER',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, letterSpacing: 0.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Carte Prestation en cours (après Débuter) avec le bouton FIN
  Widget _buildPrestationEnCoursCard(double totalPanier) {
    final titre = _panier.isNotEmpty ? _panier.first.designation : 'Prestation en cours';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timelapse_rounded, size: 14, color: Color(0xFFD97706)),
                    SizedBox(width: 5),
                    Text(
                      'PRESTATION EN COURS',
                      style: TextStyle(
                        color: Color(0xFFD97706),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (_activeNumeroCommande != null)
                Text(
                  _activeNumeroCommande!,
                  style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Placeholder visuel pendant la prestation
          Row(
            children: [
              ArticleImageWidget(
                imageUrl: _previewArticle?.imageUrl,
                title: titre,
                width: 84,
                height: 84,
                borderRadius: BorderRadius.circular(14),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (_heureDebutPrestation != null)
                      Text(
                        _heureDebutPrestation!.contains('Début')
                            ? _heureDebutPrestation!
                            : 'Débutée à $_heureDebutPrestation',
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        currencyFormatter.format(totalPanier),
                        style: const TextStyle(
                          color: Color(0xFF86EFAC),
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: 16),

          // Bouton FIN (termine la prestation et passe au paiement)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _terminerPrestation,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                    )
                  : const Icon(Icons.check_circle_rounded, size: 20, color: Colors.black),
              label: const Text(
                'FIN (TERMINER LA PRESTATION)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 0.4),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _isSubmitting ? null : _annulerPrestationEnCours,
            child: const Text(
              'Annuler cette prestation',
              style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  /// Récapitulatif de la prestation terminée avant encaissement
  Widget _buildPrestationTermineeCard(double totalPanier) {
    final titre = _panier.isNotEmpty ? _panier.first.designation : 'Prestation terminée';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.success.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Row(
        children: [
          ArticleImageWidget(
            imageUrl: _previewArticle?.imageUrl,
            title: titre,
            width: 64,
            height: 64,
            borderRadius: BorderRadius.circular(12),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.successBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'PRESTATION TERMINÉE',
                    style: TextStyle(
                      color: AppTheme.success,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  titre,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                ),
                if (_activeNumeroCommande != null)
                  Text(
                    'Commande: $_activeNumeroCommande',
                    style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              currencyFormatter.format(totalPanier),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.black),
            ),
          ),
        ],
      ),
    );
  }

  /// Section classique (mode libre) conservée pour la compatibilité avec la vente multi-articles
  Widget _buildClassicArticleSelectorSection() {
    Article? articleActuel;
    if (_selectedArticleId != null && _articles.isNotEmpty) {
      articleActuel = _articles.where((a) => a.id == _selectedArticleId).firstOrNull;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<int>(
            initialValue: _selectedArticleId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Sélectionner l\'article / prestation *'),
            items: _articles.map((art) {
              final label = art.suiviStock
                  ? '${art.designation} (Stock: ${art.quantiteStock.toStringAsFixed(0)})'
                  : '${art.designation} (${currencyFormatter.format(art.prixVenteStandard)})';
              return DropdownMenuItem<int>(
                value: art.id,
                child: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedArticleId = val;
                  final art = _articles.firstWhere((a) => a.id == val);
                  _prixUnitaireController.text = art.prixVenteStandard.toStringAsFixed(0);
                });
              }
            },
          ),
          if (articleActuel != null && articleActuel.suiviStock) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  articleActuel.quantiteStock > 0 ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
                  size: 16,
                  color: articleActuel.quantiteStock > 0 ? AppTheme.success : AppTheme.danger,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Stock disponible : ${articleActuel.quantiteStock.toStringAsFixed(0)} unités',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: articleActuel.quantiteStock > 0 ? AppTheme.success : AppTheme.danger,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 1,
                child: TextFormField(
                  controller: _quantiteController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Quantité *', hintText: '1'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _prixUnitaireController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Prix unitaire (Ar) *', suffixText: 'Ar'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _remiseController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Remise (%)', suffixText: '%', hintText: '0'),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _ajouterArticleAuPanier,
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 18, color: Colors.black),
              label: const Text(
                'AJOUTER AU PANIER',
                style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.black, width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconForPrestation(String nom) {
    final lower = nom.toLowerCase();
    if (lower.contains('shamp')) return Icons.spa_rounded;
    if (lower.contains('barbe')) return Icons.face_rounded;
    return Icons.content_cut_rounded;
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: AppTheme.textSecondary,
      ),
    );
  }
}
