import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'services/settings_service.dart';
import 'services/backup_service.dart';

class OtherSettingsScreen extends StatefulWidget {
  const OtherSettingsScreen({super.key});

  @override
  State<OtherSettingsScreen> createState() => _OtherSettingsScreenState();
}

class _OtherSettingsScreenState extends State<OtherSettingsScreen> {
  bool _isVenteRapideEnabled = false;
  bool _isLoading = true;
  bool _isBackingUp = false;
  bool _isRestoring = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final enabled = await SettingsService.isVenteRapideEnabled().timeout(const Duration(seconds: 3), onTimeout: () => false);
      if (mounted) {
        setState(() {
          _isVenteRapideEnabled = enabled;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Erreur chargement: $e")));
      }
    }
  }

  Future<void> _toggleVenteRapide(bool value) async {
    setState(() {
      _isVenteRapideEnabled = value;
    });
    await SettingsService.setVenteRapideEnabled(value);
  }

  Future<void> _performBackup() async {
    setState(() => _isBackingUp = true);
    try {
      final path = await BackupService.backupDatabases();
      if (mounted) {
        setState(() => _isBackingUp = false);
        if (path != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("✅ Sauvegarde réussie !\n$path"),
              backgroundColor: Colors.green[700],
              duration: const Duration(seconds: 4),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("❌ Échec de la sauvegarde. Vérifiez les permissions."),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isBackingUp = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Erreur: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _performRestore() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
        dialogTitle: 'Sélectionner une sauvegarde',
      );

      if (result == null || result.files.single.path == null) return;

      final filePath = result.files.single.path!;

      // Confirm before restoring
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("⚠️ Restauration"),
          content: const Text(
            "Cette action va remplacer toutes les données actuelles par les données de la sauvegarde.\n\nÊtes-vous sûr de vouloir continuer ?",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Annuler"),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[800]),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text("Restaurer", style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      setState(() => _isRestoring = true);

      final success = await BackupService.restoreDatabases(filePath);

      if (mounted) {
        setState(() => _isRestoring = false);
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("✅ Restauration réussie ! Redémarrez l'application pour appliquer les changements."),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 5),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("❌ Échec de la restauration."),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isRestoring = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Erreur: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text("Autres Paramètres", style: TextStyle(fontSize: 18)),
        backgroundColor: const Color(0xFF1E2329),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                // Vente Rapide Section
                _buildCard(
                  children: [
                    SwitchListTile(
                      title: const Text(
                        "Vente Rapide",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: const Text(
                        "Activer le mode de vente rapide",
                        style: TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                      value: _isVenteRapideEnabled,
                      onChanged: _toggleVenteRapide,
                      activeColor: Colors.blue[800],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Backup & Restore Section
                _buildCard(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Row(
                        children: [
                          Icon(Icons.backup, color: Color(0xFF1E2329), size: 22),
                          SizedBox(width: 10),
                          Text(
                            "Sauvegarde & Restauration",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E2329),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isBackingUp ? null : _performBackup,
                              icon: _isBackingUp
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.cloud_upload, color: Colors.white),
                              label: Text(
                                _isBackingUp ? "En cours..." : "Sauvegarde",
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2E7D32),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isRestoring ? null : _performRestore,
                              icon: _isRestoring
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.cloud_download, color: Colors.white),
                              label: Text(
                                _isRestoring ? "En cours..." : "Restaurer",
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE65100),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Text(
                        "La sauvegarde sera enregistrée dans le dossier Téléchargements.",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildCard({required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 5,
            spreadRadius: 1,
            offset: const Offset(0, 2),
          )
        ],
      ),
      child: Column(children: children),
    );
  }
}
