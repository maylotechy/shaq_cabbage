import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../services/history_service.dart';
import '../models/scan_history.dart';
import 'result_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _apiService = ApiService();
  final HistoryService _historyService = HistoryService();
  final ImagePicker _picker = ImagePicker();
  
  List<ScanHistory> _history = [];
  bool _isLoading = false;
  bool _isServerOnline = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _checkServerStatus();
  }

  Future<void> _checkServerStatus() async {
    final online = await _apiService.checkStatus();
    if (mounted) {
      setState(() => _isServerOnline = online);
    }
  }

  Future<void> _loadHistory() async {
    final history = await _historyService.getHistory();
    setState(() => _history = history);
  }

  Future<void> _processImage(ImageSource source) async {
    final XFile? image = await _picker.pickImage(source: source);
    if (image == null) return;

    setState(() => _isLoading = true);

    try {
      final file = File(image.path);
      final result = await _apiService.predictDisease(file);

      final scan = ScanHistory(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        imagePath: image.path,
        disease: result['disease'],
        confidence: result['confidence'],
        treatment: result['treatment'],
        date: DateTime.now(),
      );

      await _historyService.saveScan(scan);
      await _loadHistory();

      if (!mounted) return;
      
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ResultScreen(
                  image: file,
                  disease: scan.disease,
                  confidence: scan.confidence,
                  treatment: scan.treatment,
                  isNewScan: true,
                ),
              ),
            );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            expandedHeight: 200,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                'Cabbage Doctor',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colorScheme.primaryContainer, colorScheme.surface],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Opacity(
                  opacity: 0.1,
                  child: Icon(Icons.eco, size: 150, color: colorScheme.primary),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Analyze your cabbage crop',
                        style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w500),
                      ),
                      GestureDetector(
                        onTap: _checkServerStatus,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _isServerOnline ? Colors.green[50] : Colors.red[50],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _isServerOnline ? Colors.green[200]! : Colors.red[200]!),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 4,
                                backgroundColor: _isServerOnline ? Colors.green : Colors.red,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _isServerOnline ? 'Server Online' : 'Server Offline',
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  color: _isServerOnline ? Colors.green[700] : Colors.red[700],
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: _ActionCard(
                          title: 'Camera',
                          icon: Icons.camera_alt_rounded,
                          color: _isServerOnline ? Colors.green[600]! : Colors.grey,
                          onTap: _isServerOnline ? () => _processImage(ImageSource.camera) : () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please start the backend server first.')),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _ActionCard(
                          title: 'Gallery',
                          icon: Icons.photo_library_rounded,
                          color: _isServerOnline ? Colors.blue[600]! : Colors.grey,
                          onTap: _isServerOnline ? () => _processImage(ImageSource.gallery) : () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please start the backend server first.')),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 40),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Recent Scans',
                        style: GoogleFonts.outfit(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_history.isNotEmpty)
                        TextButton(
                          onPressed: () async {
                            await _historyService.clearHistory();
                            _loadHistory();
                          },
                          child: const Text('Clear All'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          if (_isLoading)
            const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )
          else if (_history.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.history_rounded, size: 64, color: Colors.grey[300]),
                    const SizedBox(height: 16),
                    Text(
                      'No history yet',
                      style: GoogleFonts.outfit(color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverFillRemaining(
              child: RefreshIndicator(
                onRefresh: () async {
                  await _loadHistory();
                  await _checkServerStatus();
                },
                child: ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 20),
                  itemCount: _history.length,
                  itemBuilder: (context, index) {
                    final scan = _history[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      child: Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: Colors.grey[200]!),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(12),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(scan.imagePath),
                              width: 60,
                              height: 60,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(color: Colors.grey[200], width: 60, height: 60),
                            ),
                          ),
                          title: Text(
                            scan.disease.replaceAll('_', ' '),
                            style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            DateFormat('MMM dd, yyyy • hh:mm a').format(scan.date),
                            style: GoogleFonts.outfit(fontSize: 12),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green[50],
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${(scan.confidence * 100).toStringAsFixed(2)}%',
                              style: GoogleFonts.outfit(
                                color: Colors.green[700],
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ResultScreen(
                                  image: File(scan.imagePath),
                                  disease: scan.disease,
                                  confidence: scan.confidence,
                                  treatment: scan.treatment,
                                  isNewScan: false,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 12),
            Text(
              title,
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
