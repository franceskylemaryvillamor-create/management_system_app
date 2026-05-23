import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_service.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';

class LogbookPage extends StatefulWidget {
  final String username;
  final bool isChairman;
  final String userRole;

  const LogbookPage({
    super.key,
    required this.username,
    this.isChairman = false,
    this.userRole = 'user',
  });

  @override
  State<LogbookPage> createState() => _LogbookPageState();
}

class _LogbookPageState extends State<LogbookPage> {
  List<Map<String, String>> _localLogbooks = [];
  List<Map<String, dynamic>> _supabaseLogbooks = [];
  List<Map<String, dynamic>> _activities = [];
  bool _isLoading = false;
  final ScrollController _scrollController = ScrollController();
  
  // Form controllers
  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _middleNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _timeInController = TextEditingController();
  final TextEditingController _timeOutController = TextEditingController();
  final TextEditingController _concernController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  String? _selectedSitio;
  List<String> _sitios = [];
  
  // File picker
  final ImagePicker _picker = ImagePicker();
  final List<XFile> _selectedImages = [];
  
  // Filters
  final TextEditingController _searchController = TextEditingController();
  String? _filterSitio;
  DateTime? _filterFromDate;
  DateTime? _filterToDate;
  
  // Statistics
  int _totalEntries = 0;
  int _todayEntries = 0;
  int _monthEntries = 0;
  int _withEvidenceEntries = 0;
  
  // Pagination
  int _currentPage = 0;
  final int _itemsPerPage = 10;
  
  // Realtime subscription
  RealtimeChannel? _logbookChannel;

  @override
  void initState() {
    super.initState();
    _loadLocalLogbooks();
    _loadSupabaseLogbooks();
    _loadActivities();
    _loadSitios();
    _setupRealtimeListeners();
  }
  
  @override
  void dispose() {
    _logbookChannel?.unsubscribe();
    _scrollController.dispose();
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _timeInController.dispose();
    _timeOutController.dispose();
    _concernController.dispose();
    _searchController.dispose();
    super.dispose();
  }
  
  // Load sitios from Supabase
  Future<void> _loadSitios() async {
    try {
      // Use safe query method
      final response = await SupabaseService.safeQuery(
        'sitios',
        select: 'name',
        orderBy: 'name',
        ascending: true,
      );
      
      if (response.isNotEmpty && mounted) {
        setState(() {
          _sitios = response.map((sitio) => sitio['name'].toString()).toList();
        });
        
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('sitios', json.encode(_sitios));
      } else {
        // Load from local storage or use defaults
        await _loadSitiosFromLocal();
      }
    } catch (e) {
      debugPrint('Error loading sitios from Supabase: $e');
      await _loadSitiosFromLocal();
    }
  }
  
  // Load sitios from local storage or use defaults
  Future<void> _loadSitiosFromLocal() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? sitiosJson = prefs.getString('sitios');
      
      if (sitiosJson != null && sitiosJson.isNotEmpty && mounted) {
        final decoded = json.decode(sitiosJson);
        if (decoded is List) {
          setState(() {
            _sitios = List<String>.from(decoded);
          });
          return;
        }
      }
    } catch (e) {
      debugPrint('Error loading sitios from local storage: $e');
    }
    
    // Use default fallback data
    if (mounted) {
      setState(() {
        _sitios = [
          'Asana', 'Yakal', 'Bamboo', 'Mahogany', 'Narra',
          'Molave', 'Ipil', 'Talisay', 'Banaba', 'Kamagong'
        ];
      });
      
      // Save defaults to local storage
      try {
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('sitios', json.encode(_sitios));
      } catch (e) {
        debugPrint('Error saving default sitios: $e');
      }
    }
  }

  void _setupRealtimeListeners() {
    _logbookChannel = SupabaseService.client
      .channel('logbook_changes')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'logbook',
        callback: (payload) {
          debugPrint('Logbook change detected: ${payload.eventType}');
          _loadSupabaseLogbooks();
        },
      )
      .subscribe();
  }

  Future<void> _loadLocalLogbooks() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? logbooksJson = prefs.getString("logbooks");

    if (logbooksJson != null) {
      List<dynamic> decodedList = json.decode(logbooksJson);
      setState(() {
        _localLogbooks = decodedList.map((item) {
          Map<String, dynamic> map = Map<String, dynamic>.from(item);
          return map.map((key, value) => MapEntry(key, value.toString()));
        }).toList();
      });
    } else {
      setState(() => _localLogbooks = []);
    }
  }

  Future<void> _loadSupabaseLogbooks() async {
    setState(() => _isLoading = true);
    try {
      // Use safe query method
      final response = await SupabaseService.safeQuery(
        'logbook',
        orderBy: 'created_at',
        ascending: false,
      );
      
      List<Map<String, dynamic>> entries = response;
      
      // Calculate statistics
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final firstDayOfMonth = DateTime(now.year, now.month, 1);
      
      int total = entries.length;
      int todayCount = 0;
      int monthCount = 0;
      int withEvidenceCount = 0;
      
      for (var entry in entries) {
        try {
          final entryDate = DateTime.parse(entry['date']);
          
          if (entryDate.year == today.year && entryDate.month == today.month && entryDate.day == today.day) {
            todayCount++;
          }
          
          if (entryDate.isAfter(firstDayOfMonth.subtract(const Duration(days: 1)))) {
            monthCount++;
          }
          
          if (entry['evidence_files'] != null && entry['evidence_files'].toString().isNotEmpty) {
            withEvidenceCount++;
          }
        } catch (e) {}
      }
      
      // Remove duplicates using Set and ID-based deduplication
      final seen = <String>{};
      final deduplicatedEntries = entries.where((entry) {
        final id = entry['id']?.toString();
        if (id != null && seen.contains(id)) {
          return false;
        }
        if (id != null) seen.add(id);
        return true;
      }).toList();
      
      setState(() {
        _supabaseLogbooks = deduplicatedEntries;
        _totalEntries = deduplicatedEntries.length;
        _todayEntries = todayCount;
        _monthEntries = monthCount;
        _withEvidenceEntries = withEvidenceCount;
        _isLoading = false;
      });
      
      // Save to local storage for offline access
      if (entries.isNotEmpty) {
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('supabase_logbooks', json.encode(entries));
      }
    } catch (e) {
      debugPrint('Error loading logbooks from Supabase: $e');
      // Try to load from local storage
      await _loadLogbooksFromLocal();
    }
  }
  
  // Load logbooks from local storage
  Future<void> _loadLogbooksFromLocal() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? logbooksJson = prefs.getString('supabase_logbooks');
      
      if (logbooksJson != null && logbooksJson.isNotEmpty) {
        final decoded = json.decode(logbooksJson);
        if (decoded is List) {
          List<Map<String, dynamic>> entries = List<Map<String, dynamic>>.from(decoded);
          
          // Calculate statistics
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final firstDayOfMonth = DateTime(now.year, now.month, 1);
          
          int total = entries.length;
          int todayCount = 0;
          int monthCount = 0;
          int withEvidenceCount = 0;
          
          for (var entry in entries) {
            try {
              final entryDate = DateTime.parse(entry['date']);
              
              if (entryDate.year == today.year && entryDate.month == today.month && entryDate.day == today.day) {
                todayCount++;
              }
              
              if (entryDate.isAfter(firstDayOfMonth.subtract(const Duration(days: 1)))) {
                monthCount++;
              }
              
              if (entry['evidence_files'] != null && entry['evidence_files'].toString().isNotEmpty) {
                withEvidenceCount++;
              }
            } catch (e) {}
          }
          
          // Remove duplicates using Set and ID-based deduplication
          final seen = <String>{};
          final deduplicatedEntries = entries.where((entry) {
            final id = entry['id']?.toString();
            if (id != null && seen.contains(id)) {
              return false;
            }
            if (id != null) seen.add(id);
            return true;
          }).toList();
          
          setState(() {
            _supabaseLogbooks = deduplicatedEntries;
            _totalEntries = deduplicatedEntries.length;
            _todayEntries = todayCount;
            _monthEntries = monthCount;
            _withEvidenceEntries = withEvidenceCount;
            _isLoading = false;
          });
          
          debugPrint('Loaded ${entries.length} logbook entries from local storage');
          return;
        }
      }
    } catch (e) {
      debugPrint('Error loading logbooks from local storage: $e');
    }
    
    // No data available
    setState(() {
      _supabaseLogbooks = [];
      _totalEntries = 0;
      _todayEntries = 0;
      _monthEntries = 0;
      _withEvidenceEntries = 0;
      _isLoading = false;
    });
  }

  Future<void> _loadActivities() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<Map<String, dynamic>> activities = [];

    // Load projects
    String? projectsJson = prefs.getString("projects");
    if (projectsJson != null) {
      try {
        List<dynamic> projects = json.decode(projectsJson);
        for (var project in projects) {
          activities.add({
            'type': 'Project',
            'icon': Icons.folder,
            'color': Colors.blue,
            'title': project['name'] ?? project['program_name'] ?? 'Unnamed Project',
            'date': project['created_at'] ?? project['start_date'] ?? DateTime.now().toIso8601String(),
          });
        }
      } catch (e) {}
    }

    // Load reports
    String? reportsJson = prefs.getString("reports");
    if (reportsJson != null) {
      try {
        List<dynamic> reports = json.decode(reportsJson);
        for (var report in reports) {
          activities.add({
            'type': 'Report',
            'icon': Icons.description,
            'color': Colors.green,
            'title': report['report_type'] ?? report['reportType'] ?? 'Unnamed Report',
            'date': report['created_at'] ?? report['date'] ?? DateTime.now().toIso8601String(),
          });
        }
      } catch (e) {}
    }

    // Load budget transactions
    String? incomeJson = prefs.getString('income_transactions');
    if (incomeJson != null) {
      try {
        List<dynamic> transactions = json.decode(incomeJson);
        for (var t in transactions) {
          activities.add({
            'type': 'Income',
            'icon': Icons.arrow_downward,
            'color': Colors.green,
            'title': '${t['description'] ?? 'Income'} - ₱${t['amount']}',
            'date': t['date'] ?? DateTime.now().toIso8601String(),
          });
        }
      } catch (e) {}
    }

    String? expenseJson = prefs.getString('expense_transactions');
    if (expenseJson != null) {
      try {
        List<dynamic> transactions = json.decode(expenseJson);
        for (var t in transactions) {
          activities.add({
            'type': 'Expense',
            'icon': Icons.arrow_upward,
            'color': Colors.red,
            'title': '${t['description'] ?? 'Expense'} - ₱${t['amount']}',
            'date': t['date'] ?? DateTime.now().toIso8601String(),
          });
        }
      } catch (e) {}
    }

    // Sort by date (newest first)
    activities.sort((a, b) => b['date'].compareTo(a['date']));

    setState(() {
      _activities = activities;
    });
  }

  Future<void> _addEntry() async {
    if (_firstNameController.text.isEmpty || _lastNameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('First name and last name are required'), backgroundColor: Colors.red),
      );
      return;
    }
    
    setState(() => _isLoading = true);
    
    try {
      String? evidenceFilesJson;
      if (_selectedImages.isNotEmpty) {
        List<String> evidencePaths = _selectedImages.map((img) => img.path).toList();
        evidenceFilesJson = json.encode(evidencePaths);
      }
      
      final entryData = {
        'first_name': _firstNameController.text.trim(),
        'middle_name': _middleNameController.text.trim().isEmpty ? null : _middleNameController.text.trim(),
        'last_name': _lastNameController.text.trim(),
        'sitio': _selectedSitio,
        'time_in': _timeInController.text.trim().isEmpty ? null : _timeInController.text.trim(),
        'time_out': _timeOutController.text.trim().isEmpty ? null : _timeOutController.text.trim(),
        'date': DateFormat('yyyy-MM-dd').format(_selectedDate),
        'concern': _concernController.text.trim().isEmpty ? null : _concernController.text.trim(),
        'evidence_files': evidenceFilesJson,
      };
      
      // Use safe insert method
      final success = await SupabaseService.safeInsert('logbook', entryData);
      
      if (!success) {
        // Save locally if Supabase fails
        entryData['id'] = DateTime.now().millisecondsSinceEpoch as String?;
        _supabaseLogbooks.insert(0, entryData);
        
        // Save to local storage
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('supabase_logbooks', json.encode(_supabaseLogbooks));
        
        // Update statistics
        _totalEntries = _supabaseLogbooks.length;
        final today = DateTime.now();
        _todayEntries = _supabaseLogbooks.where((entry) {
          try {
            final entryDate = DateTime.parse(entry['date']);
            return entryDate.year == today.year && 
                   entryDate.month == today.month && 
                   entryDate.day == today.day;
          } catch (e) {
            return false;
          }
        }).length;
        
        setState(() {});
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Entry saved locally (will sync when online)'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }
      
      _firstNameController.clear();
      _middleNameController.clear();
      _lastNameController.clear();
      _timeInController.clear();
      _timeOutController.clear();
      _concernController.clear();
      _selectedSitio = null;
      _selectedImages.clear();
      _selectedDate = DateTime.now();
      
      await _loadSupabaseLogbooks();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Entry added successfully'), backgroundColor: Colors.green),
        );
      }
      
    } catch (e) {
      debugPrint('Error adding entry: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteEntry(String entryId) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Entry'),
        content: const Text('Are you sure you want to delete this entry?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () async {
              try {
                // Use safe delete method
                final success = await SupabaseService.safeDelete('logbook', 'id', entryId);
                
                if (!success) {
                  // Delete locally if Supabase fails
                  _supabaseLogbooks.removeWhere((entry) => entry['id'].toString() == entryId);
                  
                  // Save to local storage
                  SharedPreferences prefs = await SharedPreferences.getInstance();
                  await prefs.setString('supabase_logbooks', json.encode(_supabaseLogbooks));
                  
                  setState(() {
                    _totalEntries = _supabaseLogbooks.length;
                  });
                  
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Entry deleted locally (will sync when online)'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }
                Navigator.pop(context);
                await _loadSupabaseLogbooks();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Entry deleted'), backgroundColor: Colors.green),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickImages() async {
    final List<XFile> images = await _picker.pickMultiImage(maxWidth: 1200, maxHeight: 1200, imageQuality: 85);
    if (images.isNotEmpty) {
      setState(() => _selectedImages.addAll(images));
    }
  }

  void _removeImage(int index) {
    setState(() => _selectedImages.removeAt(index));
  }

  void _viewSelectedImage(int index) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              backgroundColor: Colors.black87,
              title: Text('Image ${index + 1} of ${_selectedImages.length}'),
              leading: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Container(
              width: MediaQuery.of(context).size.width * 0.9,
              height: MediaQuery.of(context).size.height * 0.7,
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(12)),
              child: PageView.builder(
                itemCount: _selectedImages.length,
                controller: PageController(initialPage: index),
                itemBuilder: (context, i) {
                  return InteractiveViewer(
                    panEnabled: true,
                    minScale: 0.5,
                    maxScale: 4.0,
                    child: Center(
                      child: Image.file(
                        File(_selectedImages[i].path),
                        fit: BoxFit.contain,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEvidenceImages(List<dynamic> imagePaths) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              backgroundColor: Colors.black87,
              title: const Text('Evidence Photos'),
              leading: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Container(
              width: MediaQuery.of(context).size.width * 0.9,
              height: MediaQuery.of(context).size.height * 0.7,
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(12)),
              child: PageView.builder(
                itemCount: imagePaths.length,
                itemBuilder: (context, index) {
                  return InteractiveViewer(
                    panEnabled: true,
                    minScale: 0.5,
                    maxScale: 4.0,
                    child: Center(
                      child: Image.file(
                        File(imagePaths[index]),
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.broken_image, size: 64, color: Colors.white),
                                SizedBox(height: 16),
                                Text('Image not found', style: TextStyle(color: Colors.white)),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _getFilteredEntries() {
    List<Map<String, dynamic>> filtered = List.from(_supabaseLogbooks);
    
    if (_searchController.text.isNotEmpty) {
      final searchLower = _searchController.text.toLowerCase();
      filtered = filtered.where((entry) {
        final firstName = (entry['first_name'] ?? '').toString().toLowerCase();
        final lastName = (entry['last_name'] ?? '').toString().toLowerCase();
        return firstName.contains(searchLower) || lastName.contains(searchLower);
      }).toList();
    }
    
    if (_filterSitio != null) {
      filtered = filtered.where((entry) => entry['sitio'] == _filterSitio).toList();
    }
    
    if (_filterFromDate != null) {
      filtered = filtered.where((entry) {
        try {
          final entryDate = DateTime.parse(entry['date']);
          return entryDate.isAfter(_filterFromDate!.subtract(const Duration(days: 1)));
        } catch (e) {
          return true;
        }
      }).toList();
    }
    
    if (_filterToDate != null) {
      filtered = filtered.where((entry) {
        try {
          final entryDate = DateTime.parse(entry['date']);
          return entryDate.isBefore(_filterToDate!.add(const Duration(days: 1)));
        } catch (e) {
          return true;
        }
      }).toList();
    }
    
    return filtered;
  }
  
  List<Map<String, dynamic>> _getPaginatedEntries() {
    final filtered = _getFilteredEntries();
    final startIndex = _currentPage * _itemsPerPage;
    final endIndex = (startIndex + _itemsPerPage).clamp(0, filtered.length);
    
    if (startIndex >= filtered.length) return [];
    return filtered.sublist(startIndex, endIndex);
  }
  
  int _getTotalPages() {
    final filtered = _getFilteredEntries();
    return (filtered.length / _itemsPerPage).ceil();
  }

  Future<void> _clearLocalLogs() async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Clear Local Logs"),
        content: const Text(
            "Are you sure you want to remove ALL local logbook entries?\nThis action cannot be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              SharedPreferences prefs = await SharedPreferences.getInstance();
              await prefs.remove("logbooks");

              setState(() => _localLogbooks = []);

              Navigator.pop(context);
              
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Local log entries have been cleared'),
                  duration: Duration(seconds: 2),
                ),
              );
            },
            child: const Text("Clear All"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/orngbg.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                const Text(
                  "Logbook",
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  "Logged in as: ${widget.username}",
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[700],
                    fontStyle: FontStyle.italic,
                  ),
                ),
                const SizedBox(height: 20),

                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      await _loadLocalLogbooks();
                      await _loadSupabaseLogbooks();
                      await _loadActivities();
                    },
                    child: ListView(
                      children: [
                        // User Sign In & Recent Activities Section
                        Card(
                          elevation: 4,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      "User Sign In (${_localLogbooks.length})",
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blue,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_forever, color: Colors.red),
                                      onPressed: _localLogbooks.isEmpty ? null : _clearLocalLogs,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (_localLogbooks.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(16.0),
                                    child: Text(
                                      "No sign-in entries.",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Colors.grey),
                                    ),
                                  )
                                else
                                  Column(
                                    children: _localLogbooks.map((log) {
                            String timeLogged = log['time'] ?? log['notes'] ?? log['time_in'] ?? 'Unknown Time';
                            String date = log['date'] ?? 'Unknown Date';
                            String displayName = log['fullname'] ?? log['name'] ?? 'Unknown User';
                            String role = log['role'] ?? '';

                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: Colors.grey[50],
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.grey.shade200),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.phone_android, color: Colors.orange, size: 20),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Expanded(child: Text(displayName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
                                                      if (role.isNotEmpty)
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                          decoration: BoxDecoration(
                                                            color: Colors.orange.withOpacity(0.2),
                                                            borderRadius: BorderRadius.circular(12),
                                                            border: Border.all(color: Colors.orange.withOpacity(0.5)),
                                                          ),
                                                          child: Text(role, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.orange)),
                                                        ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text("📅 $date  ⏰ $timeLogged", style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                if (_activities.isNotEmpty) ...[
                                  const SizedBox(height: 20),
                                  const Divider(),
                                  const SizedBox(height: 10),
                                  ExpansionTile(
                                    title: const Text(
                                      "Recent Activities",
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orange,
                                      ),
                                    ),
                                    children: [
                                      SizedBox(
                                        height: 150,
                                        child: ListView.builder(
                                          itemCount: _activities.length > 10 ? 10 : _activities.length,
                                          itemBuilder: (context, index) {
                                            final activity = _activities[index];
                                            return Card(
                                              elevation: 2,
                                              margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                                              child: ListTile(
                                                dense: true,
                                                title: Text(
                                                  activity['title'],
                                                  style: const TextStyle(fontSize: 13),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                subtitle: Text(
                                                  '${activity['type']} • ${_formatDate(activity['date'])}',
                                                  style: const TextStyle(fontSize: 11),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        const Divider(thickness: 2),
                        const SizedBox(height: 20),

                        // Statistics Section
                        const Text('📊 Statistics', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blue)),
                        const SizedBox(height: 10),
                        Card(
                          elevation: 4,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Center(
                              child: Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                alignment: WrapAlignment.center,
                                children: [
                                  _buildStatCard('Total', _totalEntries, Colors.blue),
                                  _buildStatCard('Today', _todayEntries, Colors.green),
                                  _buildStatCard('This Month', _monthEntries, Colors.orange),
                                  _buildStatCard('With Evidence', _withEvidenceEntries, Colors.purple),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Add Entry Form
                        Card(
                          elevation: 4,
                          child: ExpansionTile(
                            title: const Text('➕ Add New Entry', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: TextField(controller: _firstNameController, decoration: const InputDecoration(labelText: 'First Name *', border: OutlineInputBorder()))),
                                        const SizedBox(width: 10),
                                        Expanded(child: TextField(controller: _lastNameController, decoration: const InputDecoration(labelText: 'Last Name *', border: OutlineInputBorder()))),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          flex: 1,
                                          child: DropdownButtonFormField<String>(
                                            initialValue: _selectedSitio,
                                            decoration: const InputDecoration(labelText: 'Sitio', border: OutlineInputBorder()),
                                            items: _sitios.map((s) => DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis))).toList(),
                                            onChanged: (v) => setState(() => _selectedSitio = v),
                                            isExpanded: true,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 1,
                                          child: InkWell(
                                            onTap: () async {
                                              final date = await showDatePicker(context: context, initialDate: _selectedDate, firstDate: DateTime(2000), lastDate: DateTime(2100));
                                              if (date != null) setState(() => _selectedDate = date);
                                            },
                                            child: InputDecorator(
                                              decoration: const InputDecoration(labelText: 'Date', border: OutlineInputBorder()),
                                              child: Text(DateFormat('yyyy-MM-dd').format(_selectedDate)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    TextField(controller: _concernController, maxLines: 2, decoration: const InputDecoration(labelText: 'Concern', border: OutlineInputBorder())),
                                    const SizedBox(height: 10),
                                    ElevatedButton.icon(
                                      onPressed: _pickImages,
                                      icon: const Icon(Icons.photo_library),
                                      label: Text('Photos (${_selectedImages.length})'),
                                      style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
                                    ),
                                    if (_selectedImages.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        height: 100,
                                        child: ListView.builder(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: _selectedImages.length,
                                          itemBuilder: (context, index) {
                                            return Stack(
                                              children: [
                                                GestureDetector(
                                                  onTap: () => _viewSelectedImage(index),
                                                  child: Container(
                                                    margin: const EdgeInsets.only(right: 8),
                                                    width: 100,
                                                    decoration: BoxDecoration(
                                                      border: Border.all(color: Colors.orange),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: ClipRRect(
                                                      borderRadius: BorderRadius.circular(8),
                                                      child: Image.file(
                                                        File(_selectedImages[index].path),
                                                        fit: BoxFit.cover,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Positioned(
                                                  top: 0,
                                                  right: 8,
                                                  child: GestureDetector(
                                                    onTap: () => _removeImage(index),
                                                    child: Container(
                                                      decoration: const BoxDecoration(
                                                        color: Colors.red,
                                                        shape: BoxShape.circle,
                                                      ),
                                                      child: const Icon(Icons.close, color: Colors.white, size: 20),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton(
                                        onPressed: _isLoading ? null : _addEntry,
                                        style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                                        child: const Text('Add Entry'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Filter Section
                        Card(
                          elevation: 4,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('🔍 Filters', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.orange)),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _searchController,
                                  decoration: const InputDecoration(labelText: 'Search Name', border: OutlineInputBorder(), prefixIcon: Icon(Icons.search)),
                                  onChanged: (_) => setState(() {
                                    _currentPage = 0;
                                  }),
                                ),
                                const SizedBox(height: 10),
                                DropdownButtonFormField<String>(
                                  initialValue: _filterSitio,
                                  decoration: const InputDecoration(labelText: 'Filter by Sitio', border: OutlineInputBorder()),
                                  items: [const DropdownMenuItem(value: null, child: Text('All')), ..._sitios.map((s) => DropdownMenuItem(value: s, child: Text(s)))],
                                  onChanged: (v) => setState(() {
                                    _filterSitio = v;
                                    _currentPage = 0;
                                  }),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Logbook and Concerns Section
                        Card(
                          elevation: 4,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        "Logbook and Concerns (${_getFilteredEntries().length})",
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.blue,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (_getTotalPages() > 1)
                                      Text(
                                        "Page ${_currentPage + 1}/${_getTotalPages()}",
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (_isLoading)
                                  const Center(child: CircularProgressIndicator())
                                else if (_getPaginatedEntries().isEmpty && _getFilteredEntries().isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(16.0),
                                    child: Text(
                                      "No entries found.",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Colors.grey),
                                    ),
                                  )
                                else
                                  Column(
                                    children: [
                                      ..._getPaginatedEntries().map((log) {
                            List<dynamic> evidenceFiles = [];
                            if (log['evidence_files'] != null) {
                              try {
                                if (log['evidence_files'] is String) {
                                  evidenceFiles = json.decode(log['evidence_files']);
                                } else if (log['evidence_files'] is List) {
                                  evidenceFiles = log['evidence_files'];
                                }
                              } catch (e) {
                                debugPrint('Error parsing evidence files: $e');
                              }
                            }
                            final hasEvidence = evidenceFiles.isNotEmpty;
                            String name = '${log['first_name'] ?? ''} ${log['last_name'] ?? ''}'.trim();
                            if (name.isEmpty) name = 'Unknown User';
                            String date = log['date']?.toString() ?? 'Unknown Date';
                            String timeIn = log['time_in']?.toString() ?? '';
                            String sitio = log['sitio']?.toString() ?? '';

                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: Colors.grey[50],
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.grey.shade200),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.cloud, color: Colors.blue, size: 20),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
                                                      if (sitio.isNotEmpty)
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                          decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(12)),
                                                          child: Text(sitio, style: const TextStyle(fontSize: 10)),
                                                        ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text("📅 $date${timeIn.isNotEmpty ? '  ⏰ $timeIn' : ''}", style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                                                  if (log['concern'] != null) ...[
                                                    const SizedBox(height: 4),
                                                    Text(log['concern'], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            if (hasEvidence)
                                              IconButton(
                                                icon: const Icon(Icons.image, color: Colors.blue, size: 20),
                                                onPressed: () => _showEvidenceImages(evidenceFiles),
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(),
                                              ),
                                            const SizedBox(width: 8),
                                            IconButton(
                                              icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                                              onPressed: () => _deleteEntry(log['id'].toString()),
                                              padding: EdgeInsets.zero,
                                              constraints: const BoxConstraints(),
                                            ),
                                          ],
                                        ),
                                      );
                                      }),
                                      if (_getTotalPages() > 1) ...[
                                        const SizedBox(height: 16),
                                        SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              IconButton(
                                                onPressed: _currentPage > 0 ? () {
                                                  setState(() {
                                                    _currentPage--;
                                                  });
                                                } : null,
                                                icon: const Icon(Icons.chevron_left),
                                              ),
                                              ...List.generate(_getTotalPages(), (index) {
                                                return Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 2),
                                                  child: GestureDetector(
                                                    onTap: () {
                                                      setState(() {
                                                        _currentPage = index;
                                                      });
                                                    },
                                                    child: Container(
                                                      width: 28,
                                                      height: 28,
                                                      decoration: BoxDecoration(
                                                        color: _currentPage == index ? Colors.blue : Colors.grey[200],
                                                        borderRadius: BorderRadius.circular(14),
                                                      ),
                                                      child: Center(
                                                        child: Text(
                                                          '${index + 1}',
                                                          style: TextStyle(
                                                            color: _currentPage == index ? Colors.white : Colors.black,
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 12,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              }),
                                              IconButton(
                                                onPressed: _currentPage < _getTotalPages() - 1 ? () {
                                                  setState(() {
                                                    _currentPage++;
                                                  });
                                                } : null,
                                                icon: const Icon(Icons.chevron_right),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    } catch (e) {
      return dateStr;
    }
  }

  Widget _buildStatCard(String title, int count, Color color) {
    return Container(
      width: 100,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withOpacity(0.1), color.withOpacity(0.2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(count.toString(), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 4),
          Text(title, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}