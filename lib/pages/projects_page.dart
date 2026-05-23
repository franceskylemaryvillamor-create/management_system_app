import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import '../services/supabase_service.dart';

class ProjectsPage extends StatefulWidget {
  final String userRole;
  
  const ProjectsPage({super.key, required this.userRole});

  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  List<Map<String, dynamic>> _projects = [];
  List<Map<String, dynamic>> _pendingProjects = []; // Store pending projects locally
  List<Map<String, dynamic>> _availableReports = []; // Store available reports
  String? _selectedFilter;
  
  // Pagination variables
  int _currentPage = 0;
  final int _itemsPerPage = 10;
  
  // Search functionality
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  
  List<Map<String, dynamic>> get _filteredItems {
    final allItems = [..._pendingProjects, ..._projects];
    
    return allItems.where((project) {
      // Status filter check - show all when _selectedFilter is null or "All"
      bool statusMatch = true;
      if (_selectedFilter != null && _selectedFilter != 'All') {
        statusMatch = project['status'] == _selectedFilter;
      }
      
      // Search query check
      bool searchMatch = true;
      if (_searchQuery.isNotEmpty) {
        final name = (project['name'] ?? project['program_name'] ?? '').toLowerCase();
        final details = (project['details'] ?? project['project_details'] ?? '').toLowerCase();
        final status = (project['status'] ?? '').toLowerCase();
        
        searchMatch = name.contains(_searchQuery.toLowerCase()) ||
                     details.contains(_searchQuery.toLowerCase()) ||
                     status.contains(_searchQuery.toLowerCase());
      }
      
      return statusMatch && searchMatch;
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
    _loadProjects();
    _loadPendingProjects();
    _loadAvailableReports(); // Load reports for linking
    _searchController.addListener(_onSearchChanged);
  }
  
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
  
  void _onSearchChanged() {
    setState(() {
      _searchQuery = _searchController.text;
      _currentPage = 0; // Reset to first page when searching
    });
  }

  // Load projects from Supabase and sync with local storage
  Future<void> _loadProjects() async {
    try {
      debugPrint('Loading projects from Supabase');
      
      // Use the new safe query method
      final response = await SupabaseService.safeQuery(
        'projects',
        orderBy: 'created_at',
        ascending: false,
      );
      
      debugPrint('Supabase response: ${response.length} projects found');
      
      if (response.isNotEmpty) {
        setState(() {
          _projects = response;
        });
        debugPrint('Projects loaded from Supabase: ${_projects.length}');
        
        // Save to local storage for offline access
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString("projects", json.encode(_projects));
      } else {
        // No data from Supabase, try local storage
        await _loadProjectsFromLocal();
      }
    } catch (e) {
      debugPrint('Error loading from Supabase: $e');
      // Fallback to local storage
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
        if (decoded is List) {
          setState(() {
            _projects = List<Map<String, dynamic>>.from(decoded);
          });
          debugPrint('Loaded ${_projects.length} projects from local storage');
        }
      } else {
        debugPrint('No projects found in local storage');
        setState(() {
          _projects = [];
        });
      }
    } catch (e) {
      debugPrint('Error loading projects from local storage: $e');
      setState(() {
        _projects = [];
      });
    }
  }

  // Load pending projects from local storage
  Future<void> _loadPendingProjects() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? pendingJson = prefs.getString('pending_projects');
      if (pendingJson != null && pendingJson.isNotEmpty) {
        List<dynamic> decodedList = json.decode(pendingJson);
        setState(() {
          _pendingProjects = List<Map<String, dynamic>>.from(decodedList);
        });
      }
    } catch (e) {
      debugPrint('Error loading pending projects: $e');
    }
  }
  
  // Save pending projects to local storage
  Future<void> _savePendingProjects() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('pending_projects', json.encode(_pendingProjects));
    } catch (e) {
      debugPrint('Error saving pending projects: $e');
    }
  }

  // Load available reports from SharedPrefs
  Future<void> _loadAvailableReports() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? reportsJson = prefs.getString("reports");

      if (reportsJson != null && reportsJson.isNotEmpty) {
        List<dynamic> decodedList = json.decode(reportsJson);
        setState(() {
          _availableReports = List<Map<String, dynamic>>.from(decodedList);
        });
      }
    } catch (e) {
      debugPrint('Error loading reports: $e');
    }
  }

  // Save project as pending (local only)
  Future<void> _saveProjectAsPending(Map<String, dynamic> project, {int? pendingIndex}) async {
    try {
      project['pending_id'] = DateTime.now().millisecondsSinceEpoch.toString();
      project['approval_status'] = 'Pending';
      
      if (pendingIndex == null) {
        _pendingProjects.add(project);
      } else {
        _pendingProjects[pendingIndex] = project;
      }
      
      await _savePendingProjects();
      setState(() {});
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Project submitted for chairman approval'),
            backgroundColor: Colors.blue,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving pending project: $e');
    }
  }
  
  // Show approve confirmation dialog
  void _showApproveDialog(int pendingIndex) {
    final projectName = _pendingProjects[pendingIndex]['program_name'] ?? 'this project';
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Approve Project'),
        content: Text('Are you sure you want to approve "$projectName"? This will save it to the database.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _approveProject(pendingIndex);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
  }
  
  // Show reject confirmation dialog
  void _showRejectDialog(int pendingIndex) {
    final projectName = _pendingProjects[pendingIndex]['program_name'] ?? 'this project';
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject Project'),
        content: Text('Are you sure you want to reject "$projectName"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _rejectProject(pendingIndex);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }
  
  // Approve project - save to Supabase with approved status
  Future<void> _approveProject(int pendingIndex) async {
    try {
      final pendingProject = _pendingProjects[pendingIndex];
      
      // Map to database schema
      final project = {
        'name': pendingProject['program_name'],
        'start_date': pendingProject['start_date'],
        'end_date': pendingProject['end_date'],
        'details': pendingProject['project_details'],
        'status': pendingProject['status'] ?? 'Planned',
        'filename': pendingProject['document_name'],
        'approved_by_sk_chairman': true,
        'sk_approval': 'Approved',
        'approved_at': DateTime.now().toIso8601String(),
      };
      
      // Use safe insert method
      final success = await SupabaseService.safeInsert('projects', project);
      
      if (success) {
        _pendingProjects.removeAt(pendingIndex);
        await _savePendingProjects();
        await _loadProjects();
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Project approved and saved to database'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        // Save locally if Supabase fails
        project['id'] = DateTime.now().millisecondsSinceEpoch;
        _projects.add(project);
        _pendingProjects.removeAt(pendingIndex);
        
        // Save to local storage
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('projects', json.encode(_projects));
        await _savePendingProjects();
        
        setState(() {});
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Project approved and saved locally (will sync when online)'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error approving project: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error approving project: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  // Reject project - save to Supabase with rejected status
  Future<void> _rejectProject(int pendingIndex) async {
    try {
      final pendingProject = _pendingProjects[pendingIndex];
      
      // Map to database schema and mark as rejected
      final project = {
        'name': pendingProject['program_name'],
        'start_date': pendingProject['start_date'],
        'end_date': pendingProject['end_date'],
        'details': pendingProject['project_details'],
        'status': pendingProject['status'] ?? 'Planned',
        'filename': pendingProject['document_name'],
        'approved_by_sk_chairman': false,
        'sk_approval': 'Rejected',
      };
      
      await SupabaseService.client.from('projects').insert(project);
      
      _pendingProjects.removeAt(pendingIndex);
      await _savePendingProjects();
      await _loadProjects();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Project rejected and saved to database'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error rejecting project: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error rejecting project: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  // Update project in Supabase
  Future<void> _updateSupabaseProject(
    int projectId,
    String name,
    DateTime? startDate,
    DateTime? endDate,
    String details,
    String status,
    String? filename,
  ) async {
    try {
      final updateData = {
        'name': name,
        'start_date': startDate?.toIso8601String(),
        'end_date': endDate?.toIso8601String(),
        'details': details,
        'status': status,
        'filename': filename,
      };
      
      // Use safe update method
      final success = await SupabaseService.safeUpdate('projects', updateData, 'id', projectId);
      
      if (success) {
        await _loadProjects();
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Project updated successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        // Update locally if Supabase fails
        final projectIndex = _projects.indexWhere((p) => p['id'] == projectId);
        if (projectIndex != -1) {
          _projects[projectIndex] = {..._projects[projectIndex], ...updateData};
          
          // Save to local storage
          SharedPreferences prefs = await SharedPreferences.getInstance();
          await prefs.setString('projects', json.encode(_projects));
          
          setState(() {});
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Project updated locally (will sync when online)'),
                backgroundColor: Colors.orange,
              ),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('Error updating project: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating project: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  // Delete project from Supabase
  Future<void> _deleteProjectFromSupabase(int index) async {
    try {
      final projectId = _projects[index]['id'];
      
      // Use safe delete method
      final success = await SupabaseService.safeDelete('projects', 'id', projectId);
      
      if (success) {
        await _loadProjects();
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Project deleted successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        // Delete locally if Supabase fails
        _projects.removeAt(index);
        
        // Save to local storage
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('projects', json.encode(_projects));
        
        setState(() {});
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Project deleted locally (will sync when online)'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error deleting project: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting project: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showProjectDialog({Map<String, dynamic>? project, int? index}) {
    final bool isSupabaseProject = project?['id'] != null;
    final TextEditingController programNameController =
        TextEditingController(text: project?['name'] ?? project?['program_name'] ?? '');
    final TextEditingController projectDetailsController =
        TextEditingController(text: project?['details'] ?? project?['project_details'] ?? '');

    // Date controllers
    DateTime? startDate = project?['start_date'] != null 
        ? DateTime.parse(project!['start_date']) 
        : null;
    DateTime? endDate = project?['end_date'] != null 
        ? DateTime.parse(project!['end_date']) 
        : null;

    // Initialize status
    String? initialStatus = project?['status'];
    const List<String> statusOptions = ["Planned", "On-going", "Completed"];

    // Document file info
    String? documentPath = project?['document_path'];
    String? documentName = project?['filename'] ?? project?['document_name'];

    // Linked reports
    List<String> linkedReports = project?['linked_reports']?.cast<String>() ?? [];

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter dialogSetState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              title: Text(project == null ? "New Project" : "Edit Project"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Program Name *
                    TextField(
                      controller: programNameController,
                      decoration: const InputDecoration(
                        labelText: "Program Name *",
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Start Date with Calendar
                    InkWell(
                      onTap: () async {
                        final DateTime? picked = await showDatePicker(
                          context: context,
                          initialDate: startDate ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          dialogSetState(() {
                            startDate = picked;
                          });
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: "Start Date",
                          border: OutlineInputBorder(),
                          suffixIcon: Icon(Icons.calendar_today),
                        ),
                        child: Text(
                          startDate != null 
                            ? DateFormat('yyyy-MM-dd').format(startDate!)
                            : 'Select Start Date',
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // End Date with Calendar
                    InkWell(
                      onTap: () async {
                        final DateTime? picked = await showDatePicker(
                          context: context,
                          initialDate: endDate ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          dialogSetState(() {
                            endDate = picked;
                          });
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: "End Date",
                          border: OutlineInputBorder(),
                          suffixIcon: Icon(Icons.calendar_today),
                        ),
                        child: Text(
                          endDate != null 
                            ? DateFormat('yyyy-MM-dd').format(endDate!)
                            : 'Select End Date',
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),

                    // Project Details (no checkbox anymore)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Project Details:",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: projectDetailsController,
                          decoration: const InputDecoration(
                            hintText: "Enter project details...",
                            border: OutlineInputBorder(),
                          ),
                          maxLines: 3,
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),

                    // Status Dropdown
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: "Status",
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.orange),
                        ),
                      ),
                      initialValue: initialStatus,
                      items: statusOptions.map((String value) {
                        return DropdownMenuItem<String>(
                          value: value,
                          child: Text(value),
                        );
                      }).toList(),
                      onChanged: (String? newValue) {
                        dialogSetState(() {
                          initialStatus = newValue;
                        });
                      },
                    ),
                    const SizedBox(height: 15),

                    // Document Upload Section
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Project Document:",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        if (documentName != null) ...[
                          Row(
                            children: [
                              Icon(
                                _getFileIcon(documentName!),
                                color: Colors.orange,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  documentName!,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.visibility, size: 20),
                                onPressed: () {
                                  // View document functionality
                                  _viewDocument(documentPath!, documentName!);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                                onPressed: () {
                                  dialogSetState(() {
                                    documentPath = null;
                                    documentName = null;
                                  });
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        ElevatedButton.icon(
                          onPressed: () async {
                            FilePickerResult? result = await FilePicker.platform.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['pdf', 'docx', 'jpg', 'jpeg', 'png'],
                            );

                            if (result != null) {
                              dialogSetState(() {
                                documentPath = result.files.single.path;
                                documentName = result.files.single.name;
                              });
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.upload_file),
                          label: const Text("Upload Document"),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          "Allowed formats: PDF, DOCX, JPG, PNG",
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),

                    // Link Existing Reports
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Link Existing Reports (optional)",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.orange,
                          ),
                        ),
                        const SizedBox(height: 8),
                        
                        if (_availableReports.isNotEmpty)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 150,
                                width: double.infinity,
                                constraints: const BoxConstraints(maxWidth: 400),
                                decoration: BoxDecoration(
                                  border: Border.all(color: Colors.grey.shade300),
                                  borderRadius: BorderRadius.circular(8),
                                  color: Colors.grey.shade50,
                                ),
                                child: Scrollbar(
                                  child: ListView.builder(
                                    padding: const EdgeInsets.all(8),
                                    itemCount: _availableReports.length,
                                    itemBuilder: (context, i) {
                                      final report = _availableReports[i];
                                      final reportId = report['reportType'] ?? 'Unnamed Report';
                                      final reportName = report['reportType'] ?? 'Unnamed Report';
                                      final reportStatus = report['status'] ?? 'Draft';
                                      
                                      return SizedBox(
                                        width: double.infinity,
                                        child: CheckboxListTile(
                                          dense: true,
                                          title: SizedBox(
                                            width: double.infinity,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  reportName,
                                                  style: const TextStyle(fontSize: 14),
                                                  overflow: TextOverflow.ellipsis,
                                                  maxLines: 1,
                                                ),
                                                Text(
                                                  "Status: $reportStatus",
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: _getReportStatusColor(reportStatus),
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                  maxLines: 1,
                                                ),
                                              ],
                                            ),
                                          ),
                                          value: linkedReports.contains(reportId),
                                          onChanged: (bool? value) {
                                            dialogSetState(() {
                                              if (value == true) {
                                                linkedReports.add(reportId);
                                              } else {
                                                linkedReports.remove(reportId);
                                              }
                                            });
                                          },
                                          secondary: Icon(
                                            _getReportIcon(reportStatus),
                                            color: Colors.blue.shade700,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "${linkedReports.length} report${linkedReports.length == 1 ? '' : 's'} selected",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          )
                        else
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(8),
                              color: Colors.grey.shade50,
                            ),
                            child: Column(
                              children: [
                                const Icon(Icons.assignment, size: 40, color: Colors.grey),
                                const SizedBox(height: 8),
                                const Text(
                                  "No reports available",
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "Create reports first to link them to projects",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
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
                    if (programNameController.text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter Program Name')),
                      );
                      return;
                    }

                    Navigator.pop(context);
                    
                    if (isSupabaseProject && index != null) {
                      await _updateSupabaseProject(
                        project!['id'],
                        programNameController.text,
                        startDate,
                        endDate,
                        projectDetailsController.text,
                        initialStatus ?? "Planned",
                        documentName,
                      );
                    } else {
                      final newProject = {
                        'program_name': programNameController.text,
                        'start_date': startDate?.toIso8601String(),
                        'end_date': endDate?.toIso8601String(),
                        'project_details': projectDetailsController.text,
                        'status': initialStatus ?? "Planned",
                        'document_path': documentPath,
                        'document_name': documentName,
                        'linked_reports': linkedReports,
                      };
                      await _saveProjectAsPending(newProject);
                    }
                  },
                  child: Text(project == null ? "Add" : "Save"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Function to view report details
  void _viewReportDetails(String reportName) {
    final report = _availableReports.firstWhere(
      (r) => r['reportType'] == reportName,
      orElse: () => {},
    );

    if (report.isEmpty) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(reportName),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (report['status'] != null)
                _buildReportDetailRow("Status:", report['status']),
              if (report['reportedFor'] != null)
                _buildReportDetailRow("Reported For:", report['reportedFor']),
              if (report['date'] != null)
                _buildReportDetailRow("Date:", report['date']),
              const SizedBox(height: 16),
              if (report['notes']?.isNotEmpty == true) ...[
                const Text(
                  "Notes:",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.grey.shade50,
                  ),
                  child: Text(report['notes'] ?? ''),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  Widget _buildReportDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  // Get icon for report based on status
  IconData _getReportIcon(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
      case 'completed':
        return Icons.check_circle;
      case 'in review':
        return Icons.hourglass_empty;
      case 'rejected':
        return Icons.cancel;
      case 'draft':
      default:
        return Icons.drafts;
    }
  }

  // Get color for report status
  Color _getReportStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
      case 'completed':
        return Colors.green;
      case 'in review':
        return Colors.blue;
      case 'rejected':
        return Colors.red;
      case 'draft':
      default:
        return Colors.orange;
    }
  }

  IconData _getFileIcon(String fileName) {
    if (fileName.toLowerCase().endsWith('.pdf')) return Icons.picture_as_pdf;
    if (fileName.toLowerCase().endsWith('.docx')) return Icons.description;
    if (fileName.toLowerCase().endsWith('.jpg') || 
        fileName.toLowerCase().endsWith('.jpeg') ||
        fileName.toLowerCase().endsWith('.png')) {
      return Icons.image;
    }
    return Icons.insert_drive_file;
  }

  void _viewDocument(String path, String name) {
    _openFile(path, name);
  }

  // Your existing file viewer function
  void _openFile(String path, String name) {
    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: Colors.orange),
      ),
    );

    // Simulate file loading delay
    Future.delayed(const Duration(milliseconds: 500), () {
      Navigator.pop(context); // Remove loading indicator
      
      // Show the file viewer dialog
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(_getFileIcon(name), color: Colors.orange),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Show content based on file type
                if (name.toLowerCase().endsWith('.jpg') || 
                    name.toLowerCase().endsWith('.jpeg') ||
                    name.toLowerCase().endsWith('.png'))
                  // Image viewer
                  Container(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.5,
                      maxWidth: MediaQuery.of(context).size.width * 0.8,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: InteractiveViewer(
                      panEnabled: true,
                      minScale: 0.5,
                      maxScale: 3.0,
                      child: Image.file(
                        File(path),
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.broken_image, size: 48, color: Colors.grey),
                                const SizedBox(height: 8),
                                const Text("Unable to load image"),
                                const SizedBox(height: 16),
                                TextButton.icon(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    // Try opening with external app
                                    _openWithExternalApp(path);
                                  },
                                  icon: const Icon(Icons.open_in_new),
                                  label: const Text("Open with other app"),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  )
                else if (name.toLowerCase().endsWith('.pdf'))
                  // PDF viewer placeholder
                  Container(
                    height: 300,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.picture_as_pdf, size: 64, color: Colors.red),
                        const SizedBox(height: 16),
                        const Text(
                          "PDF Document",
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            _openWithExternalApp(path);
                          },
                          icon: const Icon(Icons.open_in_new),
                          label: const Text("Open PDF in Viewer"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (name.toLowerCase().endsWith('.docx') || name.toLowerCase().endsWith('.doc'))
                  // Word document viewer placeholder
                  Container(
                    height: 300,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.description, size: 64, color: Colors.blue),
                        const SizedBox(height: 16),
                        const Text(
                          "Word Document",
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            _openWithExternalApp(path);
                          },
                          icon: const Icon(Icons.open_in_new),
                          label: const Text("Open in Word Viewer"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  // Generic file viewer
                  Container(
                    height: 200,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(_getFileIcon(name), size: 64, color: Colors.orange),
                        const SizedBox(height: 16),
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _getFileTypeDescription(name),
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                
                const SizedBox(height: 16),
                
                // File information
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.info_outline, size: 16, color: Colors.orange),
                          const SizedBox(width: 8),
                          const Text(
                            "File Information:",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FutureBuilder<FileStat>(
                        future: File(path).stat(),
                        builder: (context, snapshot) {
                          if (snapshot.hasData) {
                            final size = snapshot.data!.size;
                            final modified = snapshot.data!.modified;
                            String sizeText;
                            if (size < 1024) {
                              sizeText = '$size B';
                            } else if (size < 1024 * 1024) {
                              sizeText = '${(size / 1024).toStringAsFixed(2)} KB';
                            } else {
                              sizeText = '${(size / (1024 * 1024)).toStringAsFixed(2)} MB';
                            }
                            
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text("Size: $sizeText"),
                                const SizedBox(height: 4),
                                Text("Modified: ${DateFormat('yyyy-MM-dd HH:mm').format(modified)}"),
                              ],
                            );
                          }
                          return const Text("Loading file info...");
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Close"),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _openWithExternalApp(path);
              },
              icon: const Icon(Icons.share),
              label: const Text("Share/Export"),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    });
  }

  // Function to open file with external app
  void _openWithExternalApp(String path) async {
    // For now, show a message
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text("Opening file with external viewer..."),
        backgroundColor: Colors.orange,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Helper function to get file type description
  String _getFileTypeDescription(String fileName) {
    if (fileName.toLowerCase().endsWith('.pdf')) {
      return "PDF Document - Portable Document Format";
    } else if (fileName.toLowerCase().endsWith('.docx')) {
      return "Word Document - Microsoft Word (DOCX)";
    } else if (fileName.toLowerCase().endsWith('.doc')) {
      return "Word Document - Microsoft Word (DOC)";
    } else if (fileName.toLowerCase().endsWith('.jpg') || fileName.toLowerCase().endsWith('.jpeg')) {
      return "JPEG Image - Joint Photographic Experts Group";
    } else if (fileName.toLowerCase().endsWith('.png')) {
      return "PNG Image - Portable Network Graphics";
    }
    return "Document File";
  }

  void _deleteProject(int index) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Project"),
        content: const Text("Are you sure you want to delete this project?"),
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
              await _deleteProjectFromSupabase(index);
            },
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }

  void _viewProjectDetails(Map<String, dynamic> project) {
    final linkedReports = List<String>.from(project['linked_reports'] ?? []);
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(project['name'] ?? project['program_name'] ?? 'Project Details'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              _buildDetailRow("Status:", project['status'] ?? 'Planned'),
              if (project['start_date'] != null)
                _buildDetailRow(
                  "Start Date:", 
                  DateFormat('yyyy-MM-dd').format(DateTime.parse(project['start_date']))
                ),
              if (project['end_date'] != null)
                _buildDetailRow(
                  "End Date:", 
                  DateFormat('yyyy-MM-dd').format(DateTime.parse(project['end_date']))
                ),
              const SizedBox(height: 16),
              if ((project['details'] ?? project['project_details'])?.isNotEmpty == true) ...[
                const Text(
                  "Project Details:",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(project['details'] ?? project['project_details'] ?? ''),
                const SizedBox(height: 16),
              ],
              
              // Linked Reports Section
              if (linkedReports.isNotEmpty) ...[
                const Text(
                  "Linked Reports:",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...linkedReports.map((reportId) {
                  final report = _availableReports.firstWhere(
                    (r) => r['reportType'] == reportId,
                    orElse: () => {},
                  );
                  
                  if (report.isEmpty) return Container();
                  
                  final reportName = report['reportType'] ?? 'Report';
                  final reportStatus = report['status'] ?? 'Draft';
                  
                  return InkWell(
                    onTap: () => _viewReportDetails(reportName),
                    child: Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: Icon(
                          _getReportIcon(reportStatus),
                          color: _getReportStatusColor(reportStatus),
                        ),
                        title: Text(reportName),
                        subtitle: Text("Status: $reportStatus"),
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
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
          child: RefreshIndicator(
            onRefresh: () async {
              await _loadProjects();
              await _loadPendingProjects();
              await _loadAvailableReports();
            },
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
                      "Projects",
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue,
                      ),
                    ),
                    if (widget.userRole == 'Secretary')
                      ElevatedButton.icon(
                        onPressed: () => _showProjectDialog(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.add, color: Colors.white),
                        label: const Text(
                          "New Project",
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),

                // Search Bar and Filter
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        enableInteractiveSelection: false, // Prevents keyboard from auto-opening on tap
                        decoration: InputDecoration(
                          hintText: 'Search projects...',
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
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade400),
                      ),
                      child: PopupMenuButton<String?>(
                        icon: Icon(
                          Icons.filter_list,
                          color: _selectedFilter != null ? Colors.orange : Colors.grey.shade600,
                        ),
                        onSelected: (value) {
                          setState(() {
                            _selectedFilter = value;
                            _currentPage = 0;
                          });
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(value: 'All', child: Text('All')),
                          const PopupMenuItem(value: 'Planned', child: Text('Planned')),
                          const PopupMenuItem(value: 'On-going', child: Text('On-going')),
                          const PopupMenuItem(value: 'Completed', child: Text('Completed')),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Pending Projects for Chairman
                if (widget.userRole == 'SK_Chairman' && _pendingProjects.isNotEmpty)
                  Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.orange.shade300, width: 2),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.pending_actions, color: Colors.orange, size: 32),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              "${_pendingProjects.length} Project${_pendingProjects.length > 1 ? 's' : ''} Pending Approval",
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.orange,
                              ),
                            ),
                          ),
                          const Icon(Icons.arrow_downward, color: Colors.orange),
                        ],
                      ),
                    ),
                  ),

                // Projects List
                Expanded(
                  child: _filteredItems.isEmpty
                        ? Center(
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(height: MediaQuery.of(context).size.height / 4),
                                Text(
                                  _selectedFilter != null && _selectedFilter != 'All'
                                      ? "No projects with status '$_selectedFilter'."
                                      : "No projects available.",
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
                                DataColumn(label: Text('Project Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Start Date', style: TextStyle(fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('End Date', style: TextStyle(fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Reports', style: TextStyle(fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('SK Approval', style: TextStyle(fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                              ],
                              rows: _paginatedItems.map((project) {
                                final linkedReports = List<String>.from(project['linked_reports'] ?? []);
                                final isPending = project['pending_id'] != null;
                                
                                return DataRow(
                                  color: isPending ? WidgetStateProperty.all(Colors.orange.shade50) : null,
                                  cells: [
                                    DataCell(SizedBox(width: 120, child: Text(project['name'] ?? project['program_name'] ?? 'Unnamed', overflow: TextOverflow.ellipsis))),
                                    DataCell(Text(project['start_date'] != null ? DateFormat('MM/dd/yy').format(DateTime.parse(project['start_date'])) : 'Not set', style: const TextStyle(fontSize: 12))),
                                    DataCell(Text(project['end_date'] != null ? DateFormat('MM/dd/yy').format(DateTime.parse(project['end_date'])) : 'Not set', style: const TextStyle(fontSize: 12))),
                                    DataCell(Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: _getStatusColor(project['status'] ?? 'Planned'), borderRadius: BorderRadius.circular(12)), child: Text(project['status'] ?? 'Planned', style: const TextStyle(color: Colors.white, fontSize: 10)))),
                                    DataCell(Text('${linkedReports.length}', style: const TextStyle(fontSize: 12))),
                                    DataCell(Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isPending ? Colors.orange : (project['approved_by_sk_chairman'] == true ? Colors.green : Colors.red),
                                        borderRadius: BorderRadius.circular(12)
                                      ),
                                      child: Text(
                                        isPending ? 'PENDING' : (project['approved_by_sk_chairman'] == true ? 'APPROVED' : 'REJECTED'),
                                        style: const TextStyle(color: Colors.white, fontSize: 10)
                                      )
                                    )),
                                    DataCell(Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isPending && widget.userRole == 'SK_Chairman') ...[
                                          IconButton(onPressed: () => _showApproveDialog(_pendingProjects.indexOf(project)), icon: const Icon(Icons.check, color: Colors.green, size: 18)),
                                          IconButton(onPressed: () => _showRejectDialog(_pendingProjects.indexOf(project)), icon: const Icon(Icons.close, color: Colors.red, size: 18)),
                                        ],
                                        if (!isPending && (widget.userRole == 'Secretary' || widget.userRole == 'SK_Chairman')) ...[
                                          IconButton(onPressed: () => _showProjectDialog(project: project, index: _projects.indexOf(project)), icon: const Icon(Icons.edit, color: Colors.orange, size: 18)),
                                          IconButton(onPressed: () => _deleteProject(_projects.indexOf(project)), icon: const Icon(Icons.delete, color: Colors.red, size: 18)),
                                        ],
                                        IconButton(onPressed: () => _viewProjectDetails(project), icon: const Icon(Icons.visibility, size: 18)),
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
      ),
    );
  }

  Widget _buildPendingProjectCard(Map<String, dynamic> project, int pendingIndex) {
    final linkedReports = List<String>.from(project['linked_reports'] ?? []);
    
    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Colors.orange, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    project['name'] ?? project['program_name'] ?? 'Unnamed Project',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.orange,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'PENDING',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Start Date:", style: TextStyle(fontSize: 12, color: Colors.grey)),
                      Text(
                        project['start_date'] != null
                            ? DateFormat('yyyy-MM-dd').format(DateTime.parse(project['start_date']))
                            : 'Not set',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("End Date:", style: TextStyle(fontSize: 12, color: Colors.grey)),
                      Text(
                        project['end_date'] != null
                            ? DateFormat('yyyy-MM-dd').format(DateTime.parse(project['end_date']))
                            : 'Not set',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if ((project['details'] ?? project['project_details'])?.isNotEmpty == true) ...[
              const Text("Project Details:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 8),
              Text(project['details'] ?? project['project_details'] ?? '', style: const TextStyle(fontSize: 14, color: Colors.grey)),
              const SizedBox(height: 12),
            ],
            if (widget.userRole == 'SK_Chairman')
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () => _showRejectDialog(pendingIndex),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text("Reject"),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _showApproveDialog(pendingIndex),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text("Approve"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectCard(Map<String, dynamic> project, int index) {
    final linkedReports = List<String>.from(project['linked_reports'] ?? []);
    
    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with Program Name and Status
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    project['name'] ?? project['program_name'] ?? 'Unnamed Project',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.orange,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: _getStatusColor(project['status'] ?? 'Planned'),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        project['status'] ?? 'Planned',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Dates Section
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Start Date:",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      Text(
                        project['start_date'] != null
                            ? DateFormat('yyyy-MM-dd').format(
                                DateTime.parse(project['start_date']))
                            : 'Not set',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "End Date:",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      Text(
                        project['end_date'] != null
                            ? DateFormat('yyyy-MM-dd').format(
                                DateTime.parse(project['end_date']))
                            : 'Not set',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Project Details Section
            if ((project['details'] ?? project['project_details'])?.isNotEmpty == true) ...[
              const Text(
                "Project Details:",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                project['details'] ?? project['project_details'] ?? '',
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 12),
            ],

            // Document Preview
            if (project['document_name'] != null) ...[
              Row(
                children: [
                  Icon(_getFileIcon(project['document_name']!), color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      project['document_name']!,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.visibility, size: 20),
                    onPressed: () {
                      _viewDocument(
                        project['document_path']!,
                        project['document_name']!,
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // Linked Reports
            if (linkedReports.isNotEmpty) ...[
              const Text(
                "Linked Reports:",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.blue,
                ),
              ),
              const SizedBox(height: 8),
              DataTable(
                columnSpacing: 20,
                headingRowHeight: 35,
                dataRowHeight: 40,
                columns: const [
                  DataColumn(label: Text('Report', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Status', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                  DataColumn(label: Text('Action', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                ],
                rows: linkedReports.map((reportId) {
                  final report = _availableReports.firstWhere(
                    (r) => r['reportType'] == reportId,
                    orElse: () => {},
                  );
                  
                  if (report.isEmpty) return const DataRow(cells: [DataCell(Text('')), DataCell(Text('')), DataCell(Text(''))]);
                  
                  final reportName = report['reportType'] ?? 'Report';
                  final reportStatus = report['status'] ?? 'Draft';
                  
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          reportName.length > 15 ? '${reportName.substring(0, 15)}...' : reportName,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _getReportIcon(reportStatus),
                              size: 12,
                              color: _getReportStatusColor(reportStatus),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              reportStatus,
                              style: TextStyle(
                                fontSize: 10,
                                color: _getReportStatusColor(reportStatus),
                              ),
                            ),
                          ],
                        ),
                      ),
                      DataCell(
                        IconButton(
                          onPressed: () => _viewReportDetails(reportName),
                          icon: const Icon(Icons.visibility, size: 16),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
            ],

            // Action Buttons
            if (widget.userRole == 'Secretary')
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () => _showProjectDialog(project: project, index: index),
                    icon: const Icon(Icons.edit, size: 18),
                    label: const Text("Edit"),
                    style: TextButton.styleFrom(foregroundColor: Colors.orange),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => _deleteProject(index),
                    icon: const Icon(Icons.delete, size: 18),
                    label: const Text("Delete"),
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Completed':
        return Colors.green;
      case 'On-going':
        return Colors.blue;
      case 'Planned':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }
}