import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/sale_model.dart';

class ExportService {
  // =============================================
  //    SINGLETON
  // =============================================

  static final ExportService _instance = ExportService._internal();
  factory ExportService() => _instance;
  ExportService._internal();

  // =============================================
  //    EXPORTER VERS EXCEL (.xlsx)
  //    Avec détails de chaque ticket
  // =============================================

  Future<String?> exportToExcel({
    required List<SaleModel> sales,
    required String fileName,
  }) async {
    try {
      final excel = Excel.createExcel();

      // ═══════════════════════════════════
      //    FEUILLE 1 : RÉSUMÉ DES VENTES
      // ═══════════════════════════════════

      final summarySheet = excel['Résumé Ventes'];

      // Style en-tête
      final headerStyle = CellStyle(
        bold: true,
        backgroundColorHex: ExcelColor.fromHexString('#1A237E'),
        fontColorHex: ExcelColor.white,
        horizontalAlign: HorizontalAlign.Center,
        fontSize: 12,
      );

      // Style cellule
      final cellStyle = CellStyle(
        fontSize: 11,
        horizontalAlign: HorizontalAlign.Left,
      );

      // Style montant
      final amountStyle = CellStyle(
        fontSize: 11,
        horizontalAlign: HorizontalAlign.Right,
        bold: true,
      );

      // En-têtes
      final headers = [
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
      ];

      for (int i = 0; i < headers.length; i++) {
        final cell = summarySheet.cell(
            CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
        cell.value = TextCellValue(headers[i]);
        cell.cellStyle = headerStyle;
      }

      // Données
      double grandTotal = 0;
      for (int i = 0; i < sales.length; i++) {
        final sale = sales[i];
        final row = i + 1;
        grandTotal += sale.totalAmount;

        final data = [
          '#${sale.id.substring(sale.id.length - 6)}',
          sale.formattedDate,
          sale.formattedTime,
          sale.cashierName,
          sale.totalItems.toString(),
          sale.items.length.toString(),
          sale.totalAmount.toStringAsFixed(0),
          sale.amountPaid.toStringAsFixed(0),
          sale.change.toStringAsFixed(0),
          _paymentLabel(sale.paymentMethod),
        ];

        for (int j = 0; j < data.length; j++) {
          final cell = summarySheet.cell(
              CellIndex.indexByColumnRow(columnIndex: j, rowIndex: row));
          cell.value = TextCellValue(data[j]);
          cell.cellStyle = j >= 6 ? amountStyle : cellStyle;
        }
      }

      // Ligne total
      final totalRow = sales.length + 2;
      summarySheet
          .cell(CellIndex.indexByColumnRow(
              columnIndex: 5, rowIndex: totalRow))
          .value = TextCellValue('TOTAL:');
      summarySheet
          .cell(CellIndex.indexByColumnRow(
              columnIndex: 5, rowIndex: totalRow))
          .cellStyle = CellStyle(bold: true, fontSize: 12);

      final totalCell = summarySheet.cell(
          CellIndex.indexByColumnRow(
              columnIndex: 6, rowIndex: totalRow));
      totalCell.value = TextCellValue(grandTotal.toStringAsFixed(0));
      totalCell.cellStyle = CellStyle(
        bold: true,
        fontSize: 13,
        horizontalAlign: HorizontalAlign.Right,
        backgroundColorHex: ExcelColor.fromHexString('#E8EAF6'),
      );

      // Ajuster largeurs colonnes
      summarySheet.setColumnWidth(0, 14);
      summarySheet.setColumnWidth(1, 14);
      summarySheet.setColumnWidth(2, 10);
      summarySheet.setColumnWidth(3, 18);
      summarySheet.setColumnWidth(4, 14);
      summarySheet.setColumnWidth(5, 12);
      summarySheet.setColumnWidth(6, 14);
      summarySheet.setColumnWidth(7, 14);
      summarySheet.setColumnWidth(8, 14);
      summarySheet.setColumnWidth(9, 14);

      // ═══════════════════════════════════
      //    FEUILLE 2 : DÉTAILS ARTICLES
      // ═══════════════════════════════════

      final detailsSheet = excel['Détails Articles'];

      final detailHeaders = [
        'N° Ticket',
        'Date',
        'Caissier',
        'N° Ligne',
        'Article',
        'Qté',
        'Prix Unitaire (DZ)',
        'Montant (DZ)',
      ];

      for (int i = 0; i < detailHeaders.length; i++) {
        final cell = detailsSheet.cell(
            CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
        cell.value = TextCellValue(detailHeaders[i]);
        cell.cellStyle = headerStyle;
      }

      int detailRow = 1;
      for (final sale in sales) {
        for (int j = 0; j < sale.items.length; j++) {
          final item = sale.items[j];

          final data = [
            '#${sale.id.substring(sale.id.length - 6)}',
            sale.formattedDate,
            sale.cashierName,
            '${j + 1}',
            item.product.name,
            item.quantity.toString(),
            item.product.price.toStringAsFixed(0),
            item.totalPrice.toStringAsFixed(0),
          ];

          for (int k = 0; k < data.length; k++) {
            final cell = detailsSheet.cell(
                CellIndex.indexByColumnRow(
                    columnIndex: k, rowIndex: detailRow));
            cell.value = TextCellValue(data[k]);
            cell.cellStyle = k >= 6 ? amountStyle : cellStyle;
          }
          detailRow++;
        }
      }

      // Ajuster largeurs
      detailsSheet.setColumnWidth(0, 14);
      detailsSheet.setColumnWidth(1, 14);
      detailsSheet.setColumnWidth(2, 18);
      detailsSheet.setColumnWidth(3, 10);
      detailsSheet.setColumnWidth(4, 30);
      detailsSheet.setColumnWidth(5, 8);
      detailsSheet.setColumnWidth(6, 18);
      detailsSheet.setColumnWidth(7, 16);

      // Supprimer la feuille par défaut
      if (excel.sheets.containsKey('Sheet1')) {
        excel.delete('Sheet1');
      }

      // Sauvegarder le fichier
      final directory = await getApplicationDocumentsDirectory();
      final filePath = '${directory.path}/$fileName.xlsx';
      final fileBytes = excel.save();

      if (fileBytes != null) {
        final file = File(filePath);
        await file.writeAsBytes(fileBytes);
        debugPrint('Excel sauvegardé: $filePath');
        return filePath;
      }

      return null;
    } catch (e) {
      debugPrint('Erreur export Excel: $e');
      rethrow;
    }
  }

  // =============================================
  //    PARTAGER LE FICHIER EXCEL
  // =============================================

  Future<void> shareExcelFile(String filePath) async {
    try {
      await Share.shareXFiles(
        [XFile(filePath)],
        text: '📊 Historique des ventes - Ma Caisse',
        subject: 'Export Ventes',
      );
    } catch (e) {
      debugPrint('Erreur partage: $e');
      rethrow;
    }
  }

  // =============================================
  //    EXPORTER POUR GOOGLE SHEETS (CSV)
  //    Séparateur = tabulation pour import
  //    direct dans Google Sheets
  // =============================================

  Future<String> exportToCSV({
    required List<SaleModel> sales,
    required String fileName,
  }) async {
    try {
      final buffer = StringBuffer();

      // ═══ EN-TÊTE UTF-8 BOM (pour Excel/Sheets) ═══
      buffer.write('\uFEFF');

      // ═══ FEUILLE 1 : RÉSUMÉ ═══
      // Utiliser TAB comme séparateur (meilleur pour Google Sheets)
      const sep = '\t';

      buffer.writeln('=== RÉSUMÉ DES VENTES ===');
      buffer.writeln(
          'N° Ticket${sep}Date${sep}Heure${sep}Caissier${sep}'
          'Nb Articles${sep}Nb Lignes${sep}Total (DZ)${sep}'
          'Payé (DZ)${sep}Monnaie (DZ)${sep}Paiement');

      double grandTotal = 0;
      for (final sale in sales) {
        grandTotal += sale.totalAmount;
        buffer.writeln(
            '#${sale.id.substring(sale.id.length - 6)}$sep'
            '${sale.formattedDate}$sep'
            '${sale.formattedTime}$sep'
            '${sale.cashierName}$sep'
            '${sale.totalItems}$sep'
            '${sale.items.length}$sep'
            '${sale.totalAmount.toStringAsFixed(0)}$sep'
            '${sale.amountPaid.toStringAsFixed(0)}$sep'
            '${sale.change.toStringAsFixed(0)}$sep'
            '${_paymentLabel(sale.paymentMethod)}');
      }

      buffer.writeln('');
      buffer.writeln('TOTAL${sep}${grandTotal.toStringAsFixed(0)} DZ');
      buffer.writeln('');
      buffer.writeln('');

      // ═══ FEUILLE 2 : DÉTAILS ═══
      buffer.writeln('=== DÉTAILS DES ARTICLES ===');
      buffer.writeln(
          'N° Ticket${sep}Date${sep}Caissier${sep}N° Ligne${sep}'
          'Article${sep}Qté${sep}Prix Unitaire (DZ)${sep}Montant (DZ)');

      for (final sale in sales) {
        for (int j = 0; j < sale.items.length; j++) {
          final item = sale.items[j];
          buffer.writeln(
              '#${sale.id.substring(sale.id.length - 6)}$sep'
              '${sale.formattedDate}$sep'
              '${sale.cashierName}$sep'
              '${j + 1}$sep'
              '${item.product.name}$sep'
              '${item.quantity}$sep'
              '${item.product.price.toStringAsFixed(0)}$sep'
              '${item.totalPrice.toStringAsFixed(0)}');
        }
      }

      // Sauvegarder le CSV
      final directory = await getApplicationDocumentsDirectory();
      final filePath = '${directory.path}/$fileName.csv';
      final file = File(filePath);

      // ✅ CORRIGÉ : import dart:convert ajouté → utf8 reconnu
      await file.writeAsString(buffer.toString(), encoding: utf8);

      debugPrint('CSV sauvegardé: $filePath');
      return filePath;
    } catch (e) {
      debugPrint('Erreur export CSV: $e');
      rethrow;
    }
  }

  // =============================================
  //    PARTAGER LE CSV
  // =============================================

  Future<void> shareCSVFile(String filePath) async {
    try {
      await Share.shareXFiles(
        [XFile(filePath)],
        text: '📊 Historique des ventes (CSV) - '
            'Importez dans Google Sheets',
        subject: 'Export Ventes CSV',
      );
    } catch (e) {
      debugPrint('Erreur partage CSV: $e');
      rethrow;
    }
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