import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import '../services/supabase_service.dart';

class ReportsPage extends StatefulWidget {
  final String userRole;
  
  const ReportsPage({super.key, this.userRole = ''});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  List<Map<String, dynamic>> _reports = [];
  List<Map<String, dynamic>> _availableProjects = [];
  
  // Pagination variables
  int _currentPage = 0;
  final int _itemsPerPage = 10;
  
  // Search and filter variables
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  DateTime? _fromDate;
  DateTime? _toDate;
  
  List<Map<String, dynamic>> get _filteredItems {
    return _reports.where((report) {
      // Search query check
      bool searchMatch = true;
      if (_searchQuery.isNotEmpty) {
        final type = (report['type'] ?? '').toLowerCase();
        final reportedFor = (report['reported_for'] ?? '').toLowerCase();
        final notes = (report['notes'] ?? '').toLowerCase();
        
        searchMatch = type.contains(_searchQuery.toLowerCase()) ||
                     reportedFor.contains(_searchQuery.toLowerCase()) ||
                     notes.contains(_searchQuery.toLowerCase());
      }
      
      // Date filter check
      bool dateMatch = true;
      if (_fromDate != null || _toDate != null) {
        final reportDateStr = report['uploaded_at'];
        if (reportDateStr != null) {
          final reportDate = DateTime.tryParse(reportDateStr);
          if (reportDate != null) {
            if (_fromDate != null && reportDate.isBefore(_fromDate!)) {
              dateMatch = false;
            }
            if (_toDate != null && reportDate.isAfter(_toDate!.add(const Duration(days: 1)))) {
              dateMatch = false;
            }
          }
        }
      }
      
      return searchMatch && dateMatch;
    }).toList();
  }
  
  int get _totalPages => (_filteredItems.length / _itemsPerPage).ceil();
  
  List<Map<String, dynamic>> get _paginatedItems {
    final startIndex = _currentPage * _itemsPerPage;
    final endIndex = (startIndex + _itemsPerPage).clamp(0, _filteredItems.length);
    return _filteredItems.sublist(startIndex, endIndex);
  }

  @override
  void initState() {
    super.initState();
    _loadReports();
    _loadAvailableProjects();
    _searchController.addListener(_onSearchChanged);
  }
  
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
  
  void _onSearchChanged() {
    if (mounted) {
      setState(() {
        _searchQuery = _searchController.text;
        _currentPage = 0;
      });
    }
  }

  // Load available projects from Supabase
  Future<void> _loadAvailableProjects() async {
    try {
      // Use safe query method
      final response = await SupabaseService.safeQuery(
        'projects',
        orderBy: 'created_at',
        ascending: false,
      );
      
      if (response.isNotEmpty) {
        Map<String, Map<String, dynamic>> uniqueProjects = {};
        
        for (var project in response) {
          // Only include approved projects
          if (project['approved_by_sk_chairman'] == true) {
            final projectName = project['name'] ?? project['program_name'] ?? 'Unnamed Project';
            
            if (!uniqueProjects.containsKey(projectName)) {
              uniqueProjects[projectName] = {
                'programName': projectName,
                'status': project['status'] ?? 'Unknown',
                'startForm': project['start_form'],
                'startDate': project['start_date'],
                'endDate': project['end_date'],
                'projectDetails': project['description'] ?? project['project_details'],
              };
            }
          }
        }
        
        if (mounted) {
          setState(() {
            _availableProjects = uniqueProjects.values.toList();
          });
        }
        
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('projects', json.encode(_availableProjects));
      } else {
        // Load from local storage
        await _loadProjectsFromLocal();
      }
    } catch (e) {
      debugPrint('Error loading projects from Supabase: $e');
      await _loadProjectsFromLocal();
    }
  }
  
  // Load projects from local storage
  Future<void> _loadProjectsFromLocal() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? projectsJson = prefs.getString("projects");

      if (projectsJson != null && projectsJson.isNotEmpty) {
        final decoded = json.decode(projectsJson);
        if (decoded is List && mounted) {
          setState(() {
            _availableProjects = List<Map<String, dynamic>>.from(decoded);
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading projects from local storage: $e');
    }
  }

  // Load reports from Supabase
  Future<void> _loadReports() async {
    try {
      // Use safe query method
      final response = await SupabaseService.safeQuery(
        'reports',
        orderBy: 'uploaded_at',
        ascending: false,
      );
      
      if (response.isNotEmpty) {
        if (mounted) {
          setState(() {
            _reports = response.map((r) => {
              'id': r['id'],
              'type': r['type'],
              'reported_for': r['reported_for'],
              'notes': r['notes'],
              'uploaded_at': r['uploaded_at'],
              'filename': r['filename'],
              'created_by': r['created_by'],
            }).toList();
          });
        }
        
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('reports', json.encode(_reports));
        debugPrint('Loaded ${_reports.length} reports from Supabase');
      } else {
        // Load from local storage
        await _loadReportsFromLocal();
      }
    } catch (e) {
      debugPrint('Error loading reports from Supabase: $e');
      await _loadReportsFromLocal();
    }
  }
  
  // Load reports from local storage
  Future<void> _loadReportsFromLocal() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? reportsJson = prefs.getString("reports");
      
      if (reportsJson != null && reportsJson.isNotEmpty) {
        final decoded = json.decode(reportsJson);
        if (decoded is List && mounted) {
          setState(() {
            _reports = List<Map<String, dynamic>>.from(decoded);
          });
          debugPrint('Loaded ${_reports.length} reports from local storage');
        }
      }
    } catch (e) {
      debugPrint('Error loading reports from local storage: $e');
    }
  }


  // Save report to Supabase
  Future<void> _saveReport(Map<String, dynamic> report, {int? reportId}) async {
    try {
      // Get current user ID from SharedPreferences
      SharedPreferences prefs = await SharedPreferences.getInstance();
      int? currentUserId = prefs.getInt('user_id');
      
      final reportData = {
        'type': report['type'],
        'reported_for': report['reported_for'],
        'notes': report['notes'],
        'filename': report['filename'],
      };
      
      // Add created_by only for new reports
      if (reportId == null && currentUserId != null) {
        reportData['created_by'] = currentUserId;
      }
      
      bool success = false;
      
      if (reportId != null) {
        // Use safe update method
        success = await SupabaseService.safeUpdate('reports', reportData, 'id', reportId);
      } else {
        // Use safe insert method
        success = await SupabaseService.safeInsert('reports', reportData);
      }
      
      if (!success) {
        // Save locally if Supabase fails
        if (reportId != null) {
          // Update existing report locally
          final index = _reports.indexWhere((r) => r['id'] == reportId);
          if (index != -1) {
            _reports[index] = {..._reports[index], ...reportData};
          }
        } else {
          // Add new report locally
          reportData['id'] = DateTime.now().millisecondsSinceEpoch;
          reportData['uploaded_at'] = DateTime.now().toIso8601String();
          _reports.insert(0, reportData);
        }
        
        // Save to local storage
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('reports', json.encode(_reports));
        
        setState(() {});
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${reportId != null ? 'Report updated' : 'Report added'} locally (will sync when online)'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }
      
      await _loadReports();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(reportId != null ? 'Report updated successfully' : 'Report added successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving report: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving report: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }



  // -------------------------------
  // File Picker Function
  // -------------------------------
  Future<Map<String, String>?> _pickFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'txt', 'jpg', 'jpeg', 'png'],
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty && result.files.single.path != null) {
        final file = result.files.single;
        
        // Copy file to app's local storage for permanent access
        final permanentPath = await _copyFileToLocalStorage(file.path!, file.name);
        
        return {
          'fileName': file.name,
          'filePath': permanentPath,
          'fileSize': file.size.toString(),
        };
      }
      return null;
    } catch (e) {
      debugPrint("Error picking file: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error selecting file: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return null;
    }
  }

  // Copy file to app's local storage
  Future<String> _copyFileToLocalStorage(String sourcePath, String fileName) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final permanentPath = '${appDir.path}/reports/$fileName';
      
      await Directory('${appDir.path}/reports').create(recursive: true);
      
      final sourceFile = File(sourcePath);
      final permanentFile = File(permanentPath);
      await sourceFile.copy(permanentFile.path);
      
      return permanentPath;
    } catch (e) {
      debugPrint('Error copying file: $e');
      throw Exception('Could not save file: $e');
    }
  }

  // Open file in browser/viewer
  Future<void> _openFile(String filePath) async {
    if (!mounted) return;
    
    // Show permission dialog
    final shouldOpen = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Open File'),
        content: const Text('Do you want to open this file in an external viewer?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    
    if (shouldOpen != true) return;
    
    try {
      final file = File(filePath);
      if (await file.exists()) {
        final uri = Uri.file(filePath);
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('File not found.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error opening file: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open file. Please install an appropriate app to view this file type.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Get icon for file type
  IconData _getFileIcon(String fileName) {
    if (fileName.toLowerCase().endsWith('.pdf')) return Icons.picture_as_pdf;
    if (fileName.toLowerCase().endsWith('.doc') || fileName.toLowerCase().endsWith('.docx')) return Icons.description;
    if (fileName.toLowerCase().endsWith('.jpg') || fileName.toLowerCase().endsWith('.jpeg') || fileName.toLowerCase().endsWith('.png')) return Icons.image;
    return Icons.insert_drive_file;
  }

  // Get current date in formatted string
  String _getCurrentDate() {
    final now = DateTime.now();
    return "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
  }

  void _showReportDialog({Map<String, dynamic>? report, int? index}) {
    final TextEditingController reportTypeController = TextEditingController(text: report?['type'] ?? '');
    final TextEditingController reportedForController = TextEditingController(text: report?['reported_for'] ?? '');
    final TextEditingController notesController = TextEditingController(text: report?['notes'] ?? '');

    // File info
    String? selectedFileName = report?['filename'];
    String? selectedFilePath = report?['filename'];

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter dialogSetState) {
            
            Future<void> selectFile() async {
              Map<String, String>? fileInfo = await _pickFile();
              if (fileInfo != null) {
                dialogSetState(() {
                  selectedFileName = fileInfo['fileName'];
                  selectedFilePath = fileInfo['filePath'];
                });
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              title: Text(report == null ? "New Report" : "Edit Report"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Report Details",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(height: 15),

                    // Report Type *
                    TextField(
                      controller: reportTypeController,
                      decoration: const InputDecoration(
                        labelText: "Report Type *",
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Reported For *
                    TextField(
                      controller: reportedForController,
                      decoration: const InputDecoration(
                        labelText: "Reported For *",
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Notes
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(
                        labelText: "Notes",
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 15),

                    // Upload File Section
                    const Text(
                      "Upload File (optional)",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(height: 10),

                    if (selectedFileName != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(8),
                          color: Colors.grey.shade50,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Current File",
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(_getFileIcon(selectedFileName!), color: Colors.orange),
                                const SizedBox(width: 10),
                                Expanded(child: Text(selectedFileName!)),
                                IconButton(
                                  icon: const Icon(Icons.visibility, color: Colors.blue),
                                  onPressed: () => _openFile(selectedFilePath!),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              "Uploading or new files will replace the current one.",
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    ElevatedButton.icon(
                      onPressed: selectFile,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      icon: const Icon(Icons.cloud_upload),
                      label: const Text("Upload File"),
                    ),
                    const SizedBox(height: 15),

                    const Divider(),
                    const SizedBox(height: 10),


                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    if (reportTypeController.text.isEmpty) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter Report Type')),
                        );
                      }
                      return;
                    }
                    
                    if (reportedForController.text.isEmpty) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter Reported For')),
                        );
                      }
                      return;
                    }
                    
                    final newReport = {
                      'type': reportTypeController.text,
                      'reported_for': reportedForController.text,
                      'notes': notesController.text,
                      'filename': selectedFileName,
                    };

                    Navigator.pop(context);
                    
                    final reportId = report?['id'];
                    await _saveReport(newReport, reportId: reportId);
                  },
                  child: Text(report == null ? "Add Report" : "Save Changes"),
                ),
              ],
            );
          },
        );
      },
    );
  }



  void _deleteReport(int index) async {
    final report = _reports[index];
    final reportId = report['id'];
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Report"),
        content: const Text("Are you sure you want to delete this report?"),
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
              Navigator.pop(context);
              
              try {
                // Use safe delete method
                final success = await SupabaseService.safeDelete('reports', 'id', reportId);
                
                if (!success) {
                  // Delete locally if Supabase fails
                  _reports.removeAt(index);
                  
                  // Save to local storage
                  SharedPreferences prefs = await SharedPreferences.getInstance();
                  await prefs.setString('reports', json.encode(_reports));
                  
                  setState(() {});
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Report deleted locally (will sync when online)'),
                        backgroundColor: Colors.orange,
                      ),
                    );
                  }
                  return;
                }
                
                await _loadReports();
                
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Report deleted successfully'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
                debugPrint('Error deleting report: $e');
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error deleting report: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text("Delete"),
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
        height: double.infinity,
        width: double.infinity,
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
                // Title Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Reports",
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue,
                      ),
                    ),
                    if (widget.userRole != 'Treasurer' && widget.userRole != 'BMO')
                      ElevatedButton.icon(
                        onPressed: () => _showReportDialog(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.add, color: Colors.white),
                        label: const Text(
                          "New Report",
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),

                // Search Bar and Date Filters
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search reports...',
                          prefixIcon: const Icon(Icons.search),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // From Date
                    InkWell(
                      onTap: () async {
                        final DateTime? picked = await showDatePicker(
                          context: context,
                          initialDate: _fromDate ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setState(() {
                            _fromDate = picked;
                            _currentPage = 0;
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.grey.shade400),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today, size: 16),
                            const SizedBox(width: 4),
                            Text(
                              _fromDate != null ? DateFormat('MM/dd/yy').format(_fromDate!) : 'From',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // To Date
                    InkWell(
                      onTap: () async {
                        final DateTime? picked = await showDatePicker(
                          context: context,
                          initialDate: _toDate ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setState(() {
                            _toDate = picked;
                            _currentPage = 0;
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.grey.shade400),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today, size: 16),
                            const SizedBox(width: 4),
                            Text(
                              _toDate != null ? DateFormat('MM/dd/yy').format(_toDate!) : 'To',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_fromDate != null || _toDate != null)
                      IconButton(
                        onPressed: () {
                          setState(() {
                            _fromDate = null;
                            _toDate = null;
                            _currentPage = 0;
                          });
                        },
                        icon: const Icon(Icons.clear, color: Colors.red),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // Reports Table
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      await _loadReports();
                      await _loadAvailableProjects();
                    },
                    child: _filteredItems.isEmpty
                        ? Center(
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(height: MediaQuery.of(context).size.height / 4),
                                Text(
                                  "No reports found.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Colors.grey[700],
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                                const Text(
                                  "\nPull down to refresh.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: SingleChildScrollView(
                                child: DataTable(
                                  columnSpacing: 20,
                                  headingRowHeight: 50,
                                  dataRowHeight: 60,
                                  columns: const [
                                    DataColumn(label: Text('Type', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Reported For', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Notes', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Uploaded', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('File', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                                  ],
                                  rows: _paginatedItems.map((report) {
                                    return DataRow(
                                      cells: [
                                        DataCell(SizedBox(width: 120, child: Text(report['type'] ?? 'N/A', overflow: TextOverflow.ellipsis))),
                                        DataCell(SizedBox(width: 120, child: Text(report['reported_for'] ?? 'N/A', overflow: TextOverflow.ellipsis))),
                                        DataCell(SizedBox(width: 150, child: Text(report['notes'] ?? 'No notes', overflow: TextOverflow.ellipsis, maxLines: 2, style: const TextStyle(fontSize: 12)))),
                                        DataCell(Text(report['uploaded_at'] != null ? DateFormat('MM/dd/yy').format(DateTime.parse(report['uploaded_at'])) : 'N/A', style: const TextStyle(fontSize: 12))),
                                        DataCell(
                                          report['filename'] != null
                                              ? Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(_getFileIcon(report['filename']), size: 16, color: Colors.orange),
                                                    const SizedBox(width: 4),
                                                    Flexible(child: Text(report['filename'], overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10))),
                                                  ],
                                                )
                                              : const Text('No file', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                        ),
                                        DataCell(Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (report['filename'] != null)
                                              IconButton(onPressed: () => _openFile(report['filename']), icon: const Icon(Icons.visibility, size: 18, color: Colors.blue)),
                                            if (widget.userRole != 'Treasurer' && widget.userRole != 'BMO') ...[
                                              IconButton(onPressed: () => _showReportDialog(report: report, index: _reports.indexOf(report)), icon: const Icon(Icons.edit, color: Colors.orange, size: 18)),
                                              IconButton(onPressed: () => _deleteReport(_reports.indexOf(report)), icon: const Icon(Icons.delete, color: Colors.red, size: 18)),
                                            ],
                                          ]
                                        )),
                                      ],
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
                
                // Pagination Controls
                if (_totalPages > 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          onPressed: _currentPage > 0 ? () => setState(() => _currentPage--) : null,
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Text('${_currentPage + 1} of $_totalPages'),
                        IconButton(
                          onPressed: _currentPage < _totalPages - 1 ? () => setState(() => _currentPage++) : null,
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }


}