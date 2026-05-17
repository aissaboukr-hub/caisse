import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:googleapis/sheets/v4.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import '../models/sale_model.dart';

class GoogleSheetsService {
  // =============================================
  //    SINGLETON
  // =============================================

  static final GoogleSheetsService _instance =
      GoogleSheetsService._internal();
  factory GoogleSheetsService() => _instance;
  GoogleSheetsService._internal();

  // =============================================
  //    VARIABLES
  // =============================================

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [
      'email',
      'https://www.googleapis.com/auth/spreadsheets',
      'https://www.googleapis.com/auth/drive.file',
    ],
  );

  GoogleSignInAccount? _currentUser;
  SheetsApi? _sheetsApi;
  drive.DriveApi? _driveApi;

  // =============================================
  //    GETTERS
  // =============================================

  bool get isSignedIn => _currentUser != null;
  String? get userName => _currentUser?.displayName;
  String? get userEmail => _currentUser?.email;
  String? get userPhoto => _currentUser?.photoUrl;

  // =============================================
  //    CONNEXION GOOGLE
  // =============================================

  Future<bool> signIn() async {
    try {
      // Si déjà connecté
      if (_currentUser != null && _sheetsApi != null) {
        return true;
      }

      // Tenter de récupérer une session existante
      _currentUser = await _googleSignIn.signInSilently();
      _currentUser ??= await _googleSignIn.signIn();

      if (_currentUser == null) {
        debugPrint('❌ Connexion annulée par l\'utilisateur');
        return false;
      }

      // Obtenir le client HTTP authentifié
      final httpClient = await _googleSignIn.authenticatedClient();
      if (httpClient == null) {
        debugPrint('❌ Impossible d\'obtenir le client authentifié');
        _currentUser = null;
        return false;
      }

      // Initialiser les APIs
      _sheetsApi = SheetsApi(httpClient);
      _driveApi = drive.DriveApi(httpClient);

      debugPrint('✅ Connecté: ${_currentUser!.displayName}');
      debugPrint('   Email: ${_currentUser!.email}');
      return true;
    } catch (e) {
      debugPrint('❌ Erreur connexion Google: $e');
      _currentUser = null;
      _sheetsApi = null;
      _driveApi = null;
      return false;
    }
  }

  // =============================================
  //    DÉCONNEXION
  // =============================================

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (e) {
      debugPrint('Erreur déconnexion: $e');
    } finally {
      _currentUser = null;
      _sheetsApi = null;
      _driveApi = null;
      debugPrint('🔌 Déconnecté de Google');
    }
  }

  // =============================================
  //    EXPORTER VENTES → GOOGLE SHEETS
  // =============================================

  Future<String?> exportSalesToGoogleSheets({
    required List<SaleModel> sales,
    required String title,
  }) async {
    try {
      // ═══ ÉTAPE 1 : Connexion ═══
      if (_sheetsApi == null) {
        final connected = await signIn();
        if (!connected) return null;
      }

      debugPrint('📊 Création du spreadsheet...');

      // ═══════════════════════════════════
      //    ÉTAPE 2 : CRÉER LE SPREADSHEET
      // ═══════════════════════════════════

      final spreadsheet = Spreadsheet()
        ..properties = (SpreadsheetProperties()
          ..title = title
          ..locale = 'fr_FR'
          ..timeZone = 'Africa/Algiers');

      final created = await _sheetsApi!.spreadsheets.create(spreadsheet);
      final spreadsheetId = created.spreadsheetId!;

      debugPrint('✅ Spreadsheet créé: $spreadsheetId');

      // ═══════════════════════════════════
      //    ÉTAPE 3 : FEUILLE 1 - RÉSUMÉ
      // ═══════════════════════════════════

      debugPrint('📝 Remplissage feuille résumé...');

      final summaryData = _buildSummaryData(sales);

      await _sheetsApi!.spreadsheets.values.update(
        ValueRange()..values = summaryData,
        spreadsheetId,
        'Sheet1!A1',
        valueInputOption: 'USER_ENTERED',
      );

      // Renommer Sheet1 → Résumé Ventes
      await _renameSheet(spreadsheetId, 0, 'Résumé Ventes');

      debugPrint('✅ Feuille résumé terminée');

      // ═══════════════════════════════════
      //    ÉTAPE 4 : FEUILLE 2 - DÉTAILS
      // ═══════════════════════════════════

      debugPrint('📝 Création feuille détails...');

      // Ajouter une 2ème feuille
      final addSheetRequest = AddSheetRequest()
        ..properties = (SheetProperties()..title = 'Détails Articles');

      final batchResponse = await _sheetsApi!.spreadsheets.batchUpdate(
        BatchUpdateSpreadsheetRequest()
          ..requests = [Request()..addSheet = addSheetRequest],
        spreadsheetId,
      );

      // Récupérer l'ID de la nouvelle feuille
      final detailSheetId =
          batchResponse.replies![0].addSheet!.properties!.sheetId!;

      final detailData = _buildDetailData(sales);

      await _sheetsApi!.spreadsheets.values.update(
        ValueRange()..values = detailData,
        spreadsheetId,
        'Détails Articles!A1',
        valueInputOption: 'USER_ENTERED',
      );

      debugPrint('✅ Feuille détails terminée');

      // ═══════════════════════════════════
      //    ÉTAPE 5 : FEUILLE 3 - STATISTIQUES
      // ═══════════════════════════════════

      debugPrint('📝 Création feuille statistiques...');

      final addStatsSheetRequest = AddSheetRequest()
        ..properties = (SheetProperties()..title = 'Statistiques');

      final statsBatchResponse =
          await _sheetsApi!.spreadsheets.batchUpdate(
        BatchUpdateSpreadsheetRequest()
          ..requests = [Request()..addSheet = addStatsSheetRequest],
        spreadsheetId,
      );

      final statsSheetId = statsBatchResponse
          .replies![0].addSheet!.properties!.sheetId!;

      final statsData = _buildStatsData(sales);

      await _sheetsApi!.spreadsheets.values.update(
        ValueRange()..values = statsData,
        spreadsheetId,
        'Statistiques!A1',
        valueInputOption: 'USER_ENTERED',
      );

      debugPrint('✅ Feuille statistiques terminée');

      // ═══════════════════════════════════
      //    ÉTAPE 6 : MISE EN FORME
      // ═══════════════════════════════════

      debugPrint('🎨 Application de la mise en forme...');

      await _applyFormatting(
        spreadsheetId: spreadsheetId,
        summarySheetId: 0,
        detailSheetId: detailSheetId,
        statsSheetId: statsSheetId,
        sales: sales,
      );

      debugPrint('✅ Mise en forme terminée');

      // ═══════════════════════════════════
      //    ÉTAPE 7 : URL FINALE
      // ═══════════════════════════════════

      final url =
          'https://docs.google.com/spreadsheets/d/$spreadsheetId';

      debugPrint('');
      debugPrint('═══════════════════════════════════');
      debugPrint('✅ EXPORT TERMINÉ AVEC SUCCÈS!');
      debugPrint('URL: $url');
      debugPrint('═══════════════════════════════════');

      return url;
    } catch (e) {
      debugPrint('❌ Erreur export Google Sheets: $e');
      rethrow;
    }
  }

  // =============================================
  //    DONNÉES RÉSUMÉ DES VENTES
  // =============================================

  List<List<dynamic>> _buildSummaryData(List<SaleModel> sales) {
    final rows = <List<dynamic>>[];

    // ═══ En-têtes ═══
    rows.add([
      'N° Ticket',
      'Date',
      'Heure',
      'Caissier',
      'Nb Articles',
      'Nb Lignes',
      'Total (DZ)',
      'Payé (DZ)',
      'Monnaie (DZ)',
      'Paiement',
    ]);

    // ═══ Données ═══
    double grandTotal = 0;
    double totalPaid = 0;
    double totalChange = 0;

    for (final sale in sales) {
      grandTotal += sale.totalAmount;
      totalPaid += sale.amountPaid;
      totalChange += sale.change;

      rows.add([
        '#${sale.id.substring(sale.id.length - 6)}',
        sale.formattedDate,
        sale.formattedTime,
        sale.cashierName,
        sale.totalItems,
        sale.items.length,
        sale.totalAmount,
        sale.amountPaid,
        sale.change,
        _paymentLabel(sale.paymentMethod),
      ]);
    }

    // ═══ Ligne vide ═══
    rows.add([]);

    // ═══ Ligne totaux ═══
    rows.add([
      '',
      '',
      '',
      '',
      '',
      '',
      'TOTAL GÉNÉRAL',
      '',
      '',
      '',
    ]);

    rows.add([
      '',
      '',
      '',
      '',
      sales.length, // Nombre de tickets
      '',
      grandTotal,
      totalPaid,
      totalChange,
      '',
    ]);

    return rows;
  }

  // =============================================
  //    DONNÉES DÉTAILS ARTICLES
  // =============================================

  List<List<dynamic>> _buildDetailData(List<SaleModel> sales) {
    final rows = <List<dynamic>>[];

    // ═══ En-têtes ═══
    rows.add([
      'N° Ticket',
      'Date',
      'Heure',
      'Caissier',
      'N° Ligne',
      'Article',
      'Qté',
      'Prix Unitaire (DZ)',
      'Montant (DZ)',
    ]);

    // ═══ Données ═══
    for (final sale in sales) {
      for (int j = 0; j < sale.items.length; j++) {
        final item = sale.items[j];
        rows.add([
          '#${sale.id.substring(sale.id.length - 6)}',
          sale.formattedDate,
          sale.formattedTime,
          sale.cashierName,
          j + 1,
          item.product.name,
          item.quantity,
          item.product.price,
          item.totalPrice,
        ]);
      }
    }

    return rows;
  }

  // =============================================
  //    DONNÉES STATISTIQUES
  // =============================================

  List<List<dynamic>> _buildStatsData(List<SaleModel> sales) {
    final rows = <List<dynamic>>[];

    // Calculs
    double grandTotal = 0;
    double totalCash = 0;
    double totalMobile = 0;
    double totalCard = 0;
    int cashCount = 0;
    int mobileCount = 0;
    int cardCount = 0;
    int totalItems = 0;

    // Compter les articles les plus vendus
    final Map<String, int> articleCount = {};
    final Map<String, double> articleRevenue = {};

    for (final sale in sales) {
      grandTotal += sale.totalAmount;
      totalItems += sale.totalItems;

      switch (sale.paymentMethod) {
        case 'cash':
          totalCash += sale.totalAmount;
          cashCount++;
          break;
        case 'mobile':
          totalMobile += sale.totalAmount;
          mobileCount++;
          break;
        case 'card':
          totalCard += sale.totalAmount;
          cardCount++;
          break;
        default:
          totalCash += sale.totalAmount;
          cashCount++;
      }

      for (final item in sale.items) {
        final name = item.product.name;
        articleCount[name] = (articleCount[name] ?? 0) + item.quantity;
        articleRevenue[name] =
            (articleRevenue[name] ?? 0) + item.totalPrice;
      }
    }

    // ═══ Titre ═══
    rows.add(['📊 STATISTIQUES DE VENTES']);
    rows.add([]);

    // ═══ Résumé général ═══
    rows.add(['📋 RÉSUMÉ GÉNÉRAL']);
    rows.add(['Indicateur', 'Valeur']);
    rows.add(['Nombre de tickets', sales.length]);
    rows.add(['Nombre total d\'articles', totalItems]);
    rows.add(['Chiffre d\'affaires total', grandTotal]);
    rows.add([
      'Moyenne par ticket',
      sales.isNotEmpty ? grandTotal / sales.length : 0
    ]);
    rows.add([]);

    // ═══ Paiements ═══
    rows.add(['💳 RÉPARTITION DES PAIEMENTS']);
    rows.add(['Méthode', 'Nombre', 'Montant', 'Pourcentage']);
    rows.add([
      'Espèces',
      cashCount,
      totalCash,
      sales.isNotEmpty
          ? '${(cashCount / sales.length * 100).toStringAsFixed(1)}%'
          : '0%'
    ]);
    rows.add([
      'Mobile',
      mobileCount,
      totalMobile,
      sales.isNotEmpty
          ? '${(mobileCount / sales.length * 100).toStringAsFixed(1)}%'
          : '0%'
    ]);
    rows.add([
      'Carte',
      cardCount,
      totalCard,
      sales.isNotEmpty
          ? '${(cardCount / sales.length * 100).toStringAsFixed(1)}%'
          : '0%'
    ]);
    rows.add([]);

    // ═══ Top articles ═══
    rows.add(['🏆 TOP ARTICLES LES PLUS VENDUS']);
    rows.add(['Article', 'Quantité vendue', 'Revenu total']);

    // Trier par quantité
    final sortedArticles = articleCount.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    for (int i = 0; i < sortedArticles.length && i < 15; i++) {
      final entry = sortedArticles[i];
      rows.add([
        entry.key,
        entry.value,
        articleRevenue[entry.key] ?? 0,
      ]);
    }

    return rows;
  }

  // =============================================
  //    RENOMMER UNE FEUILLE
  // =============================================

  Future<void> _renameSheet(
    String spreadsheetId,
    int sheetId,
    String newName,
  ) async {
    final updateRequest = UpdateSheetPropertiesRequest()
      ..properties = (SheetProperties()
        ..sheetId = sheetId
        ..title = newName)
      ..fields = 'title';

    await _sheetsApi!.spreadsheets.batchUpdate(
      BatchUpdateSpreadsheetRequest()
        ..requests = [Request()..updateSheetProperties = updateRequest],
      spreadsheetId,
    );
  }

  // =============================================
  //    MISE EN FORME COMPLÈTE
  // =============================================

  Future<void> _applyFormatting({
    required String spreadsheetId,
    required int summarySheetId,
    required int detailSheetId,
    required int statsSheetId,
    required List<SaleModel> sales,
  }) async {
    final requests = <Request>[];

    // ═══════════════════════════════════
    //    FEUILLE RÉSUMÉ
    // ═══════════════════════════════════

    // En-tête bleu foncé + blanc + gras
    requests.add(_createHeaderStyle(
      sheetId: summarySheetId,
      rowIndex: 0,
      endColumnIndex: 10,
    ));

    // Largeur automatique colonnes
    requests.add(_autoResizeColumns(
      sheetId: summarySheetId,
      startCol: 0,
      endCol: 9,
    ));

    // Ligne total en gras avec fond
    final totalRowIndex = sales.length + 3;
    requests.add(_createTotalStyle(
      sheetId: summarySheetId,
      rowIndex: totalRowIndex,
      endColumnIndex: 10,
    ));

    // Figer la première ligne (en-têtes)
    requests.add(_freezeRow(
      sheetId: summarySheetId,
      rowCount: 1,
    ));

    // ═══════════════════════════════════
    //    FEUILLE DÉTAILS
    // ═══════════════════════════════════

    requests.add(_createHeaderStyle(
      sheetId: detailSheetId,
      rowIndex: 0,
      endColumnIndex: 9,
    ));

    requests.add(_autoResizeColumns(
      sheetId: detailSheetId,
      startCol: 0,
      endCol: 8,
    ));

    requests.add(_freezeRow(
      sheetId: detailSheetId,
      rowCount: 1,
    ));

    // ═══════════════════════════════════
    //    FEUILLE STATISTIQUES
    // ═══════════════════════════════════

    // Titre principal (ligne 0)
    requests.add(_createSectionTitle(
      sheetId: statsSheetId,
      rowIndex: 0,
      endColumnIndex: 4,
    ));

    // Sous-titre Résumé (ligne 2)
    requests.add(_createSubTitle(
      sheetId: statsSheetId,
      rowIndex: 2,
      endColumnIndex: 4,
    ));

    // En-tête tableau résumé (ligne 3)
    requests.add(_createHeaderStyle(
      sheetId: statsSheetId,
      rowIndex: 3,
      endColumnIndex: 2,
    ));

    // Sous-titre Paiements (ligne 10)
    requests.add(_createSubTitle(
      sheetId: statsSheetId,
      rowIndex: 10,
      endColumnIndex: 4,
    ));

    // En-tête tableau paiements (ligne 11)
    requests.add(_createHeaderStyle(
      sheetId: statsSheetId,
      rowIndex: 11,
      endColumnIndex: 4,
    ));

    // Sous-titre Top articles (ligne 17)
    requests.add(_createSubTitle(
      sheetId: statsSheetId,
      rowIndex: 17,
      endColumnIndex: 4,
    ));

    // En-tête tableau top articles (ligne 18)
    requests.add(_createHeaderStyle(
      sheetId: statsSheetId,
      rowIndex: 18,
      endColumnIndex: 3,
    ));

    // Largeur colonnes stats
    requests.add(_autoResizeColumns(
      sheetId: statsSheetId,
      startCol: 0,
      endCol: 3,
    ));

    // Figer
    requests.add(_freezeRow(
      sheetId: statsSheetId,
      rowCount: 1,
    ));

    // ═══════════════════════════════════
    //    ENVOYER TOUTES LES REQUÊTES
    // ═══════════════════════════════════

    try {
      await _sheetsApi!.spreadsheets.batchUpdate(
        BatchUpdateSpreadsheetRequest()..requests = requests,
        spreadsheetId,
      );
    } catch (e) {
      debugPrint('⚠️ Erreur mise en forme (non critique): $e');
    }
  }

  // ═══════════════════════════════════════
  //    STYLES RÉUTILISABLES
  // ═══════════════════════════════════════

  /// Style en-tête : fond bleu foncé, texte blanc, gras, centré
  Request _createHeaderStyle({
    required int sheetId,
    required int rowIndex,
    required int endColumnIndex,
  }) {
    return Request()
      ..repeatCell = (RepeatCellRequest()
        ..range = (GridRange()
          ..sheetId = sheetId
          ..startRowIndex = rowIndex
          ..endRowIndex = rowIndex + 1
          ..startColumnIndex = 0
          ..endColumnIndex = endColumnIndex)
        ..cell = (CellData()
          ..userEnteredFormat = (CellFormat()
            ..backgroundColor = const Color()
              ..red = 0.1
              ..green = 0.14
              ..blue = 0.49
            ..textFormat = (TextFormat()
              ..foregroundColor = const Color()
                ..red = 1.0
                ..green = 1.0
                ..blue = 1.0
              ..bold = true
              ..fontSize = 11)
            ..horizontalAlignment = 'CENTER'
            ..verticalAlignment = 'MIDDLE'))
        ..fields =
            'userEnteredFormat(backgroundColor,textFormat,horizontalAlignment,verticalAlignment)');
  }

  /// Style ligne total : fond gris clair, gras
  Request _createTotalStyle({
    required int sheetId,
    required int rowIndex,
    required int endColumnIndex,
  }) {
    return Request()
      ..repeatCell = (RepeatCellRequest()
        ..range = (GridRange()
          ..sheetId = sheetId
          ..startRowIndex = rowIndex
          ..endRowIndex = rowIndex + 1
          ..startColumnIndex = 0
          ..endColumnIndex = endColumnIndex)
        ..cell = (CellData()
          ..userEnteredFormat = (CellFormat()
            ..backgroundColor = const Color()
              ..red = 0.91
              ..green = 0.92
              ..blue = 0.96
            ..textFormat = (TextFormat()
              ..bold = true
              ..fontSize = 12)
            ..horizontalAlignment = 'RIGHT'))
        ..fields =
            'userEnteredFormat(backgroundColor,textFormat,horizontalAlignment)');
  }

  /// Titre de section : fond vert, texte blanc, gras, taille 14
  Request _createSectionTitle({
    required int sheetId,
    required int rowIndex,
    required int endColumnIndex,
  }) {
    return Request()
      ..repeatCell = (RepeatCellRequest()
        ..range = (GridRange()
          ..sheetId = sheetId
          ..startRowIndex = rowIndex
          ..endRowIndex = rowIndex + 1
          ..startColumnIndex = 0
          ..endColumnIndex = endColumnIndex)
        ..cell = (CellData()
          ..userEnteredFormat = (CellFormat()
            ..backgroundColor = const Color()
              ..red = 0.06
              ..green = 0.52
              ..blue = 0.25
            ..textFormat = (TextFormat()
              ..foregroundColor = const Color()
                ..red = 1.0
                ..green = 1.0
                ..blue = 1.0
              ..bold = true
              ..fontSize = 14)))
        ..fields =
            'userEnteredFormat(backgroundColor,textFormat)');
  }

  /// Sous-titre : fond bleu clair, gras, taille 12
  Request _createSubTitle({
    required int sheetId,
    required int rowIndex,
    required int endColumnIndex,
  }) {
    return Request()
      ..repeatCell = (RepeatCellRequest()
        ..range = (GridRange()
          ..sheetId = sheetId
          ..startRowIndex = rowIndex
          ..endRowIndex = rowIndex + 1
          ..startColumnIndex = 0
          ..endColumnIndex = endColumnIndex)
        ..cell = (CellData()
          ..userEnteredFormat = (CellFormat()
            ..backgroundColor = const Color()
              ..red = 0.85
              ..green = 0.91
              ..blue = 1.0
            ..textFormat = (TextFormat()
              ..bold = true
              ..fontSize = 12
              ..foregroundColor = const Color()
                ..red = 0.06
                ..green = 0.14
                ..blue = 0.39)))
        ..fields =
            'userEnteredFormat(backgroundColor,textFormat)');
  }

  /// Redimensionner automatiquement les colonnes
  Request _autoResizeColumns({
    required int sheetId,
    required int startCol,
    required int endCol,
  }) {
    return Request()
      ..autoResizeDimensions = (AutoResizeDimensionsRequest()
        ..dimensions = (DimensionRange()
          ..sheetId = sheetId
          ..dimension = 'COLUMNS'
          ..startIndex = startCol
          ..endIndex = endCol));
  }

  /// Figer les premières lignes
  Request _freezeRow({
    required int sheetId,
    required int rowCount,
  }) {
    return Request()
      ..updateSheetProperties = (UpdateSheetPropertiesRequest()
        ..properties = (SheetProperties()
          ..sheetId = sheetId
          ..gridProperties = (GridProperties()
            ..frozenRowCount = rowCount))
        ..fields = 'gridProperties.frozenRowCount');
  }

  // =============================================
  //    LABEL PAIEMENT
  // =============================================

  String _paymentLabel(String method) {
    switch (method) {
      case 'cash':
        return 'Espèces';
      case 'mobile':
        return 'Mobile';
      case 'card':
        return 'Carte';
      default:
        return 'Espèces';
    }
  }
}