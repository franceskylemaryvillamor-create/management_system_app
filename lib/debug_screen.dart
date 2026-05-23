import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'services/supabase_service.dart';

class DebugScreen extends StatefulWidget {
  const DebugScreen({super.key});

  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  final List<String> _logs = [];
  bool _isLoading = false;
  Map<String, dynamic> _stats = {};

  @override
  void initState() {
    super.initState();
    _runDiagnostics();
  }

  void _addLog(String message) {
    setState(() {
      _logs.add('${DateTime.now().toString().substring(11, 19)}: $message');
    });
  }

  Future<void> _runDiagnostics() async {
    setState(() {
      _isLoading = true;
      _logs.clear();
    });

    _addLog('🔍 Starting diagnostics...');

    // Test 1: Check Supabase connection
    _addLog('📡 Testing Supabase connection...');
    try {
      final isConnected = await SupabaseService.testConnection();
      if (isConnected) {
        _addLog('✅ Supabase connection successful');
      } else {
        _addLog('❌ Supabase connection failed');
      }
    } catch (e) {
      _addLog('❌ Supabase connection error: $e');
    }

    // Test 2: Check local storage
    _addLog('💾 Checking local storage...');
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      
      // Check projects
      String? projectsJson = prefs.getString('projects');
      int projectsCount = 0;
      if (projectsJson != null && projectsJson.isNotEmpty) {
        try {
          final decoded = json.decode(projectsJson);
          if (decoded is List) {
            projectsCount = decoded.length;
          }
        } catch (e) {
          _addLog('⚠️ Error parsing projects from local storage: $e');
        }
      }
      
      // Check reports
      String? reportsJson = prefs.getString('reports');
      int reportsCount = 0;
      if (reportsJson != null && reportsJson.isNotEmpty) {
        try {
          final decoded = json.decode(reportsJson);
          if (decoded is List) {
            reportsCount = decoded.length;
          }
        } catch (e) {
          _addLog('⚠️ Error parsing reports from local storage: $e');
        }
      }
      
      // Check logbooks
      String? logbooksJson = prefs.getString('supabase_logbooks');
      int logbooksCount = 0;
      if (logbooksJson != null && logbooksJson.isNotEmpty) {
        try {
          final decoded = json.decode(logbooksJson);
          if (decoded is List) {
            logbooksCount = decoded.length;
          }
        } catch (e) {
          _addLog('⚠️ Error parsing logbooks from local storage: $e');
        }
      }
      
      _addLog('📊 Local storage stats:');
      _addLog('   Projects: $projectsCount');
      _addLog('   Reports: $reportsCount');
      _addLog('   Logbooks: $logbooksCount');
      
      setState(() {
        _stats = {
          'projects': projectsCount,
          'reports': reportsCount,
          'logbooks': logbooksCount,
        };
      });
      
    } catch (e) {
      _addLog('❌ Local storage error: $e');
    }

    // Test 3: Try to fetch data from Supabase
    _addLog('🔄 Testing data fetching...');
    
    // Test projects
    try {
      final projects = await SupabaseService.safeQuery('projects', limit: 5);
      _addLog('✅ Projects query: ${projects.length} items');
    } catch (e) {
      _addLog('❌ Projects query failed: $e');
    }
    
    // Test reports
    try {
      final reports = await SupabaseService.safeQuery('reports', limit: 5);
      _addLog('✅ Reports query: ${reports.length} items');
    } catch (e) {
      _addLog('❌ Reports query failed: $e');
    }
    
    // Test logbook
    try {
      final logbooks = await SupabaseService.safeQuery('logbook', limit: 5);
      _addLog('✅ Logbook query: ${logbooks.length} items');
    } catch (e) {
      _addLog('❌ Logbook query failed: $e');
    }

    _addLog('🏁 Diagnostics completed');
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _clearLocalStorage() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove('projects');
      await prefs.remove('reports');
      await prefs.remove('supabase_logbooks');
      await prefs.remove('sitios');
      
      _addLog('🗑️ Local storage cleared');
      setState(() {
        _stats = {
          'projects': 0,
          'reports': 0,
          'logbooks': 0,
        };
      });
    } catch (e) {
      _addLog('❌ Error clearing local storage: $e');
    }
  }

  Future<void> _addSampleData() async {
    try {
      _addLog('📝 Adding sample data...');
      
      // Add sample project
      final sampleProject = {
        'id': DateTime.now().millisecondsSinceEpoch,
        'name': 'Sample Project ${DateTime.now().millisecond}',
        'start_date': DateTime.now().toIso8601String().split('T')[0],
        'end_date': DateTime.now().add(const Duration(days: 30)).toIso8601String().split('T')[0],
        'details': 'This is a sample project for testing',
        'status': 'Planned',
        'approved_by_sk_chairman': true,
        'sk_approval': 'Approved',
        'created_at': DateTime.now().toIso8601String(),
      };
      
      // Add sample report
      final sampleReport = {
        'id': DateTime.now().millisecondsSinceEpoch + 1,
        'type': 'Sample Report ${DateTime.now().millisecond}',
        'reported_for': 'Testing purposes',
        'notes': 'This is a sample report for testing',
        'uploaded_at': DateTime.now().toIso8601String(),
      };
      
      // Add sample logbook entry
      final sampleLogbook = {
        'id': DateTime.now().millisecondsSinceEpoch + 2,
        'first_name': 'John',
        'last_name': 'Doe',
        'sitio': 'Asana',
        'date': DateTime.now().toIso8601String().split('T')[0],
        'concern': 'Sample concern for testing',
        'created_at': DateTime.now().toIso8601String(),
      };
      
      // Save to local storage
      SharedPreferences prefs = await SharedPreferences.getInstance();
      
      // Get existing data
      List<Map<String, dynamic>> projects = [];
      List<Map<String, dynamic>> reports = [];
      List<Map<String, dynamic>> logbooks = [];
      
      String? projectsJson = prefs.getString('projects');
      if (projectsJson != null && projectsJson.isNotEmpty) {
        try {
          projects = List<Map<String, dynamic>>.from(json.decode(projectsJson));
        } catch (e) {}
      }
      
      String? reportsJson = prefs.getString('reports');
      if (reportsJson != null && reportsJson.isNotEmpty) {
        try {
          reports = List<Map<String, dynamic>>.from(json.decode(reportsJson));
        } catch (e) {}
      }
      
      String? logbooksJson = prefs.getString('supabase_logbooks');
      if (logbooksJson != null && logbooksJson.isNotEmpty) {
        try {
          logbooks = List<Map<String, dynamic>>.from(json.decode(logbooksJson));
        } catch (e) {}
      }
      
      // Add sample data
      projects.add(sampleProject);
      reports.add(sampleReport);
      logbooks.add(sampleLogbook);
      
      // Save back to storage
      await prefs.setString('projects', json.encode(projects));
      await prefs.setString('reports', json.encode(reports));
      await prefs.setString('supabase_logbooks', json.encode(logbooks));
      
      _addLog('✅ Sample data added successfully');
      
      // Update stats
      setState(() {
        _stats = {
          'projects': projects.length,
          'reports': reports.length,
          'logbooks': logbooks.length,
        };
      });
      
    } catch (e) {
      _addLog('❌ Error adding sample data: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug & Diagnostics'),
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stats Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Local Storage Stats',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text('Projects: ${_stats['projects'] ?? 0}'),
                    Text('Reports: ${_stats['reports'] ?? 0}'),
                    Text('Logbooks: ${_stats['logbooks'] ?? 0}'),
                  ],
                ),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _runDiagnostics,
                    icon: _isLoading 
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: const Text('Run Diagnostics'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _addSampleData,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Sample Data'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 8),
            
            ElevatedButton.icon(
              onPressed: _clearLocalStorage,
              icon: const Icon(Icons.delete),
              label: const Text('Clear Local Storage'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 36),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Logs
            const Text(
              'Diagnostic Logs',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            
            const SizedBox(height: 8),
            
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: _logs.map((log) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        log,
                        style: const TextStyle(
                          color: Colors.white,
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    )).toList(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}