import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/google_sheets_service.dart';
import '../models/sale_model.dart';

class ExportGoogleSheetsButton extends StatefulWidget {
  final List<SaleModel> sales;
  final String? dateRange;

  const ExportGoogleSheetsButton({
    super.key,
    required this.sales,
    this.dateRange,
  });

  @override
  State<ExportGoogleSheetsButton> createState() =>
      _ExportGoogleSheetsButtonState();
}

class _ExportGoogleSheetsButtonState extends State<ExportGoogleSheetsButton> {
  final _sheetsService = GoogleSheetsService();
  bool _isLoading = false;
  String _status = '';

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ═══ TITRE ═══
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.table_chart_rounded,
                    color: Colors.green.shade700,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Google Sheets',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade800,
                        ),
                      ),
                      Text(
                        'Exporter dans un tableur en ligne',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ═══ STATUT CONNEXION ═══
            if (_sheetsService.isSignedIn) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      color: Colors.green.shade600,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Connecté: ${_sheetsService.userEmail ?? _sheetsService.userName}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.green.shade700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    GestureDetector(
                      onTap: () async {
                        await _sheetsService.signOut();
                        setState(() {});
                      },
                      child: Text(
                        'Déconnecter',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.red.shade400,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ═══ INFO DONNÉES ═══
            const SizedBox(height: 12),
            Row(
              children: [
                _infoChip(
                    Icons.receipt_long, '${widget.sales.length} tickets'),
                const SizedBox(width: 8),
                _infoChip(
                    Icons.shopping_cart,
                    '${_totalItems} articles'),
              ],
            ),

            // ═══ STATUT EXPORT ═══
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: _status.startsWith('✅')
                      ? Colors.green.shade50
                      : _status.startsWith('❌')
                          ? Colors.red.shade50
                          : Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    if (_isLoading)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    if (_isLoading) const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _status,
                        style: TextStyle(
                          fontSize: 12,
                          color: _status.startsWith('✅')
                              ? Colors.green.shade700
                              : _status.startsWith('❌')
                                  ? Colors.red.shade700
                                  : Colors.blue.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ═══ BOUTON EXPORTER ═══
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _isLoading ? null : _exportToGoogleSheets,
                icon: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_rounded,
                        color: Colors.white),
                label: Text(
                  _isLoading
                      ? 'Export en cours...'
                      : 'Exporter vers Google Sheets',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  disabledBackgroundColor: Colors.green.shade300,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════
  //    CHIP INFO
  // ═══════════════════════════════════════

  Widget _infoChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.grey.shade600),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════
  //    CALCUL TOTAL ARTICLES
  // ═══════════════════════════════════════

  int get _totalItems {
    int total = 0;
    for (final sale in widget.sales) {
      total += sale.totalItems;
    }
    return total;
  }

  // ═══════════════════════════════════════
  //    EXPORTER
  // ═══════════════════════════════════════

  Future<void> _exportToGoogleSheets() async {
    if (widget.sales.isEmpty) {
      setState(() {
        _status = '❌ Aucune vente à exporter';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _status = '🔐 Connexion à Google...';
    });

    try {
      // Générer le titre
      final now = DateTime.now();
      final dateStr =
          '${now.day.toString().padLeft(2, '0')}/'
          '${now.month.toString().padLeft(2, '0')}/'
          '${now.year}';
      final title = widget.dateRange != null
          ? '📊 Ventes ${widget.dateRange} - $dateStr'
          : '📊 Ventes du $dateStr - ${now.hour}h${now.minute.toString().padLeft(2, '0')}';

      setState(() {
        _status = '📊 Création du tableur...';
      });

      final url = await _sheetsService.exportSalesToGoogleSheets(
        sales: widget.sales,
        title: title,
      );

      if (!mounted) return;

      if (url != null) {
        setState(() {
          _status = '✅ Exporté avec succès!';
        });

        // Afficher le dialog de succès
        _showSuccessDialog(url);
      } else {
        setState(() {
          _status = '❌ Connexion annulée';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = '❌ Erreur: ${e.toString()}';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ═══════════════════════════════════════
  //    DIALOG SUCCÈS
  // ═══════════════════════════════════════

  void _showSuccessDialog(String url) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade600, size: 28),
            const SizedBox(width: 10),
            const Text('Export réussi!'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Vos ventes ont été exportées dans Google Sheets avec 3 feuilles :',
            ),
            const SizedBox(height: 12),
            _bulletPoint('📋 Résumé des ventes'),
            _bulletPoint('📦 Détails des articles'),
            _bulletPoint('📊 Statistiques'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.link, size: 16, color: Colors.grey.shade600),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      url,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.blue.shade700,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _openUrl(url);
            },
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Ouvrir'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bulletPoint(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          const Text('  •  '),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}