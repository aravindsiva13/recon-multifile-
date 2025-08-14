



import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'database_service.dart';
import 'filter_component.dart';
import 'filter_results_display.dart';
import 'services/export_service.dart';

// Custom Theme Data (matching reference)
class AppTheme {
  static const Color sage = Color(0xFF606C38); // Primary green
  static const Color darkGreen = Color(0xFF283618); // Dark accent
  static const Color cream = Color(0xFFFEFAE0); // Light background
  static const Color golden = Color(0xFFDDA15E); // Secondary accent
  static const Color bronze = Color(0xFFBC6C25); // Primary action
  static const Color accent = Color(0xFFDDA15E); // Accent color

  static ThemeData get theme => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: sage,
          brightness: Brightness.light,
          background: cream,
          surface: Colors.white,
          primary: sage,
          secondary: golden,
        ),
        scaffoldBackgroundColor: cream,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: darkGreen,
          titleTextStyle: TextStyle(
            color: darkGreen,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          color: Colors.white,
          shadowColor: darkGreen.withOpacity(0.1),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: bronze,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: sage,
            side: const BorderSide(color: golden),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: sage,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
}

class DataScreen extends StatefulWidget {
  const DataScreen({super.key});

  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> with TickerProviderStateMixin {
  bool _isLoading = false;
  List<dynamic> _reconData = [];
  List<dynamic> _filteredData = [];
  String _statusMessage = '';
  String _searchQuery = '';
  String _selectedFilter = 'All';
  int _currentPage = 0;
  final int _rowsPerPage = 100;

  // Animation controllers
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  FilterResults? _currentFilterResults;
  bool _isFilterInitialized = false;

  FilterResultsSummary? _currentFilterSummary;
  bool _isResultsExpanded = false;

  // Filter options
  final List<String> _filterOptions = [
    'All',
    'Payment Only',
    'Refund Only',
    'Mismatched',
    'Perfect Match'
  ];

  // Statistics
  Map<String, dynamic> _statistics = {};

  Map<String, bool> _copiedStates = {}; // Track copied states for animations
  Timer? _copyTimer;



ScrollController _headerScrollController = ScrollController();
ScrollController _dataScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadReconData();

    // Initialize animations
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeInOut,
    ));

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));

    // Start animations
    _fadeController.forward();
    _slideController.forward();
     _setupScrollSynchronization();
  }

  void _setupScrollSynchronization() {
  _headerScrollController.addListener(() {
    if (_dataScrollController.hasClients && _headerScrollController.hasClients) {
      _dataScrollController.jumpTo(_headerScrollController.offset);
    }
  });
  
  _dataScrollController.addListener(() {
    if (_headerScrollController.hasClients && _dataScrollController.hasClients) {
      _headerScrollController.jumpTo(_dataScrollController.offset);
    }
  });
}


  @override
  void dispose() {
    _copyTimer?.cancel();
    _fadeController.dispose();
    _slideController.dispose();
    _headerScrollController.dispose();
  _dataScrollController.dispose();
    super.dispose();
  }

  void _handleFilterChanged(FilterResults results) {
    if (mounted) {
      setState(() {
        _filteredData = results.filteredData;
        _currentFilterResults = results;
        _currentPage = 0; // Reset pagination
        _isFilterInitialized = true;

        _currentFilterSummary =
            FilterResultsSummary.fromData(results.filteredData);
      });
    }
  }

 
  Widget _buildColumnHeader(String text) {
    // Handle specific cases for VMS Money fields
    String displayText;
    if (text.toLowerCase().contains('vmsmoney payment')) {
      displayText = 'VMS\nMoney\nPayment';
    } else if (text.toLowerCase().contains('vmsmoney refund')) {
      displayText = 'VMS\nMoney\nRefund';
    } else {
      // Split by spaces and underscores, then join with newlines for other fields
      List<String> words = text
          .replaceAll('_', ' ')
          .split(' ')
          .where((word) => word.isNotEmpty)
          .map((word) => word.toLowerCase())
          .toList();
      displayText = words.join('\n');
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      constraints: const BoxConstraints(maxWidth: 80),
      child: Text(
        displayText,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: AppTheme.darkGreen,
          fontSize: 11,
          height: 1.1,
        ),
        textAlign: TextAlign.center,
        maxLines: 3, // Allow up to 3 lines
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Future<void> _loadReconData() async {
    setState(() {
      _isLoading = true;
      _statusMessage = 'Loading reconciliation data...';
    });

    try {
      final response = await DatabaseService.getReconSummary();
      if (response['status'] == 'success') {
        setState(() {
          _reconData = response['data'] ?? [];
          _filteredData = List.from(_reconData);
          _statusMessage =
              'Data loaded successfully (${_reconData.length} records)';
          _currentFilterSummary = FilterResultsSummary.fromData(_reconData);
        });

        _calculateStatistics();
        _applyFilters();
      } else {
        setState(() {
          _statusMessage = 'Failed to load data: ${response['error']}';
        });
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'Error loading data: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // MISSING METHOD: _performVerificationExport
  Future<void> _performVerificationExport({bool clearFilters = false}) async {
    try {
      List<dynamic> dataToExport;

      if (clearFilters) {
        // Export ALL data (unfiltered)
        dataToExport = _reconData;
        _showSnackBar('Exporting ALL ${_reconData.length} records...',
            isError: false);
      } else {
        // Export filtered data
        dataToExport = _filteredData;
        _showSnackBar('Exporting ${_filteredData.length} filtered records...',
            isError: false);
      }

      // Prepare data for export with exact database structure
      List<dynamic> exportData =
          ExportService.prepareDataForExport(dataToExport);

      // Export for verification
      String? filePath = await ExportService.exportForVerification(
          exportData, 'reconciliation_data');

      if (filePath != null) {
        _showSnackBar('✅ Verification export successful!', isError: false);
        _showVerificationSuccessDialog(filePath, dataToExport.length);
      } else {
        _showSnackBar('❌ Verification export failed', isError: true);
      }
    } catch (e) {
      _showSnackBar('❌ Export error: $e', isError: true);
    }
  }

  Future<void> _exportForVerification() async {
    try {
      // Check if we have data
      if (_reconData.isEmpty) {
        _showSnackBar('No data loaded from database', isError: true);
        return;
      }

      // Show filter status first
      // _showFilterStatusDialog();
    } catch (e) {
      _showSnackBar('❌ Export preparation error: $e', isError: true);
    }
  }

  
  // NEW: Show verification success dialog
  void _showVerificationSuccessDialog(String filePath, int exportedRows) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.verified_rounded, color: Colors.green),
              SizedBox(width: 8),
              Text('Verification Export Complete'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.withOpacity(0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('✅ Export Successful',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.green)),
                    const SizedBox(height: 8),
                    Text('• File: ${filePath.split('/').last}'),
                    Text('• Rows Exported: $exportedRows'),
                    Text('• Columns: 22 (matching database)'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('📋 Next Steps:',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text(
                  '1. Copy this file to your verification script folder'),
              const Text('2. Run: python data_verification.py'),
              const Text('3. Select this exported file for comparison'),
              const Text('4. Check the verification results'),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.golden.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                    '💡 Tip: Use "Share File" to transfer via WhatsApp/Email',
                    style:
                        TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
            OutlinedButton(
              onPressed: () {
                Navigator.of(context).pop();
                _showFileLocation(filePath);
              },
              child: const Text('Show Location'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                ExportService.shareFile(filePath, 'verification_export');
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.sage,
                foregroundColor: Colors.white,
              ),
              child: const Text('Share File'),
            ),
          ],
        );
      },
    );
  }

  void _showFileLocation(String filePath) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('File Location'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('File saved to:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.cream.withOpacity(0.5),
                borderRadius: BorderRadius.circular(4),
              ),
              child: SelectableText(filePath,
                  style:
                      const TextStyle(fontSize: 12, fontFamily: 'monospace')),
            ),
            const SizedBox(height: 16),
            const Text('To access this file:'),
            const Text('• Open File Manager'),
            const Text('• Navigate to Android/data/[your_app]/files/'),
            const Text('• Look for verification_reconciliation_data_*.csv'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCurrentData(String format) async {
    try {
      if (_filteredData.isEmpty) {
        _showSnackBar('No data to export', isError: true);
        return;
      }

      _showSnackBar('Preparing export...', isError: false);

      List<dynamic> exportData =
          ExportService.prepareDataForExport(_filteredData);

      String? filePath;
      String fileName = 'reconciliation_data';

      if (format.toLowerCase() == 'csv') {
        filePath = await ExportService.exportToCSV(exportData, fileName);
      } else if (format.toLowerCase() == 'json') {
        filePath = await ExportService.exportToJSON(exportData, fileName);
      }

      if (filePath != null) {
        _showSnackBar('✅ Export successful!', isError: false);
        _showExportDialog(filePath, fileName);
      } else {
        _showSnackBar('❌ Export failed', isError: true);
      }
    } catch (e) {
      _showSnackBar('❌ Export error: $e', isError: true);
    }
  }

  // EXISTING: Regular export dialog
  void _showExportDialog(String filePath, String fileName) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Export Successful'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('File saved: ${filePath.split('/').last}'),
              Text('Records: ${_filteredData.length}'),
              const SizedBox(height: 16),
              const Text('What would you like to do?'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                ExportService.shareFile(filePath, fileName);
              },
              child: const Text('Share File'),
            ),
          ],
        );
      },
    );
  }

  // UPDATED: SnackBar helper
  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : AppTheme.sage,
        duration: Duration(seconds: isError ? 4 : 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Calculate statistics from the data
  void _calculateStatistics() {
    if (_reconData.isEmpty) return;

    int totalTransactions = _reconData.length;
    double totalCloudAmount = 0;
    double totalGatewayAmount = 0;
    int perfectMatches = 0;
    int mismatches = 0;

    for (var record in _reconData) {
      // Calculate cloud total (including MRefund)
      double cloudPayment = _parseDouble(record['Cloud_Payment']);
      double cloudRefund = _parseDouble(record['Cloud_Refund']);
      double cloudMRefund = _parseDouble(record['Cloud_MRefund']);
      double cloudTotal = cloudPayment + cloudRefund + cloudMRefund;
      totalCloudAmount += cloudTotal;

      // Calculate gateway total
      double gatewayTotal = _parseDouble(record['Paytm_Payment']) +
          _parseDouble(record['Phonepe_Payment']) +
          _parseDouble(record['VMSMoney_Payment']) +
          _parseDouble(record['Card_Payment']) +
          _parseDouble(record['Sodexo_Payment']) +
          _parseDouble(record['HDFC_Payment']) +
          _parseDouble(record['CASH_Payment']) -
          _parseDouble(record['Paytm_Refund']) -
          _parseDouble(record['Phonepe_Refund']) -
          _parseDouble(record['VMSMoney_Refund']) -
          _parseDouble(record['Card_Refund']) -
          _parseDouble(record['Sodexo_Refund']) -
          _parseDouble(record['HDFC_Refund']);

      totalGatewayAmount += gatewayTotal;

      // Check for perfect match
      if ((cloudTotal - gatewayTotal).abs() < 0.01) {
        perfectMatches++;
      } else {
        mismatches++;
      }
    }

    setState(() {
      _statistics = {
        'totalTransactions': totalTransactions,
        'totalCloudAmount': totalCloudAmount,
        'totalGatewayAmount': totalGatewayAmount,
        'perfectMatches': perfectMatches,
        'mismatches': mismatches,
        'matchPercentage': totalTransactions > 0
            ? (perfectMatches / totalTransactions * 100)
            : 0,
        'amountDifference': totalCloudAmount - totalGatewayAmount,
      };
    });
  }

  // Parse double values safely - returns "-" for zero values
  double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      return double.tryParse(value) ?? 0.0;
    }
    return 0.0;
  }



  // Apply search and filter
  void _applyFilters() {
    List<dynamic> filtered = List.from(_reconData);

    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((record) {
        return record['Txn_RefNo']
                    ?.toString()
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()) ==
                true ||
            record['Txn_Machine']
                    ?.toString()
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()) ==
                true ||
            record['Txn_MID']
                    ?.toString()
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()) ==
                true;
      }).toList();
    }

    // Apply category filter
    switch (_selectedFilter) {
      case 'Payment Only':
        filtered = filtered.where((record) {
          double totalPayments = _parseDouble(record['Cloud_Payment']) +
              _parseDouble(record['Paytm_Payment']) +
              _parseDouble(record['Phonepe_Payment']) +
              _parseDouble(record['VMSMoney_Payment']) +
              _parseDouble(record['Card_Payment']) +
              _parseDouble(record['Sodexo_Payment']) +
              _parseDouble(record['HDFC_Payment']) +
              _parseDouble(record['CASH_Payment']);
          return totalPayments > 0;
        }).toList();
        break;
      case 'Refund Only':
        filtered = filtered.where((record) {
          double totalRefunds = _parseDouble(record['Cloud_Refund']) +
              _parseDouble(record['Cloud_MRefund']) +
              _parseDouble(record['Paytm_Refund']) +
              _parseDouble(record['Phonepe_Refund']) +
              _parseDouble(record['VMSMoney_Refund']) +
              _parseDouble(record['Card_Refund']) +
              _parseDouble(record['Sodexo_Refund']) +
              _parseDouble(record['HDFC_Refund']);
          return totalRefunds > 0;
        }).toList();
        break;
      case 'Mismatched':
        filtered = filtered.where((record) {
          double cloudTotal = _parseDouble(record['Cloud_Payment']) +
              _parseDouble(record['Cloud_Refund']) +
              _parseDouble(record['Cloud_MRefund']);
          double gatewayTotal = _parseDouble(record['Paytm_Payment']) +
              _parseDouble(record['Phonepe_Payment']) +
              _parseDouble(record['VMSMoney_Payment']) +
              _parseDouble(record['Card_Payment']) +
              _parseDouble(record['Sodexo_Payment']) +
              _parseDouble(record['HDFC_Payment']) +
              _parseDouble(record['CASH_Payment']) -
              _parseDouble(record['Paytm_Refund']) -
              _parseDouble(record['Phonepe_Refund']) -
              _parseDouble(record['VMSMoney_Refund']) -
              _parseDouble(record['Card_Refund']) -
              _parseDouble(record['Sodexo_Refund']) -
              _parseDouble(record['HDFC_Refund']);
          return (cloudTotal - gatewayTotal).abs() >= 0.01;
        }).toList();
        break;
      case 'Perfect Match':
        filtered = filtered.where((record) {
          double cloudTotal = _parseDouble(record['Cloud_Payment']) +
              _parseDouble(record['Cloud_Refund']) +
              _parseDouble(record['Cloud_MRefund']);
          double gatewayTotal = _parseDouble(record['Paytm_Payment']) +
              _parseDouble(record['Phonepe_Payment']) +
              _parseDouble(record['VMSMoney_Payment']) +
              _parseDouble(record['Card_Payment']) +
              _parseDouble(record['Sodexo_Payment']) +
              _parseDouble(record['HDFC_Payment']) +
              _parseDouble(record['CASH_Payment']) -
              _parseDouble(record['Paytm_Refund']) -
              _parseDouble(record['Phonepe_Refund']) -
              _parseDouble(record['VMSMoney_Refund']) -
              _parseDouble(record['Card_Refund']) -
              _parseDouble(record['Sodexo_Refund']) -
              _parseDouble(record['HDFC_Refund']);
          return (cloudTotal - gatewayTotal).abs() < 0.01;
        }).toList();
        break;
    }

    setState(() {
      _filteredData = filtered;
      _currentPage = 0; // Reset to first page when filtering
    });
  }

  // Get current page data
  List<dynamic> _getCurrentPageData() {
    int startIndex = _currentPage * _rowsPerPage;
    int endIndex = (startIndex + _rowsPerPage).clamp(0, _filteredData.length);
    return _filteredData.sublist(startIndex, endIndex);
  }

  // Get total pages
  int _getTotalPages() {
    return (_filteredData.length / _rowsPerPage).ceil();
  }

  // Get row color based on match status
  Color? _getRowColor(Map<String, dynamic> record) {
    double cloudTotal = _parseDouble(record['Cloud_Payment']) +
        _parseDouble(record['Cloud_Refund']) +
        _parseDouble(record['Cloud_MRefund']);
    double gatewayTotal = _parseDouble(record['Paytm_Payment']) +
        _parseDouble(record['Phonepe_Payment']) +
        _parseDouble(record['VMSMoney_Payment']) +
        _parseDouble(record['Card_Payment']) +
        _parseDouble(record['Sodexo_Payment']) +
        _parseDouble(record['HDFC_Payment']) +
        _parseDouble(record['CASH_Payment']) -
        _parseDouble(record['Paytm_Refund']) -
        _parseDouble(record['Phonepe_Refund']) -
        _parseDouble(record['VMSMoney_Refund']) -
        _parseDouble(record['Card_Refund']) -
        _parseDouble(record['Sodexo_Refund']) -
        _parseDouble(record['HDFC_Refund']);

    if ((cloudTotal - gatewayTotal).abs() < 0.01) {
      return AppTheme.sage.withOpacity(0.08); // Perfect match
    } else if ((cloudTotal - gatewayTotal).abs() > 10) {
      return Colors.red.withOpacity(0.08); // Major mismatch
    } else {
      return AppTheme.golden.withOpacity(0.08); // Minor mismatch
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.theme,
      child: Scaffold(
        backgroundColor: AppTheme.cream,
        appBar: AppBar(
          title: const Text('Reconciliation Data'),
          actions: [
            // NEW: Verification Export Button
            // IconButton(
            //   icon: const Icon(Icons.verified_rounded),
            //   onPressed: _exportForVerification,
            //   tooltip: 'Export for Verification',
            // ),

            // Regular Export Menu
            // PopupMenuButton<String>(
            //   icon: const Icon(Icons.download_rounded),
            //   tooltip: 'Export Data',
            //   onSelected: (String format) {
            //     _exportCurrentData(format);
            //   },
            //   itemBuilder: (BuildContext context) => [
            //     const PopupMenuItem<String>(
            //       value: 'csv',
            //       child: Row(
            //         children: [
            //           Icon(Icons.table_chart_rounded, size: 18),
            //           SizedBox(width: 8),
            //           Text('Export as CSV'),
            //         ],
            //       ),
            //     ),
            //     const PopupMenuItem<String>(
            //       value: 'json',
            //       child: Row(
            //         children: [
            //           Icon(Icons.code_rounded, size: 18),
            //           SizedBox(width: 8),
            //           Text('Export as JSON'),
            //         ],
            //       ),
            //     ),
            //   ],
            // ),

            // Refresh Button
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _isLoading ? null : _loadReconData,
              tooltip: 'Refresh Data',
            ),
          ],
        ),
        body: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  // Advanced Filter Component
                  if (_reconData.isNotEmpty)
                    FilterComponent(
                      originalData: _reconData,
                      onFilterChanged: _handleFilterChanged,
                    ),

                  // Filter Results Display
                  if (_currentFilterSummary != null && _isFilterInitialized)
                    CompactFilterResultsDisplay(
                      results: _currentFilterSummary!,
                      isExpanded: _isResultsExpanded,
                      onToggle: () {
                        setState(() {
                          _isResultsExpanded = !_isResultsExpanded;
                        });
                      },
                    ),

                  // Data Table Section
                  _isLoading
                      ? _buildLoadingState()
                      : (_filteredData.isEmpty && _isFilterInitialized)
                          ? _buildEmptyState()
                          : _reconData.isNotEmpty && !_isFilterInitialized
                              ? _buildInitializingState()
                              : _buildDataTableSection(),

                  // Status bar
                  // _buildStatusBar(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Container(
      height: 300,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.sage.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppTheme.sage),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Loading reconciliation data...',
              style: TextStyle(
                color: AppTheme.sage,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitializingState() {
    return Container(
      height: 200,
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(20),
          child: const Text(
            'Initializing filters...',
            style: TextStyle(
              color: AppTheme.sage,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }


Widget _buildDataTableSection() {
  return Container(
    margin: const EdgeInsets.all(16),
    constraints: BoxConstraints(
      maxHeight: MediaQuery.of(context).size.height * 0.8,
      minHeight: 400,
    ),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: AppTheme.darkGreen.withOpacity(0.1),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      children: [
        // Table header with record count and pagination
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.sage.withOpacity(0.1),
                AppTheme.sage.withOpacity(0.05),
              ],
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Showing ${_getCurrentPageData().length} of ${_filteredData.length} records',
                style: const TextStyle(
                  fontWeight: FontWeight.w300,
                  color: AppTheme.darkGreen,
                  fontSize: 12,
                ),
              ),
              if (_getTotalPages() > 1)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.sage.withOpacity(0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: _currentPage > 0
                            ? () => setState(() => _currentPage--)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                        color: AppTheme.sage,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          '${_currentPage + 1} / ${_getTotalPages()}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            color: AppTheme.darkGreen,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _currentPage < _getTotalPages() - 1
                            ? () => setState(() => _currentPage++)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                        color: AppTheme.sage,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // STICKY HEADER WITH ALL PAYMENT FIELDS
        Expanded(
          child: Column(
            children: [
              // Fixed Header Row - All Fields
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppTheme.sage.withOpacity(0.1),
                  border: Border(
                    bottom: BorderSide(
                      color: AppTheme.sage.withOpacity(0.3),
                      width: 2,
                    ),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.darkGreen.withOpacity(0.1),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: _buildCompactHeaderRow(),
              ),
              
              // Scrollable Data Rows - Only Vertical Scrolling
              Expanded(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: _buildCompactDataRows(),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}




// NEW HELPER METHOD: Count records by server-provided status
int _getStatusCount(String status) {
  return _filteredData.where((record) {
    return record['Reconciliation_Status']?.toString() == status;
  }).length;
}

// UPDATED HEADER METHOD: Include new calculated fields
Widget _buildEnhancedHeaderRow() {
  return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        // Basic Info Columns
        _buildHeaderCell('Ref No', 120),
        _buildHeaderCell('Date', 100),
        _buildHeaderCell('Machine', 80),
        _buildHeaderCell('MID', 100),
        
        // Cloud Columns
        _buildHeaderCell('Cloud Pay', 90),
        _buildHeaderCell('Cloud Ref', 90),
        _buildHeaderCell('Cloud Total', 100, color: Colors.blue), // NEW
        
        // Gateway Columns (condensed)
        _buildHeaderCell('PayTM', 80),
        _buildHeaderCell('PhonePe', 80),
        _buildHeaderCell('Card', 70),
        _buildHeaderCell('HDFC', 70),
        _buildHeaderCell('Cash', 70),
        _buildHeaderCell('Gateway Total', 100, color: Colors.green), // NEW
        
        // Status & Analysis Columns
        _buildHeaderCell('Status', 120, color: Colors.orange), // NEW
        _buildHeaderCell('Difference', 90, color: Colors.red), // NEW
      ],
    ),
  );
}

// UPDATED DATA ROWS METHOD: Include new calculated fields
Widget _buildEnhancedDataRows() {
  final currentPageData = _getCurrentPageData();
  
  return Column(
    children: currentPageData.asMap().entries.map((entry) {
      final index = entry.key;
      final record = entry.value;
      final isEven = index % 2 == 0;
      
      // Use server-provided status for styling
      final status = record['Reconciliation_Status']?.toString() ?? '';
      final isPerfectMatch = status == 'PERFECT_MATCH';
      final needsInvestigation = status == 'INVESTIGATE';
      
      return Container(
        decoration: BoxDecoration(
          color: isPerfectMatch 
              ? Colors.green.withOpacity(0.05)
              : needsInvestigation 
                  ? Colors.orange.withOpacity(0.05)
                  : (isEven ? Colors.grey.withOpacity(0.02) : Colors.white),
          border: Border(
            bottom: BorderSide(
              color: AppTheme.sage.withOpacity(0.1),
              width: 1,
            ),
          ),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // Basic Info
              _buildDataCell(record['Txn_RefNo']?.toString() ?? '', 120),
              _buildDataCell(_formatDate(record['Txn_Date']), 100),
              _buildDataCell(record['Txn_Machine']?.toString() ?? '', 80),
              _buildDataCell(record['Txn_MID']?.toString() ?? '', 100),
              
              // Cloud amounts
              _buildDataCell(_formatCurrency(record['Cloud_Payment']), 90),
              _buildDataCell(_formatCurrency(record['Cloud_Refund']), 90),
              _buildDataCell(_formatCurrency(record['Cloud_Total']), 100, // NEW: Server-calculated
                color: Colors.blue, isBold: true),
              
              // Gateway amounts (condensed)
              _buildDataCell(_formatCurrency(record['Paytm_Payment']), 80),
              _buildDataCell(_formatCurrency(record['Phonepe_Payment']), 80),
              _buildDataCell(_formatCurrency(record['Card_Payment']), 70),
              _buildDataCell(_formatCurrency(record['HDFC_Payment']), 70),
              _buildDataCell(_formatCurrency(record['CASH_Payment']), 70), // FIXED: CASH_Payment
              _buildDataCell(_formatCurrency(record['Gateway_Total']), 100, // NEW: Server-calculated
                color: Colors.green, isBold: true),
              
              // Status & Analysis
              _buildDataCell(
                _formatStatus(status), 120, // NEW: Server-provided status
                color: isPerfectMatch ? Colors.green : Colors.orange,
                isBold: true,
              ),
              _buildDataCell(_formatCurrency(record['Difference_Amount']), 90, // NEW: Server-calculated
                color: Colors.red, isBold: true),
            ],
          ),
        ),
      );
    }).toList(),
  );
}
  
// NEW HELPER METHOD: Format status for display
String _formatStatus(String status) {
  switch (status) {
    case 'PERFECT_MATCH':
      return '✅ Perfect';
    case 'INVESTIGATE':
      return '🔍 Investigate';
    default:
      return '❓ Unknown';
  }
}

// HELPER METHODS (add these if not already present)
Widget _buildHeaderCell(String text, double width, {Color? color}) {
  return Container(
    width: width,
    padding: const EdgeInsets.all(8),
    child: Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 12,
        color: color ?? AppTheme.darkGreen,
      ),
      textAlign: TextAlign.center,
    ),
  );
}

Widget _buildDataCell(String text, double width, {Color? color, bool isBold = false}) {
  return Container(
    width: width,
    padding: const EdgeInsets.all(8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        color: color ?? AppTheme.darkGreen,
        fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
      ),
      textAlign: TextAlign.center,
    ),
  );
}

String _formatCurrency(dynamic value) {
  if (value == null) return '₹0.00';
  final amount = double.tryParse(value.toString()) ?? 0.0;
  return '₹${amount.toStringAsFixed(2)}';
}

String _formatDate(dynamic date) {
  if (date == null) return '';
  // Add your date formatting logic here
  return date.toString().split(' ')[0]; // Simple date format
}

// Build compact header row with all payment fields
Widget _buildCompactHeaderRow() {
  const double headerHeight = 55.0; 
  
  // All headers with abbreviated names to fit
  final headers = [
    'Source', 'Type', 'RefNo', 'Machine', 'MID', 'Date',
    'Cloud\nPay', 'Cloud\nRef', 'Cloud\nMRef', 
    'Paytm\nPay', 'Paytm\nRef', 'PhonePe\nPay', 'PhonePe\nRef',
    'VMS\nPay', 'VMS\nRef', 'Card\nPay', 'Card\nRef',
    'Sodexo\nPay', 'Sodexo\nRef', 'HDFC\nPay', 'HDFC\nRef',
    'Cash\nPay', 'Status'
  ];

  return Container(
    height: headerHeight,
    padding: const EdgeInsets.symmetric(horizontal: 1),
    child: Row(
      children: headers.asMap().entries.map((entry) {
        final index = entry.key;
        final header = entry.value;
        
        return Expanded(
          flex: _getColumnFlexByIndex(index),
          child: Container(
            height: headerHeight,
            decoration: BoxDecoration(
              border: Border(
  right: BorderSide(
    color: AppTheme.sage.withOpacity(0.2),
    width: 0.5, // Keep same
  ),
  bottom: BorderSide( // ← ADD bottom border for header
    color: AppTheme.sage.withOpacity(0.3),
    width: 1.0,
  ),
),
            ),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Text(
                  header,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkGreen,
                    fontSize: 9,
                    height: 1.0,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    ),
  );
}

// Helper method for compact column flex values
// int _getCompactColumnFlex(String header, int index) {
//   // Basic info columns - increased width for Ref, Machine, MID
//   if (index <= 5) {
//     if (header.contains('RefNo')) return 4;     // ← INCREASED
//     if (header.contains('Machine')) return 4;   // ← INCREASED 
//     if (header.contains('MID')) return 4;       // ← INCREASED
//     if (header.contains('Date')) return 2;
//     return 2; // Source, Type (keep same)
//   }
  
//   // Payment columns - reduced for 3-digit values
//   if (index >= 6 && index <= 21) {
//     return 1; // ← REDUCED from 2 to 1
//   }
  
//   // Status column (keep same)
//   if (header.contains('Status')) return 2;
  
//   return 1; // Default reduced
// }

//2

int _getColumnFlex(String header) {
  switch (header) {
    case 'Source':
    case 'Type':
    case 'Status':
      return 2; // Keep same (don't reduce)
    case 'RefNo':
    case 'Machine':
      return 4; // ← INCREASED for better visibility
    case 'Date':
      return 1; // Small column
    case 'Cloud Pay':
    case 'Gateway Pay':
      return 1; // ← REDUCED for 3-digit values
    default:
      return 1;
  }
}
// Build compact data rows with all payment fields
Widget _buildCompactDataRows() {
  const double rowHeight = 35.0;

  return Column(
    children: _getCurrentPageData().asMap().entries.map<Widget>((entry) {
      final index = entry.key;
      final item = entry.value;

      // Calculate match status
      double cloudTotal = _parseDouble(item['Cloud_Payment']) +
          _parseDouble(item['Cloud_Refund']) +
          _parseDouble(item['Cloud_MRefund']);
      double gatewayTotal = _parseDouble(item['Paytm_Payment']) +
          _parseDouble(item['Phonepe_Payment']) +
          _parseDouble(item['VMSMoney_Payment']) +
          _parseDouble(item['Card_Payment']) +
          _parseDouble(item['Sodexo_Payment']) +
          _parseDouble(item['HDFC_Payment']) +
          _parseDouble(item['CASH_Payment']) -
          _parseDouble(item['Paytm_Refund']) -
          _parseDouble(item['Phonepe_Refund']) -
          _parseDouble(item['VMSMoney_Refund']) -
          _parseDouble(item['Card_Refund']) -
          _parseDouble(item['Sodexo_Refund']) -
          _parseDouble(item['HDFC_Refund']);

      String status;
      Color statusColor;
      if ((cloudTotal - gatewayTotal).abs() < 0.01) {
        status = 'Match';
        statusColor = AppTheme.sage;
      } else {
        status = 'Mismatch';
        statusColor = Colors.red;
      }

      // ALL payment fields as requested
      final cells = [
        _buildCompactTextCell(item['Txn_Source']?.toString() ?? ''),
        _buildCompactTextCell(item['Txn_Type']?.toString() ?? ''),
        _buildCompactCopyableCell(item['Txn_RefNo']?.toString() ?? '', 'txn_ref', index),
        _buildCompactCopyableCell(item['Txn_Machine']?.toString() ?? '', 'machine', index),
        _buildCompactCopyableCell(item['Txn_MID']?.toString() ?? '', 'mid', index),
        _buildCompactTextCell(item['Txn_Date']?.toString().split('T')[0] ?? ''),
        _buildCompactCurrencyCell(item['Cloud_Payment']),
        _buildCompactCurrencyCell(item['Cloud_Refund']),
        _buildCompactCurrencyCell(item['Cloud_MRefund']),
        _buildCompactCurrencyCell(item['Paytm_Payment']),
        _buildCompactCurrencyCell(item['Paytm_Refund']),
        _buildCompactCurrencyCell(item['Phonepe_Payment']),
        _buildCompactCurrencyCell(item['Phonepe_Refund']),
        _buildCompactCurrencyCell(item['VMSMoney_Payment']),
        _buildCompactCurrencyCell(item['VMSMoney_Refund']),
        _buildCompactCurrencyCell(item['Card_Payment']),
        _buildCompactCurrencyCell(item['Card_Refund']),
        _buildCompactCurrencyCell(item['Sodexo_Payment']),
        _buildCompactCurrencyCell(item['Sodexo_Refund']),
        _buildCompactCurrencyCell(item['HDFC_Payment']),
        _buildCompactCurrencyCell(item['HDFC_Refund']),
        _buildCompactCurrencyCell(item['CASH_Payment']),
        _buildCompactStatusCell(status, statusColor),
      ];

      return Container(
        height: rowHeight,
        decoration: BoxDecoration(
          color: _getRowColor(item),
          border: Border(
            bottom: BorderSide(
              color: AppTheme.sage.withOpacity(0.15),
              width: 0.5,
            ),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Row(
          children: cells.asMap().entries.map((cellEntry) {
            final cellIndex = cellEntry.key;
            final cell = cellEntry.value;
            
            return Expanded(
              flex: _getColumnFlexByIndex(cellIndex),
              child: Container(
                height: rowHeight,
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(
                      color: AppTheme.sage.withOpacity(0.1),
                      width: 0.5,
                    ),
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  child: Center(child: cell),
                ),
              ),
            );
          }).toList(),
        ),
      );
    }).toList(),
  );
}

// Compact cell builders with smaller text
Widget _buildCompactTextCell(String text) {
  return Container(
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 8,
        color: AppTheme.darkGreen,
      ),
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
      textAlign: TextAlign.center,
    ),
  );
}

Widget _buildCompactCurrencyCell(dynamic value) {
  double amount = _parseDouble(value);
  bool isNonZero = amount != 0.0;

  return Container(
    padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
    decoration: isNonZero
        ? BoxDecoration(
            color: AppTheme.golden.withOpacity(0.15),
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: AppTheme.golden.withOpacity(0.3),
              width: 0.5,
            ),
          )
        : null,
    child: Text(
      amount == 0.0 ? '-' : '₹${amount.toStringAsFixed(0)}', // Removed decimals to save space
      style: TextStyle(
        fontSize: 8,
        color: isNonZero ? AppTheme.darkGreen : AppTheme.sage.withOpacity(0.6),
        fontWeight: isNonZero ? FontWeight.bold : FontWeight.normal,
      ),
      textAlign: TextAlign.center,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

Widget _buildCompactCopyableCell(String text, String fieldType, int rowIndex) {
  final copyKey = '${fieldType}_$rowIndex';
  final isCopied = _copiedStates[copyKey] ?? false;

  return InkWell(
    onTap: text.isNotEmpty ? () => _copyToClipboard(text, copyKey) : null,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: BoxDecoration(
        color: text.isNotEmpty
            ? (isCopied
                ? AppTheme.sage.withOpacity(0.2)
                : AppTheme.sage.withOpacity(0.05))
            : null,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 8,
          color: text.isNotEmpty
              ? AppTheme.darkGreen
              : AppTheme.sage.withOpacity(0.6),
          fontWeight: text.isNotEmpty ? FontWeight.w500 : FontWeight.normal,
        ),
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        textAlign: TextAlign.center,
      ),
    ),
  );
}

Widget _buildCompactStatusCell(String status, Color statusColor) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          statusColor.withOpacity(0.2),
          statusColor.withOpacity(0.1),
        ],
      ),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: statusColor.withOpacity(0.3),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          status == 'Match'
              ? Icons.check_circle_rounded
              : Icons.error_rounded,
          color: statusColor,
          size: 8,
        ),
        const SizedBox(width: 2),
        Text(
          status,
          style: TextStyle(
            color: statusColor,
            fontWeight: FontWeight.bold,
            fontSize: 7,
          ),
        ),
      ],
    ),
  );
}

// New method to build responsive header row that fits screen width
Widget _buildResponsiveHeaderRow() {
  const double headerHeight = 85.0;
  
  // Priority columns that should always be visible
  final priorityHeaders = [
    'Source', 'Type', 'RefNo', 'Machine', 'Date', 
    'Cloud Pay', 'Gateway Pay', 'Status'
  ];

  return Container(
    height: headerHeight,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Row(
      children: priorityHeaders.asMap().entries.map((entry) {
        final index = entry.key;
        final header = entry.value;
        
        return Expanded(
          flex: _getColumnFlexByIndex(index),
          child: Container(
            height: headerHeight,
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(
                  color: AppTheme.sage.withOpacity(0.3),
                  width: 0.5,
                ),
              ),
            ),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Text(
                  header,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkGreen,
                    fontSize: 10,
                    height: 1.1,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    ),
  );
}

// // Helper method to assign flex values for different column widths
// int _getColumnFlex(String header) {
//   switch (header) {
//     case 'Source':
//     case 'Type':
//     case 'Status':
//       return 1; // Smaller columns
//     case 'RefNo':
//     case 'Machine':
//       return 2; // Medium columns
//     case 'Date':
//       return 1; // Small column
//     case 'Cloud Pay':
//     case 'Gateway Pay':
//       return 2; // Wider for amounts
//     default:
//       return 1;
//   }
// }


int _getColumnFlexByIndex(int index) {
  switch (index) {
    case 0: return 2; // Source
    case 1: return 2; // Type  
    case 2: return 3; // RefNo - WIDER
    case 3: return 2; // Machine - WIDER
    case 4: return 3; // MID - WIDER
    case 5: return 2; // Date
    case 6: case 7: case 8: // Cloud Pay, Ref, MRef
    case 9: case 10: case 11: case 12: // PayTM Pay/Ref, PhonePe Pay/Ref
    case 13: case 14: case 15: case 16: // VMS Pay/Ref, Card Pay/Ref
    case 17: case 18: case 19: case 20: case 21: // Sodexo Pay/Ref, HDFC Pay/Ref, Cash
      return 1; // Payment columns - NARROW for 3-digit values
    case 22: return 2; // Status
    default: return 1;
  }
}
// New method to build responsive data rows that fit screen width
Widget _buildResponsiveDataRows() {
  const double rowHeight = 38.0;

  return Column(
    children: _getCurrentPageData().asMap().entries.map<Widget>((entry) {
      final index = entry.key;
      final item = entry.value;

      // Calculate totals for simplified display
      double cloudTotal = _parseDouble(item['Cloud_Payment']) +
          _parseDouble(item['Cloud_Refund']) +
          _parseDouble(item['Cloud_MRefund']);
      
      double gatewayTotal = _parseDouble(item['Paytm_Payment']) +
          _parseDouble(item['Phonepe_Payment']) +
          _parseDouble(item['VMSMoney_Payment']) +
          _parseDouble(item['Card_Payment']) +
          _parseDouble(item['Sodexo_Payment']) +
          _parseDouble(item['HDFC_Payment']) +
          _parseDouble(item['CASH_Payment']) -
          _parseDouble(item['Paytm_Refund']) -
          _parseDouble(item['Phonepe_Refund']) -
          _parseDouble(item['VMSMoney_Refund']) -
          _parseDouble(item['Card_Refund']) -
          _parseDouble(item['Sodexo_Refund']) -
          _parseDouble(item['HDFC_Refund']);

      String status;
      Color statusColor;
      if ((cloudTotal - gatewayTotal).abs() < 0.01) {
        status = 'Match';
        statusColor = AppTheme.sage;
      } else {
        status = 'Mismatch';
        statusColor = Colors.red;
      }

      // Simplified cells array matching priority headers
      final cells = [
        _buildCompactCell(item['Txn_Source']?.toString() ?? ''),
        _buildCompactCell(item['Txn_Type']?.toString() ?? ''),
        _buildCopyableCell(item['Txn_RefNo']?.toString() ?? '', 'txn_ref', index),
        _buildCopyableCell(item['Txn_Machine']?.toString() ?? '', 'machine', index),
        _buildCompactCell(item['Txn_Date']?.toString().split('T')[0] ?? ''),
        _buildCurrencyCell(cloudTotal), // Combined cloud amount
        _buildCurrencyCell(gatewayTotal), // Combined gateway amount
        _buildStatusCell(status, statusColor),
      ];

      return Container(
        height: rowHeight,
        decoration: BoxDecoration(
          color: _getRowColor(item),
          border: Border(
            bottom: BorderSide(
              color: AppTheme.sage.withOpacity(0.15),
              width: 0.5,
            ),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: cells.asMap().entries.map((cellEntry) {
            final cellIndex = cellEntry.key;
            final cell = cellEntry.value;
            final header = ['Source', 'Type', 'RefNo', 'Machine', 'Date', 'Cloud Pay', 'Gateway Pay', 'Status'][cellIndex];
            
            return Expanded(
              flex: _getColumnFlex(header),
              child: Container(
                height: rowHeight,
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(
                      color: AppTheme.sage.withOpacity(0.15),
                      width: 0.5,
                    ),
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  child: Center(child: cell),
                ),
              ),
            );
          }).toList(),
        ),
      );
    }).toList(),
  );
}

Widget _buildHeaderRow() {
  const double columnWidth = 130.0; // Slightly wider for better readability
  const double headerHeight = 85.0;
  
  final headers = [
    'Txn Source', 'Txn Type', 'Txn RefNo', 'Machine', 'MID', 'Date',
    'Cloud Payment', 'Cloud Refund', 'Cloud MRefund', 'Paytm Payment',
    'Paytm Refund', 'PhonePe Payment', 'PhonePe Refund', 'VMSMoney Payment',
    'VMSMoney Refund', 'Card Payment', 'Card Refund', 'Sodexo Payment',
    'Sodexo Refund', 'HDFC Payment', 'HDFC Refund', 'Cash Payment', 'Status'
  ];

  return Container(
    height: headerHeight,
    child: Row(
      children: headers.asMap().entries.map((entry) {
        final index = entry.key;
        final header = entry.value;
        
        return Container(
          width: columnWidth,
          height: headerHeight,
          decoration: BoxDecoration(
            color: AppTheme.sage.withOpacity(0.1),
            border: Border(
              right: BorderSide(
                color: AppTheme.sage.withOpacity(0.3),
                width: 1,
              ),
            ),
          ),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              child: _buildColumnHeader(header),
            ),
          ),
        );
      }).toList(),
    ),
  );
}

// Updated data rows with better alignment
Widget _buildDataRows() {
  const double columnWidth = 130.0;
const double rowHeight = 38.0;
  return Column(
    children: _getCurrentPageData().asMap().entries.map<Widget>((entry) {
      final index = entry.key;
      final item = entry.value;

      // Calculate match status (existing logic)
      double cloudTotal = _parseDouble(item['Cloud_Payment']) +
          _parseDouble(item['Cloud_Refund']) +
          _parseDouble(item['Cloud_MRefund']);
      double gatewayTotal = _parseDouble(item['Paytm_Payment']) +
          _parseDouble(item['Phonepe_Payment']) +
          _parseDouble(item['VMSMoney_Payment']) +
          _parseDouble(item['Card_Payment']) +
          _parseDouble(item['Sodexo_Payment']) +
          _parseDouble(item['HDFC_Payment']) +
          _parseDouble(item['CASH_Payment']) -
          _parseDouble(item['Paytm_Refund']) -
          _parseDouble(item['Phonepe_Refund']) -
          _parseDouble(item['VMSMoney_Refund']) -
          _parseDouble(item['Card_Refund']) -
          _parseDouble(item['Sodexo_Refund']) -
          _parseDouble(item['HDFC_Refund']);

      String status;
      Color statusColor;
      if ((cloudTotal - gatewayTotal).abs() < 0.01) {
        status = 'Match';
        statusColor = AppTheme.sage;
      } else {
        status = 'Mismatch';
        statusColor = Colors.red;
      }

      final cells = [
        _buildCompactCell(item['Txn_Source']?.toString() ?? ''),
        _buildCompactCell(item['Txn_Type']?.toString() ?? ''),
        _buildCopyableCell(item['Txn_RefNo']?.toString() ?? '', 'txn_ref', index),
        _buildCopyableCell(item['Txn_Machine']?.toString() ?? '', 'machine', index),
        _buildCopyableCell(item['Txn_MID']?.toString() ?? '', 'mid', index),
        _buildCompactCell(item['Txn_Date']?.toString().split('T')[0] ?? ''),
        _buildCurrencyCell(item['Cloud_Payment']),
        _buildCurrencyCell(item['Cloud_Refund']),
        _buildCurrencyCell(item['Cloud_MRefund']),
        _buildCurrencyCell(item['Paytm_Payment']),
        _buildCurrencyCell(item['Paytm_Refund']),
        _buildCurrencyCell(item['Phonepe_Payment']),
        _buildCurrencyCell(item['Phonepe_Refund']),
        _buildCurrencyCell(item['VMSMoney_Payment']),
        _buildCurrencyCell(item['VMSMoney_Refund']),
        _buildCurrencyCell(item['Card_Payment']),
        _buildCurrencyCell(item['Card_Refund']),
        _buildCurrencyCell(item['Sodexo_Payment']),
        _buildCurrencyCell(item['Sodexo_Refund']),
        _buildCurrencyCell(item['HDFC_Payment']),
        _buildCurrencyCell(item['HDFC_Refund']),
        _buildCurrencyCell(item['CASH_Payment']),
        _buildStatusCell(status, statusColor),
      ];

      return Container(
        height: rowHeight,
        decoration: BoxDecoration(
          color: _getRowColor(item),
          border: Border(
            bottom: BorderSide(
              color: AppTheme.sage.withOpacity(0.15),
              width: 0.5,
            ),
          ),
        ),
        child: Row(
          children: cells.asMap().entries.map((cellEntry) => Container(
            width: columnWidth,
            height: rowHeight,
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(
                  color: AppTheme.sage.withOpacity(0.15),
                  width: 0.5,
                ),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Center(child: cellEntry.value),
            ),
          )).toList(),
        ),
      );
    }).toList(),
  );
}

  // Helper method to build compact text cells
  Widget _buildCompactCell(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 1, horizontal: 0.5),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 16,
          color: AppTheme.darkGreen,
        ),
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
      ),
    );
  }

  // Helper method to build currency cells - enhanced with highlighting
  Widget _buildCurrencyCell(dynamic value) {
    double amount = _parseDouble(value);
    bool isNonZero = amount != 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      decoration: isNonZero
          ? BoxDecoration(
              color: AppTheme.golden.withOpacity(0.15),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: AppTheme.golden.withOpacity(0.3),
                width: 0.5,
              ),
            )
          : null,
      child: Text(
        _formatCurrency(value),
        style: TextStyle(
          fontSize: 11,
          color:
              isNonZero ? AppTheme.darkGreen : AppTheme.sage.withOpacity(0.6),
          fontWeight: isNonZero ? FontWeight.bold : FontWeight.normal,
        ),
        textAlign: TextAlign.right,
      ),
    );
  }

  // Helper method to build status cells
  Widget _buildStatusCell(String status, Color statusColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            statusColor.withOpacity(0.2),
            statusColor.withOpacity(0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: statusColor.withOpacity(0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            status == 'Match'
                ? Icons.check_circle_rounded
                : Icons.error_rounded,
            color: statusColor,
            size: 12,
          ),
          const SizedBox(width: 4),
          Text(
            status,
            style: TextStyle(
              color: statusColor,
              fontWeight: FontWeight.bold,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.white,
              AppTheme.cream.withOpacity(0.5),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.sage.withOpacity(0.2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.sage.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.search_off_rounded,
                size: 64,
                color: AppTheme.sage,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'No data matches your criteria',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppTheme.darkGreen,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Try adjusting your search or filter settings',
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.sage,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.sage.withOpacity(0.1),
            AppTheme.sage.withOpacity(0.05),
          ],
        ),
        border: Border(
          top: BorderSide(color: AppTheme.sage.withOpacity(0.2)),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.sage.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              _isLoading ? Icons.sync_rounded : Icons.info_rounded,
              color: AppTheme.sage,
              size: 16,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _statusMessage,
              style: const TextStyle(
                fontSize: 14,
                color: AppTheme.darkGreen,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (_isLoading)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(AppTheme.sage),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _copyToClipboard(String text, String key) async {
    if (text.isEmpty) return;

    try {
      await Clipboard.setData(ClipboardData(text: text));

      setState(() {
        _copiedStates[key] = true;
      });

      // Show success snackbar
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: Colors.white, size: 16),
              const SizedBox(width: 8),
              Text('Copied: $text'),
            ],
          ),
          backgroundColor: AppTheme.sage,
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 60, left: 16, right: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );

      // Reset copied state after 2 seconds
      _copyTimer?.cancel();
      _copyTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() {
            _copiedStates[key] = false;
          });
        }
      });
    } catch (e) {
      _showSnackBar('Failed to copy: $e', isError: true);
    }
  }

  Widget _buildCopyableCell(String text, String fieldType, int rowIndex) {
    final copyKey = '${fieldType}_$rowIndex';
    final isCopied = _copiedStates[copyKey] ?? false;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      child: InkWell(
        onTap: text.isNotEmpty ? () => _copyToClipboard(text, copyKey) : null,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: text.isNotEmpty
                ? (isCopied
                    ? AppTheme.sage.withOpacity(0.2)
                    : AppTheme.sage.withOpacity(0.05))
                : null,
            borderRadius: BorderRadius.circular(4),
            border: text.isNotEmpty
                ? Border.all(
                    color: isCopied
                        ? AppTheme.sage.withOpacity(0.4)
                        : AppTheme.sage.withOpacity(0.1),
                    width: 0.5)
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 11,
                    color: text.isNotEmpty
                        ? AppTheme.darkGreen
                        : AppTheme.sage.withOpacity(0.6),
                    fontWeight:
                        text.isNotEmpty ? FontWeight.w500 : FontWeight.normal,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (text.isNotEmpty) ...[
                const SizedBox(width: 4),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Icon(
                    isCopied ? Icons.check_rounded : Icons.copy_rounded,
                    key: ValueKey(isCopied),
                    color: isCopied
                        ? AppTheme.sage
                        : AppTheme.sage.withOpacity(0.6),
                    size: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}


