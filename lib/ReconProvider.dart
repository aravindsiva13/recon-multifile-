// import 'dart:convert';
// import 'dart:async';
// import 'package:flutter/material.dart';
// import 'package:http/http.dart' as http;

// class ReconProvider extends ChangeNotifier {
//   static const String baseUrl = 'http://localhost:5000';
//   static const Duration timeoutDuration = Duration(seconds: 30);

//   // State management
//   bool _isLoading = false;
//   String? _error;
//   Map<String, bool> _sheetLoadingStates = {};

//   // Data storage for all 5 sheets with lazy loading
//   final Map<String, List<Map<String, dynamic>>> _sheetData = {
//     'SUMMARY': [],
//     'RAWDATA': [],
//     'RECON_SUCCESS': [],
//     'RECON_INVESTIGATE': [],
//     'MANUAL_REFUND': [],
//   };

//   // Cache management
//   final Map<String, DateTime> _lastLoadTime = {};
//   final Duration _cacheValidityDuration = Duration(minutes: 5);

//   // Search states
//   final Map<String, String> _searchQueries = {};

//   // Statistics
//   Map<String, dynamic>? _stats;

//   // Getters
//   bool get isLoading => _isLoading;
//   String? get error => _error;
//   Map<String, dynamic>? get stats => _stats;

//   List<Map<String, dynamic>>? getSheetData(String sheetId) {
//     return _sheetData[sheetId];
//   }

//   String getSearchQuery(String sheetId) {
//     return _searchQueries[sheetId] ?? '';
//   }

//   bool isSheetLoading(String sheetId) {
//     return _sheetLoadingStates[sheetId] ?? false;
//   }

//   bool isSheetCacheValid(String sheetId) {
//     final lastLoad = _lastLoadTime[sheetId];
//     if (lastLoad == null) return false;
//     return DateTime.now().difference(lastLoad) < _cacheValidityDuration;
//   }

//   // Load all sheets with optimized approach
//   Future<void> loadAllSheets() async {
//     _setLoading(true);
//     _clearError();

//     try {
//       // Load summary and success sheets first (usually smaller)
//       await Future.wait([
//         _loadSheetSilently('SUMMARY'),
//         _loadSheetSilently('RECON_SUCCESS'),
//       ]);

//       // Then load the other sheets
//       await Future.wait([
//         _loadSheetSilently('RECON_INVESTIGATE'),
//         _loadSheetSilently('MANUAL_REFUND'),
//       ]);

//       // Load RAWDATA last as it's usually the largest
//       await _loadSheetSilently('RAWDATA');

//       print('✅ All sheets loaded successfully');
//     } catch (e) {
//       print('❌ Error loading all sheets: $e');
//       _error = 'Failed to load reconciliation data: ${e.toString()}';
//     } finally {
//       _setLoading(false);
//     }
//   }

//   // Load individual sheet with caching
//   Future<void> loadSheet(String sheetId) async {
//     if (!_sheetData.containsKey(sheetId)) {
//       _error = 'Invalid sheet ID: $sheetId';
//       notifyListeners();
//       return;
//     }

//     // Check cache validity
//     if (isSheetCacheValid(sheetId) && _sheetData[sheetId]!.isNotEmpty) {
//       print('📋 Using cached data for $sheetId');
//       return;
//     }

//     _setSheetLoading(sheetId, true);
//     _clearError();

//     try {
//       await _loadSheetSilently(sheetId);
//       print('✅ Sheet $sheetId loaded successfully');
//     } catch (e) {
//       print('❌ Error loading sheet $sheetId: $e');
//       _error = 'Failed to load $sheetId: ${e.toString()}';
//     } finally {
//       _setSheetLoading(sheetId, false);
//     }
//   }

//   // Internal method to load sheet without UI state changes
//   Future<void> _loadSheetSilently(String sheetId) async {
//     final searchQuery = _searchQueries[sheetId] ?? '';

//     // Build URL with parameters
//     final uri = Uri.parse('$baseUrl/api/reconciliation/data').replace(
//       queryParameters: {
//         'sheet': sheetId,
//         if (searchQuery.isNotEmpty) 'search': searchQuery,
//       },
//     );

//     print('🔄 Loading sheet: $sheetId from ${uri.toString()}');

//     final response = await http.get(
//       uri,
//       headers: {
//         'Content-Type': 'application/json',
//         'Accept': 'application/json',
//       },
//     ).timeout(timeoutDuration);

//     if (response.statusCode == 200) {
//       final data = json.decode(response.body);

//       // Handle different response formats
//       List<Map<String, dynamic>> sheetRecords = [];

//       if (data is List) {
//         // Direct array response
//         sheetRecords = List<Map<String, dynamic>>.from(
//             data.map((item) => Map<String, dynamic>.from(item)));
//       } else if (data is Map && data['data'] != null) {
//         // Wrapped response
//         if (data['data'] is List) {
//           sheetRecords = List<Map<String, dynamic>>.from(
//               data['data'].map((item) => Map<String, dynamic>.from(item)));
//         }
//       }

//       // Update data and cache timestamp
//       _sheetData[sheetId] = sheetRecords;
//       _lastLoadTime[sheetId] = DateTime.now();

//       print('📊 Loaded ${sheetRecords.length} records for $sheetId');
//     } else {
//       throw Exception('HTTP ${response.statusCode}: ${response.reasonPhrase}');
//     }
//   }

//   // Search functionality with debouncing
//   Timer? _searchTimer;
//   void searchSheet(String sheetId, String query) {
//     _searchQueries[sheetId] = query;

//     // Debounce search requests
//     _searchTimer?.cancel();
//     _searchTimer = Timer(Duration(milliseconds: 500), () {
//       if (query.length >= 2 || query.isEmpty) {
//         loadSheet(sheetId);
//       }
//     });
//   }

//   // Clear search
//   void clearSearch(String sheetId) {
//     _searchQueries[sheetId] = '';
//     loadSheet(sheetId);
//   }

//   // Load statistics
//   Future<void> loadStats() async {
//     try {
//       final response = await http.get(
//         Uri.parse('$baseUrl/api/reconciliation/stats'),
//         headers: {'Content-Type': 'application/json'},
//       ).timeout(timeoutDuration);

//       if (response.statusCode == 200) {
//         final data = json.decode(response.body);
//         if (data['status'] == 'success') {
//           _stats = data['stats'];
//           notifyListeners();
//         }
//       }
//     } catch (e) {
//       print('❌ Failed to load stats: $e');
//     }
//   }

//   // Refresh specific sheet
//   Future<void> refreshSheet(String sheetId) async {
//     _lastLoadTime.remove(sheetId); // Invalidate cache
//     await loadSheet(sheetId);
//   }

//   // Refresh all data
//   Future<void> refreshAll() async {
//     _lastLoadTime.clear(); // Invalidate all caches
//     _sheetData.forEach((key, value) => value.clear());
//     await loadAllSheets();
//   }

//   // Get sheet summary info
//   Map<String, dynamic> getSheetSummary(String sheetId) {
//     final data = _sheetData[sheetId] ?? [];
//     final lastLoad = _lastLoadTime[sheetId];

//     return {
//       'record_count': data.length,
//       'last_loaded': lastLoad?.toIso8601String(),
//       'cache_valid': isSheetCacheValid(sheetId),
//       'is_loading': isSheetLoading(sheetId),
//     };
//   }

//   // Get all sheets summary
//   Map<String, dynamic> getAllSheetsSummary() {
//     return Map.fromEntries(_sheetData.keys
//         .map((sheetId) => MapEntry(sheetId, getSheetSummary(sheetId))));
//   }

//   // State management helpers
//   void _setLoading(bool loading) {
//     if (_isLoading != loading) {
//       _isLoading = loading;
//       notifyListeners();
//     }
//   }

//   void _setSheetLoading(String sheetId, bool loading) {
//     if (_sheetLoadingStates[sheetId] != loading) {
//       _sheetLoadingStates[sheetId] = loading;
//       notifyListeners();
//     }
//   }

//   void _clearError() {
//     if (_error != null) {
//       _error = null;
//       notifyListeners();
//     }
//   }

//   void clearError() {
//     _clearError();
//   }

//   // Cleanup
//   @override
//   void dispose() {
//     _searchTimer?.cancel();
//     super.dispose();
//   }

//   // Utility methods for filtering (client-side for better performance)
//   List<Map<String, dynamic>> filterSheetData(
//       String sheetId, Map<String, String> filters) {
//     final data = _sheetData[sheetId] ?? [];
//     if (filters.isEmpty) return data;

//     return data.where((row) {
//       return filters.entries.every((filter) {
//         final fieldValue = _getFieldValue(row, filter.key, sheetId);
//         final filterValue = filter.value.toLowerCase();
//         return fieldValue?.toLowerCase().contains(filterValue) ?? false;
//       });
//     }).toList();
//   }

//   String? _getFieldValue(
//       Map<String, dynamic> row, String filterKey, String sheetId) {
//     switch (filterKey) {
//       case 'search':
//         // Search across multiple fields
//         final searchFields = _getSearchFields(sheetId);
//         return searchFields
//             .map((field) => row[field]?.toString() ?? '')
//             .join(' ');
//       case 'source':
//         return row['txn_source'] ?? row['Txn_Source'];
//       case 'type':
//         return row['Txn_type'] ?? row['Txn_Type'];
//       case 'machine':
//         return row['Txn_Machine'];
//       case 'refNo':
//         return row['Txn_RefNo'];
//       case 'mid':
//         return row['Txn_MID'];
//       case 'remarks':
//         return row['Remarks'];
//       default:
//         return row[filterKey]?.toString();
//     }
//   }

//   List<String> _getSearchFields(String sheetId) {
//     switch (sheetId) {
//       case 'SUMMARY':
//         return ['txn_source', 'Txn_type'];
//       case 'RAWDATA':
//         return ['Txn_RefNo', 'Txn_Source', 'Txn_Type', 'Txn_Machine'];
//       case 'RECON_SUCCESS':
//       case 'RECON_INVESTIGATE':
//       case 'MANUAL_REFUND':
//         return ['Txn_RefNo', 'Txn_Machine', 'Txn_MID', 'Remarks'];
//       default:
//         return [];
//     }
//   }

//   // Performance monitoring
//   void _logPerformance(String operation, Duration duration, int recordCount) {
//     print(
//         '⚡ $operation: ${duration.inMilliseconds}ms for $recordCount records');

//     if (duration.inMilliseconds > 1000) {
//       print(
//           '⚠️  Slow operation detected: $operation took ${duration.inMilliseconds}ms');
//     }
//   }
// }


//2



import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ReconProvider extends ChangeNotifier {
  static const String baseUrl = 'http://localhost:5000';
  static const Duration timeoutDuration = Duration(seconds: 30);

  // State management
  bool _isLoading = false;
  String? _error;
  Map<String, bool> _sheetLoadingStates = {};

  // Data storage for all 5 sheets with lazy loading
  final Map<String, List<Map<String, dynamic>>> _sheetData = {
    'SUMMARY': [],
    'RAWDATA': [],
    'RECON_SUCCESS': [],
    'RECON_INVESTIGATE': [],
    'MANUAL_REFUND': [],
  };

  // Cache management
  final Map<String, DateTime> _lastLoadTime = {};
  final Duration _cacheValidityDuration = Duration(minutes: 5);

  // Search states
  final Map<String, String> _searchQueries = {};

  // Statistics
  Map<String, dynamic>? _stats;

  // Search timer for debouncing
  Timer? _searchTimer;

  // Getters
  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, dynamic>? get stats => _stats;

  List<Map<String, dynamic>>? getSheetData(String sheetId) {
    return _sheetData[sheetId];
  }

  String getSearchQuery(String sheetId) {
    return _searchQueries[sheetId] ?? '';
  }

  bool isSheetLoading(String sheetId) {
    return _sheetLoadingStates[sheetId] ?? false;
  }

  bool isSheetCacheValid(String sheetId) {
    final lastLoad = _lastLoadTime[sheetId];
    if (lastLoad == null) return false;
    return DateTime.now().difference(lastLoad) < _cacheValidityDuration;
  }

  // Load all sheets (for initial load)
  Future<void> loadAllSheets() async {
    _setLoading(true);
    _clearError();

    try {
      await Future.wait([
        loadSheet('SUMMARY'),
        loadSheet('RAWDATA'),
        loadSheet('RECON_SUCCESS'),
        loadSheet('RECON_INVESTIGATE'),
        loadSheet('MANUAL_REFUND'),
      ]);
      
      // Load stats after sheets are loaded
      await loadStats();
      
    } catch (e) {
      _error = 'Failed to load data: $e';
      print('❌ Failed to load all sheets: $e');
    } finally {
      _setLoading(false);
    }
  }

  // Load specific sheet data
  Future<void> loadSheet(String sheetId) async {
    // Skip if cache is valid and no search query
    if (isSheetCacheValid(sheetId) && _searchQueries[sheetId]?.isEmpty != false) {
      return;
    }

    _setSheetLoading(sheetId, true);
    _clearError();

    try {
      final searchQuery = _searchQueries[sheetId] ?? '';
      
      // Build URL with search parameter
      final uri = Uri.parse('$baseUrl/api/reconciliation/$sheetId').replace(
        queryParameters: searchQuery.isNotEmpty ? {'search': searchQuery} : null,
      );

      print('🔄 Loading sheet: $sheetId${searchQuery.isNotEmpty ? " (search: $searchQuery)" : ""}');

      final response = await http.get(
        uri,
        headers: {'Content-Type': 'application/json'},
      ).timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        
        if (data['status'] == 'success') {
          _sheetData[sheetId] = List<Map<String, dynamic>>.from(data['data'] ?? []);
          _lastLoadTime[sheetId] = DateTime.now();
          
          print('✅ Loaded ${_sheetData[sheetId]!.length} records for $sheetId');
          
          notifyListeners();
        } else {
          throw Exception(data['error'] ?? 'Failed to load data');
        }
      } else {
        throw Exception('HTTP ${response.statusCode}: ${response.reasonPhrase}');
      }
    } catch (e) {
      _error = 'Failed to load $sheetId: $e';
      print('❌ Failed to load $sheetId: $e');
      
      // Clear the data on error
      _sheetData[sheetId] = [];
      
      notifyListeners();
    } finally {
      _setSheetLoading(sheetId, false);
    }
  }

  // Search sheet with debouncing
  void searchSheet(String sheetId, String query) {
    _searchQueries[sheetId] = query;

    // Debounce search requests
    _searchTimer?.cancel();
    _searchTimer = Timer(Duration(milliseconds: 500), () {
      if (query.length >= 2 || query.isEmpty) {
        loadSheet(sheetId);
      }
    });
  }

  // Clear search
  void clearSearch(String sheetId) {
    _searchQueries[sheetId] = '';
    loadSheet(sheetId);
  }

  // Load statistics
  Future<void> loadStats() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/reconciliation/stats'),
        headers: {'Content-Type': 'application/json'},
      ).timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'success') {
          _stats = data['stats'];
          notifyListeners();
        }
      }
    } catch (e) {
      print('❌ Failed to load stats: $e');
    }
  }

  // Refresh specific sheet
  Future<void> refreshSheet(String sheetId) async {
    _lastLoadTime.remove(sheetId); // Invalidate cache
    await loadSheet(sheetId);
  }

  // Refresh all data
  Future<void> refreshAll() async {
    _lastLoadTime.clear(); // Invalidate all caches
    _sheetData.forEach((key, value) => value.clear());
    await loadAllSheets();
  }

  // Get sheet summary info
  Map<String, dynamic> getSheetSummary(String sheetId) {
    final data = _sheetData[sheetId] ?? [];
    final lastLoad = _lastLoadTime[sheetId];

    return {
      'record_count': data.length,
      'last_loaded': lastLoad?.toIso8601String(),
      'cache_valid': isSheetCacheValid(sheetId),
      'is_loading': isSheetLoading(sheetId),
    };
  }

  // Get all sheets summary
  Map<String, dynamic> getAllSheetsSummary() {
    return Map.fromEntries(_sheetData.keys
        .map((sheetId) => MapEntry(sheetId, getSheetSummary(sheetId))));
  }

  // State management helpers
  void _setLoading(bool loading) {
    if (_isLoading != loading) {
      _isLoading = loading;
      notifyListeners();
    }
  }

  void _setSheetLoading(String sheetId, bool loading) {
    if (_sheetLoadingStates[sheetId] != loading) {
      _sheetLoadingStates[sheetId] = loading;
      notifyListeners();
    }
  }

  void _clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  void clearError() {
    _clearError();
  }

  // Utility methods for filtering (client-side for better performance)
  List<Map<String, dynamic>> filterSheetData(
      String sheetId, Map<String, String> filters) {
    final data = _sheetData[sheetId] ?? [];
    
    if (filters.isEmpty) return data;
    
    return data.where((record) {
      return filters.entries.every((filter) {
        final field = filter.key;
        final value = filter.value.toLowerCase();
        final recordValue = record[field]?.toString().toLowerCase() ?? '';
        return recordValue.contains(value);
      });
    }).toList();
  }

  // Get filtered and sorted data for a sheet
  List<Map<String, dynamic>> getProcessedSheetData(
    String sheetId, {
    Map<String, String>? filters,
    String? sortField,
    bool sortAscending = true,
  }) {
    List<Map<String, dynamic>> data = List.from(_sheetData[sheetId] ?? []);
    
    // Apply filters
    if (filters != null && filters.isNotEmpty) {
      data = filterSheetData(sheetId, filters);
    }
    
    // Apply sorting
    if (sortField != null) {
      data.sort((a, b) {
        final aValue = a[sortField]?.toString() ?? '';
        final bValue = b[sortField]?.toString() ?? '';
        
        // Try to parse as numbers for numeric sorting
        final aNum = double.tryParse(aValue);
        final bNum = double.tryParse(bValue);
        
        int comparison;
        if (aNum != null && bNum != null) {
          comparison = aNum.compareTo(bNum);
        } else {
          comparison = aValue.compareTo(bValue);
        }
        
        return sortAscending ? comparison : -comparison;
      });
    }
    
    return data;
  }

  // Cleanup
  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }
}