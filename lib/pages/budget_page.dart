import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import '../services/supabase_service.dart';

class BudgetPage extends StatefulWidget {
  final bool isChairman;
  final String userRole;
  
  const BudgetPage({super.key, required this.isChairman, required this.userRole});

  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  // Budget Overview
  double _totalBudgetAllocated = 0.0;
  double _totalIncome = 0.0;
  double _totalExpenses = 0.0;
  double _currentBalance = 0.0;
  
  // Transactions Lists
  List<Map<String, dynamic>> _incomeTransactions = [];
  List<Map<String, dynamic>> _expenseTransactions = [];
  List<Map<String, dynamic>> _pendingTransactions = []; // For chairman approval
  List<Map<String, dynamic>> _pendingAllocations = []; // Budget allocations pending approval
  
  // Monthly Reports
  String _selectedReportMonth = '';
  String _reportNotes = '';
  List<Map<String, dynamic>> _monthlyReports = [];
  List<Map<String, dynamic>> _pendingReports = [];
  List<Map<String, dynamic>> _monthlyReportsForSelection = [];
  final List<String> _selectedMonthlyReports = [];
  String? _uploadedDocumentPath;
  String? _uploadedDocumentName;
  double _reportOpeningBalance = 0.0;
  double _reportClosingBalance = 0.0;
  
  // Available projects from projects page
  List<Map<String, dynamic>> _availableProjects = [];
  
  // Filter options
  String _selectedFilter = 'All';
  final List<String> _filterOptions = ['All', 'Approved', 'Pending', 'Rejected'];
  
  // Realtime subscriptions
  RealtimeChannel? _transactionsChannel;
  RealtimeChannel? _budgetChannel;

  @override
  void initState() {
    super.initState();
    _loadBudgetData();
    _loadProjects();
    _loadPendingAllocations();
    _loadMonthlyReports();
    _loadPendingReports();
    _loadAvailableMonthlyReports();
    _calculateTotals();
    _setupRealtimeListeners();
    
    // Clean up references to deleted projects
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cleanupDeletedProjects();
    });
  }
  
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh projects when page becomes visible
    _refreshProjects();
  }
  
  @override
  void dispose() {
    _transactionsChannel?.unsubscribe();
    _budgetChannel?.unsubscribe();
    super.dispose();
  }
  
  // Setup real-time listeners for live updates
  void _setupRealtimeListeners() {
    // Listen to budget_entries table changes
    _transactionsChannel = SupabaseService.client
      .channel('budget_entries_changes')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'budget_entries',
        callback: (payload) {
          debugPrint('Budget entry change detected: ${payload.eventType}');
          _loadBudgetData();
        },
      )
      .subscribe();
    
    // Listen to budgets table changes
    _budgetChannel = SupabaseService.client
      .channel('budgets_changes')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'budgets',
        callback: (payload) {
          debugPrint('Budget change detected: ${payload.eventType}');
          _loadBudgetData();
        },
      )
      .subscribe();
  }

  // Load pending allocations
  Future<void> _loadPendingAllocations() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? allocationsJson = prefs.getString('pending_allocations');
      if (allocationsJson != null) {
        _pendingAllocations = List<Map<String, dynamic>>.from(json.decode(allocationsJson));
        if (mounted) {
          setState(() {});
        }
      }
    } catch (e) {
      debugPrint('Error loading pending allocations: $e');
    }
  }

  // Load budget data from Supabase
  Future<void> _loadBudgetData() async {
    try {
      debugPrint('Loading budget data from Supabase');
      
      // Load budget from budgets table
      final budgetResponse = await SupabaseService.client.from('budgets').select().limit(1).maybeSingle();
      if (budgetResponse != null) {
        _totalBudgetAllocated = (budgetResponse['total_amount'] as num?)?.toDouble() ?? 0.0;
      }
      
      // Load budget entries
      final entriesResponse = await SupabaseService.client.from('budget_entries').select().order('created_at', ascending: false);
      
      _incomeTransactions = [];
      _expenseTransactions = [];
      _pendingTransactions = [];
      
      for (var entry in entriesResponse) {
        final transaction = {
          'id': entry['id'].toString(),
          'amount': (entry['amount'] as num).toDouble(),
          'description': entry['description'] ?? '',
          'category': entry['entry_type'] == 'increase' ? 'Income' : 'Expense',
          'project': entry['project_id']?.toString(),
          'receiptNumber': entry['evidence_filename'],
          'date': entry['entry_date'],
          'datetime': entry['created_at'],
          'status': entry['status'] == 'approved' ? 'Approved' : (entry['status'] == 'rejected' ? 'Rejected' : 'Pending'),
          'type': entry['entry_type'] == 'increase' ? 'Income' : 'Expense',
        };
        
        if (entry['status'] == 'pending') {
          _pendingTransactions.add(transaction);
        } else if (entry['entry_type'] == 'increase') {
          _incomeTransactions.add(transaction);
        } else {
          _expenseTransactions.add(transaction);
        }
      }
      
      // Save to local storage for offline access
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('income_transactions', json.encode(_incomeTransactions));
      await prefs.setString('expense_transactions', json.encode(_expenseTransactions));
      await prefs.setString('pending_transactions', json.encode(_pendingTransactions));
      await prefs.setDouble('total_budget_allocated', _totalBudgetAllocated);
          
      _calculateTotals();
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('Error loading from Supabase: $e');
      // Fallback to local storage
      SharedPreferences prefs = await SharedPreferences.getInstance();
      _totalBudgetAllocated = prefs.getDouble('total_budget_allocated') ?? 0.0;
      
      String? incomeJson = prefs.getString('income_transactions');
      String? expenseJson = prefs.getString('expense_transactions');
      String? pendingJson = prefs.getString('pending_transactions');
      
      if (incomeJson != null) _incomeTransactions = List<Map<String, dynamic>>.from(json.decode(incomeJson));
      if (expenseJson != null) _expenseTransactions = List<Map<String, dynamic>>.from(json.decode(expenseJson));
      if (pendingJson != null) _pendingTransactions = List<Map<String, dynamic>>.from(json.decode(pendingJson));
      
      _calculateTotals();
      if (mounted) {
        setState(() {});
      }
    }
  }

  // Load projects from Supabase (only approved projects)
  Future<void> _loadProjects() async {
    try {
      final response = await SupabaseService.client
        .from('projects')
        .select()
        .not('approved_by_sk_chairman', 'is', null)
        .order('created_at', ascending: false);
      
      Map<String, Map<String, dynamic>> uniqueProjects = {};
      
      for (var project in response) {
        final projectName = project['name'] ?? project['program_name'] ?? 'Unnamed Project';
        
        if (!uniqueProjects.containsKey(projectName)) {
          uniqueProjects[projectName] = Map<String, dynamic>.from(project);
        }
      }
      
      if (mounted) {
        setState(() {
          _availableProjects = uniqueProjects.values.toList();
        });
      }
      
      // Save to local storage for offline access
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('unique_projects', json.encode(_availableProjects));
        } catch (e) {
      debugPrint('Error loading projects from Supabase: $e');
      // Fallback to local storage with uniqueness check
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? projectsJson = prefs.getString("unique_projects");
      
      if (projectsJson != null && projectsJson.isNotEmpty) {
        try {
          List<dynamic> decodedList = json.decode(projectsJson);
          
          // Ensure uniqueness in cached data too
          Map<String, Map<String, dynamic>> uniqueProjects = {};
          for (var project in decodedList) {
            final projectName = project['name'] ?? project['program_name'] ?? 'Unnamed Project';
            if (!uniqueProjects.containsKey(projectName)) {
              uniqueProjects[projectName] = Map<String, dynamic>.from(project);
            }
          }
          
          if (mounted) {
            setState(() {
              _availableProjects = uniqueProjects.values.toList();
            });
          }
        } catch (e) {
          debugPrint('Error parsing cached projects: $e');
        }
      }
    }
  }

  // Clean up references to deleted projects
  Future<void> _cleanupDeletedProjects() async {
    try {
      final existingProjects = await SupabaseService.client
        .from('projects')
        .select('name, program_name')
        .not('approved_by_sk_chairman', 'is', null);
    
      final existingNames = existingProjects
        .map((p) => p['name'] ?? p['program_name'])
        .whereType<String>()
        .toSet();
    
      for (var transaction in [..._incomeTransactions, ..._expenseTransactions, ..._pendingTransactions]) {
        if (transaction['project'] != null && !existingNames.contains(transaction['project'])) {
          await _updateTransaction(transaction['id'], {'project': null});
        }
      }
    
      await _loadBudgetData();
        } catch (e) {
      debugPrint('Error cleaning up deleted projects: $e');
    }
  }

  // Add a method to refresh projects when needed
  Future<void> _refreshProjects() async {
    await _loadProjects();
    await _cleanupDeletedProjects();
  }

  // Save budget settings to Supabase
  Future<void> _saveBudgetSettings() async {
    try {
      final existing = await SupabaseService.client.from('budgets').select().limit(1).maybeSingle();
      
      if (existing != null) {
        await SupabaseService.client.from('budgets').update({
          'total_amount': _totalBudgetAllocated,
          'current_balance': _currentBalance,
        }).eq('id', existing['id']);
      } else {
        await SupabaseService.client.from('budgets').insert({
          'name': 'Main Budget',
          'total_amount': _totalBudgetAllocated,
          'current_balance': _currentBalance,
        });
      }
      
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('total_budget_allocated', _totalBudgetAllocated);
    } catch (e) {
      debugPrint('Error saving budget settings: $e');
    }
  }
  
  // Add a method to validate project selection
  bool _isValidProject(String? projectName) {
    if (projectName == null) return true;
    
    return _availableProjects.any((p) => 
      (p['name'] ?? p['program_name']) == projectName
    );
  }
  
  // Save transaction to Supabase
  Future<void> _saveTransaction(Map<String, dynamic> transaction) async {
    try {
      // Get budget_id
      final budgetResponse = await SupabaseService.client.from('budgets').select('id').limit(1).maybeSingle();
      final budgetId = budgetResponse?['id'];
      
      if (budgetId == null) {
        throw Exception('No budget found. Please set up a budget first.');
      }
      
      await SupabaseService.client.from('budget_entries').insert({
        'budget_id': budgetId,
        'entry_type': transaction['type'] == 'Income' ? 'increase' : 'decrease',
        'amount': transaction['amount'],
        'description': transaction['description'],
        'entry_date': transaction['date'],
        'status': 'pending',
        'evidence_filename': transaction['receiptNumber'],
        'project_id': transaction['project'] != null ? int.tryParse(transaction['project']) : null,
      });
    
      await _loadBudgetData();
    } catch (e) {
      debugPrint('Error saving transaction: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving transaction: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  // Update transaction in Supabase
  Future<void> _updateTransaction(String id, Map<String, dynamic> updates) async {
    try {
      final dbUpdates = <String, dynamic>{};
      
      if (updates.containsKey('amount')) dbUpdates['amount'] = updates['amount'];
      if (updates.containsKey('description')) dbUpdates['description'] = updates['description'];
      if (updates.containsKey('category')) dbUpdates['entry_type'] = updates['category'] == 'Income' ? 'increase' : 'decrease';
      if (updates.containsKey('project')) dbUpdates['project_id'] = updates['project'] != null ? int.tryParse(updates['project']) : null;
      if (updates.containsKey('receipt_number')) dbUpdates['evidence_filename'] = updates['receipt_number'];
      if (updates.containsKey('status')) {
        dbUpdates['status'] = updates['status'] == 'Approved' ? 'approved' : (updates['status'] == 'Rejected' ? 'rejected' : 'pending');
      }
    
      await SupabaseService.client.from('budget_entries').update(dbUpdates).eq('id', int.parse(id));
      await _loadBudgetData();
    } catch (e) {
      debugPrint('Error updating transaction: $e');
    }
  }

  // Calculate totals
  void _calculateTotals() {
    _totalIncome = _incomeTransactions
        .where((transaction) => transaction['status'] == 'Approved')
        .fold(0.0, (sum, transaction) => sum + (transaction['amount'] as num).toDouble());
    
    _totalExpenses = _expenseTransactions
        .where((transaction) => transaction['status'] == 'Approved')
        .fold(0.0, (sum, transaction) => sum + (transaction['amount'] as num).toDouble());
    
    _currentBalance = _totalBudgetAllocated + _totalIncome - _totalExpenses;
    
    if (mounted) {
      setState(() {});
    }
  }

  // Get current date
  String _getCurrentDate() {
    final now = DateTime.now();
    return "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";
  }

  // Get current datetime
  String _getCurrentDateTime() {
    final now = DateTime.now();
    return "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";
  }

  // Show dialog to set initial budget (only for treasurer)
  void _showSetBudgetDialog() {
    final TextEditingController budgetController = TextEditingController(
      text: _totalBudgetAllocated > 0 ? _totalBudgetAllocated.toStringAsFixed(2) : ''
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Set Total Budget"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("Enter the total allocated budget:"),
            const SizedBox(height: 16),
            TextField(
              controller: budgetController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.attach_money),
                border: OutlineInputBorder(),
                labelText: 'Budget Amount',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final amount = double.tryParse(budgetController.text);
              if (amount != null && amount > 0) {
                setState(() {
                  _totalBudgetAllocated = amount;
                });
                _calculateTotals();
                _saveBudgetSettings();
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Budget set successfully!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter a valid amount'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: const Text("Set Budget"),
          ),
        ],
      ),
    );
  }

  // Show dialog to add income/expense
  void _showAddTransactionDialog({bool isIncome = true}) {
    final TextEditingController amountController = TextEditingController();
    final TextEditingController descriptionController = TextEditingController();
    final TextEditingController categoryController = TextEditingController();
    String? selectedProject;
    String? receiptNumber;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter dialogSetState) {
            return AlertDialog(
              title: Text(isIncome ? "Add Income" : "Add Expense"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Amount
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.attach_money),
                        border: const OutlineInputBorder(),
                        labelText: 'Amount',
                        suffixText: 'USD',
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    // Description
                    TextField(
                      controller: descriptionController,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.description),
                        border: OutlineInputBorder(),
                        labelText: 'Description',
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 16),
                    
                    // Category
                    TextField(
                      controller: categoryController,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.category),
                        border: OutlineInputBorder(),
                        labelText: 'Category',
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    // Receipt Number (optional)
                    TextField(
                      onChanged: (value) {
                        receiptNumber = value.isNotEmpty ? value : null;
                      },
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.receipt),
                        border: OutlineInputBorder(),
                        labelText: 'Receipt Number (optional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    // Link to Project (optional)
                    if (_availableProjects.isNotEmpty) ...[
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          "Link to Project (optional):",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxWidth: 300),
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedProject,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText: 'Select a project',
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          isExpanded: true,
                          items: [
                            const DropdownMenuItem<String>(
                              value: null,
                              child: Text('No project linked', overflow: TextOverflow.ellipsis),
                            ),
                            // Filter out any potentially deleted projects
                            ..._availableProjects.where((project) {
                              final projectName = project['name'] ?? project['program_name'] ?? '';
                              return projectName.isNotEmpty;
                            }).map((project) {
                              final projectName = project['name'] ?? project['program_name'] ?? 'Unnamed Project';
                              return DropdownMenuItem<String>(
                                value: projectName,
                                child: Text(projectName, overflow: TextOverflow.ellipsis),
                              );
                            }),
                          ],
                          onChanged: (value) {
                            dialogSetState(() {
                              selectedProject = value;
                            });
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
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
                    backgroundColor: isIncome ? Colors.green : Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final amount = double.tryParse(amountController.text);
                    
                    if (amount == null || amount <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a valid amount'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }
                    
                    if (descriptionController.text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a description'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }
                    
                    final transaction = {
                      'id': DateTime.now().millisecondsSinceEpoch.toString(),
                      'amount': amount,
                      'description': descriptionController.text,
                      'category': categoryController.text.isNotEmpty ? categoryController.text : (isIncome ? 'Income' : 'Expense'),
                      'project': selectedProject,
                      'receiptNumber': receiptNumber,
                      'date': _getCurrentDate(),
                      'datetime': _getCurrentDateTime(),
                      'status': 'Pending',
                      'type': isIncome ? 'Income' : 'Expense',
                    };
                    
                    Navigator.pop(context);
                    await _saveTransaction(transaction);
                    
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Transaction submitted for chairman approval'),
                          backgroundColor: Colors.blue,
                        ),
                      );
                    }
                  },
                  child: Text(isIncome ? "Add Income" : "Add Expense"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Show edit transaction dialog
  void _showEditTransactionDialog(Map<String, dynamic> transaction) {
    final TextEditingController amountController = TextEditingController(text: transaction['amount'].toString());
    final TextEditingController descriptionController = TextEditingController(text: transaction['description']);
    final TextEditingController categoryController = TextEditingController(text: transaction['category']);
    String? selectedProject = transaction['project'];
    String? receiptNumber = transaction['receiptNumber'];
    bool isIncome = transaction['type'] == 'Income';
    
    // Validate selectedProject exists in available projects
    if (selectedProject != null && _availableProjects.isNotEmpty) {
      final projectExists = _availableProjects.any((p) => 
        (p['name'] ?? p['program_name']) == selectedProject
      );
      if (!projectExists) selectedProject = null;
    }

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter dialogSetState) {
            return AlertDialog(
              title: Text(isIncome ? "Edit Income" : "Edit Expense"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.attach_money),
                        border: OutlineInputBorder(),
                        labelText: 'Amount',
                        suffixText: 'USD',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: descriptionController,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.description),
                        border: OutlineInputBorder(),
                        labelText: 'Description',
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: categoryController,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.category),
                        border: OutlineInputBorder(),
                        labelText: 'Category',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: TextEditingController(text: receiptNumber ?? ''),
                      onChanged: (value) {
                        receiptNumber = value.isNotEmpty ? value : null;
                      },
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.receipt),
                        border: OutlineInputBorder(),
                        labelText: 'Receipt Number (optional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_availableProjects.isNotEmpty) ...[
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          "Link to Project (optional):",
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxWidth: 300),
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedProject,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText: 'Select a project',
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          isExpanded: true,
                          items: [
                            const DropdownMenuItem<String>(
                              value: null,
                              child: Text('No project linked', overflow: TextOverflow.ellipsis),
                            ),
                            // Filter out any potentially deleted projects
                            ..._availableProjects.where((project) {
                              final projectName = project['name'] ?? project['program_name'] ?? '';
                              return projectName.isNotEmpty;
                            }).map((project) {
                              final projectName = project['name'] ?? project['program_name'] ?? 'Unnamed Project';
                              return DropdownMenuItem<String>(
                                value: projectName,
                                child: Text(projectName, overflow: TextOverflow.ellipsis),
                              );
                            }),
                          ],
                          onChanged: (value) {
                            dialogSetState(() {
                              selectedProject = value;
                            });
                          },
                        ),
                      ),
                    ],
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
                    final amount = double.tryParse(amountController.text);
                    
                    if (amount == null || amount <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a valid amount'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }
                    
                    if (descriptionController.text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a description'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }
                    
                    Navigator.pop(context);
                    
                    await _updateTransaction(transaction['id'], {
                      'amount': amount,
                      'description': descriptionController.text,
                      'category': categoryController.text,
                      'project': selectedProject,
                      'receipt_number': receiptNumber,
                    });
                    
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Transaction updated successfully'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  },
                  child: const Text("Update"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Show transaction details
  void _showTransactionDetails(Map<String, dynamic> transaction) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(transaction['type'] == 'Income' ? 'Income Details' : 'Expense Details'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow("Amount:", "\$${transaction['amount'].toStringAsFixed(2)}"),
              _buildDetailRow("Description:", transaction['description']),
              _buildDetailRow("Category:", transaction['category']),
              if (transaction['project'] != null)
                _buildDetailRow("Linked Project:", transaction['project']),
              if (transaction['receiptNumber'] != null)
                _buildDetailRow("Receipt #:", transaction['receiptNumber']),
              _buildDetailRow("Date:", transaction['date']),
              _buildDetailRow("Time:", transaction['datetime'].toString().split(' ')[1]),
              _buildDetailRow("Status:", transaction['status']),
              _buildDetailRow("Type:", transaction['type']),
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

  // Show pending transactions for chairman approval
  void _showPendingTransactionsDialog() {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (BuildContext context, StateSetter dialogSetState) {
          return AlertDialog(
            title: const Text("Pending Transactions"),
            content: SizedBox(
              width: double.maxFinite,
              height: 400,
              child: _pendingTransactions.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle, size: 50, color: Colors.green),
                          SizedBox(height: 16),
                          Text("No pending transactions"),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _pendingTransactions.length,
                      itemBuilder: (context, index) {
                        final transaction = _pendingTransactions[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      transaction['type'] == 'Income' 
                                        ? Icons.arrow_circle_up 
                                        : Icons.arrow_circle_down,
                                      color: transaction['type'] == 'Income' ? Colors.green : Colors.red,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            transaction['description'],
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            "\$${transaction['amount'].toStringAsFixed(2)} • ${transaction['category']}",
                                            style: TextStyle(color: Colors.grey[600], fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () => _approveTransaction(index, dialogSetState),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green,
                                          foregroundColor: Colors.white,
                                          fixedSize: const Size.fromHeight(36),
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        ),
                                        label: const Text('Approve', style: TextStyle(fontSize: 12)),
                                        icon: const Icon(Icons.check, size: 16),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () => _rejectTransaction(index, dialogSetState),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red,
                                          foregroundColor: Colors.white,
                                          fixedSize: const Size.fromHeight(36),
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        ),
                                        label: const Text('Reject', style: TextStyle(fontSize: 12)),
                                        icon: const Icon(Icons.close, size: 16),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Close"),
              ),
            ],
          );
        },
      ),
    );
  }

  // Approve a pending transaction
  Future<void> _approveTransaction(int index, StateSetter dialogSetState) async {
    final transaction = _pendingTransactions[index];
    
    try {
      // Get SK Chairman user ID
      final chairmanResponse = await SupabaseService.client
        .from('users')
        .select('id')
        .eq('role', 'SK_Chairman')
        .single();
      
      final chairmanId = chairmanResponse['id'];
      
      await SupabaseService.client.from('budget_entries').update({
        'status': 'approved',
        'approved_by': chairmanId,
        'approved_at': DateTime.now().toIso8601String(),
      }).eq('id', int.parse(transaction['id']));
      
      await _loadBudgetData();
    } catch (e) {
      debugPrint('Error approving transaction: $e');
    }
    
    if (mounted) {
      dialogSetState(() {});
      setState(() {});
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transaction approved'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // Reject a pending transaction
  Future<void> _rejectTransaction(int index, StateSetter dialogSetState) async {
    final transaction = _pendingTransactions[index];
    
    try {
      // Get SK Chairman user ID
      final chairmanResponse = await SupabaseService.client
        .from('users')
        .select('id')
        .eq('role', 'SK_Chairman')
        .single();
      
      final chairmanId = chairmanResponse['id'];
      
      await SupabaseService.client.from('budget_entries').update({
        'status': 'rejected',
        'approved_by': chairmanId,
        'approved_at': DateTime.now().toIso8601String(),
      }).eq('id', int.parse(transaction['id']));
      
      await _loadBudgetData();
    } catch (e) {
      debugPrint('Error rejecting transaction: $e');
    }
    
    if (mounted) {
      dialogSetState(() {});
      setState(() {});
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transaction rejected'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Get filtered transactions
  List<Map<String, dynamic>> _getFilteredTransactions() {
    final allTransactions = [..._incomeTransactions, ..._expenseTransactions, ..._pendingTransactions];
    
    if (_selectedFilter == 'All') {
      return allTransactions;
    } else {
      return allTransactions.where((transaction) => 
        transaction['status'] == _selectedFilter
      ).toList();
    }
  }

  // Get status color
  Color _getStatusColor(String status) {
    switch (status) {
      case 'Approved':
        return Colors.green;
      case 'Pending':
        return Colors.orange;
      case 'Rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  // Show allocate budget dialog
  void _showAllocateBudgetDialog() {
    if (_availableProjects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No projects available for budget allocation'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final TextEditingController amountController = TextEditingController();
    String? selectedProject;
    final TextEditingController notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter dialogSetState) {
            return AlertDialog(
              title: const Text("Allocate Budget to Project"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: DropdownButtonFormField<String>(
                        initialValue: selectedProject,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.business),
                          border: OutlineInputBorder(),
                          labelText: 'Select Project',
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        isExpanded: true,
                        items: _availableProjects.map((project) {
                          final projectName = project['name'] ?? project['program_name'] ?? 'Unnamed Project';
                          return DropdownMenuItem<String>(
                            value: projectName,
                            child: Text(projectName, overflow: TextOverflow.ellipsis),
                          );
                        }).toList(),
                        onChanged: (value) {
                          dialogSetState(() {
                            selectedProject = value;
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.attach_money),
                        border: OutlineInputBorder(),
                        labelText: 'Allocation Amount',
                        suffixText: 'USD',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.note),
                        border: OutlineInputBorder(),
                        labelText: 'Notes (optional)',
                      ),
                      maxLines: 2,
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
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    if (selectedProject == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please select a project'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    final amount = double.tryParse(amountController.text);
                    if (amount == null || amount <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a valid amount'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    final allocation = {
                      'id': DateTime.now().millisecondsSinceEpoch.toString(),
                      'project': selectedProject,
                      'amount': amount,
                      'notes': notesController.text,
                      'status': 'Pending',
                      'date': _getCurrentDate(),
                      'datetime': _getCurrentDateTime(),
                    };

                    Navigator.pop(context);
                    await _saveBudgetAllocation(allocation);

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Budget allocation submitted for chairman approval'),
                          backgroundColor: Colors.blue,
                        ),
                      );
                    }
                  },
                  child: const Text("Submit for Approval"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Save budget allocation
  Future<void> _saveBudgetAllocation(Map<String, dynamic> allocation) async {
    _pendingAllocations.add(allocation);
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_allocations', json.encode(_pendingAllocations));
    if (mounted) {
      setState(() {});
    }
  }

  // Show pending allocations dialog
  void _showPendingAllocationsDialog() {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (BuildContext context, StateSetter dialogSetState) {
          return AlertDialog(
            title: const Text("Pending Budget Allocations"),
            content: SizedBox(
              width: double.maxFinite,
              height: 400,
              child: _pendingAllocations.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle, size: 50, color: Colors.green),
                          SizedBox(height: 16),
                          Text("No pending allocations"),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _pendingAllocations.length,
                      itemBuilder: (context, index) {
                        final allocation = _pendingAllocations[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.account_balance, color: Colors.blue),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            allocation['project'],
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            "\$${allocation['amount'].toStringAsFixed(2)}",
                                            style: const TextStyle(color: Colors.blue, fontSize: 16, fontWeight: FontWeight.bold),
                                          ),
                                          if (allocation['notes']?.isNotEmpty == true)
                                            Text(
                                              allocation['notes'],
                                              style: TextStyle(color: Colors.grey[600], fontSize: 12),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () => _approveAllocation(index, dialogSetState),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green,
                                          foregroundColor: Colors.white,
                                        ),
                                        icon: const Icon(Icons.check, size: 18),
                                        label: const Text('Approve'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () => _rejectAllocation(index, dialogSetState),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red,
                                          foregroundColor: Colors.white,
                                        ),
                                        icon: const Icon(Icons.close, size: 18),
                                        label: const Text('Reject'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Close"),
              ),
            ],
          );
        },
      ),
    );
  }

  // Approve budget allocation
  Future<void> _approveAllocation(int index, StateSetter dialogSetState) async {
    final allocation = _pendingAllocations[index];
    _pendingAllocations.removeAt(index);

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_allocations', json.encode(_pendingAllocations));

    if (mounted) {
      dialogSetState(() {});
      setState(() {});

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Budget allocation of \$${allocation['amount'].toStringAsFixed(2)} to ${allocation['project']} approved'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // Reject budget allocation
  Future<void> _rejectAllocation(int index, StateSetter dialogSetState) async {
    final allocation = _pendingAllocations[index];
    _pendingAllocations.removeAt(index);

    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_allocations', json.encode(_pendingAllocations));

    if (mounted) {
      dialogSetState(() {});
      setState(() {});

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Budget allocation to ${allocation['project']} rejected'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Load monthly reports from Supabase
  Future<void> _loadMonthlyReports() async {
    try {
      final response = await SupabaseService.client
        .from('monthly_financial_reports')
        .select()
        .order('month_year', ascending: false);
      
      if (mounted) {
        setState(() {
          _monthlyReports = response.map((report) {
          return {
            'id': report['id'].toString(),
            'month_year': report['month_year'] ?? '',
            'opening_balance': (report['opening_balance'] as num?)?.toDouble() ?? 0.0,
            'total_income': (report['total_income'] as num?)?.toDouble() ?? 0.0,
            'total_expenses': (report['total_expenses'] as num?)?.toDouble() ?? 0.0,
            'closing_balance': (report['closing_balance'] as num?)?.toDouble() ?? 0.0,
            'notes': report['notes'] ?? '',
            'filename': report['filename'] ?? '',
            'created_at': report['uploaded_at'] ?? '',
          };
          }).toList();
        });
      }
      
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('monthly_reports', json.encode(_monthlyReports));
        } catch (e) {
      debugPrint('Error loading monthly reports from Supabase: $e');
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? reportsJson = prefs.getString('monthly_reports');
      if (reportsJson != null) {
        if (mounted) {
          setState(() {
            _monthlyReports = List<Map<String, dynamic>>.from(json.decode(reportsJson));
          });
        }
      }
    }
  }

  // Generate monthly report
  Future<void> _generateMonthlyReport() async {
    await _showMonthSelectionDialog();
    
    if (_selectedReportMonth.isEmpty) return;
    
    final existingReport = _monthlyReports.firstWhere(
      (report) => report['month_year'] == _selectedReportMonth,
      orElse: () => {},
    );
    
    if (existingReport.isNotEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Report already exists for this month'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }
    
    _reportOpeningBalance = await _calculateOpeningBalance(_selectedReportMonth);
    final monthlyData = await _calculateMonthlyTotals(_selectedReportMonth);
    _reportClosingBalance = _reportOpeningBalance + monthlyData['total_income']! - monthlyData['total_expenses']!;
    
    await _showReportPreviewDialog(monthlyData);
  }



  Future<double> _calculateOpeningBalance(String selectedMonth) async {
    try {
      final parts = selectedMonth.split('-');
      if (parts.length != 2) return 0.0;
      
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      
      DateTime currentDate = DateTime(year, month, 1);
      DateTime previousMonth = DateTime(currentDate.year, currentDate.month - 1, 1);
      String previousMonthStr = "${previousMonth.year}-${previousMonth.month.toString().padLeft(2, '0')}";
      
      final previousReport = _monthlyReports.firstWhere(
        (report) => report['month_year'] == previousMonthStr,
        orElse: () => {},
      );
      
      if (previousReport.isNotEmpty) {
        return previousReport['closing_balance'] ?? 0.0;
      }
      
      return _currentBalance;
    } catch (e) {
      debugPrint('Error calculating opening balance: $e');
      return _currentBalance;
    }
  }

  Future<Map<String, double>> _calculateMonthlyTotals(String selectedMonth) async {
    try {
      final parts = selectedMonth.split('-');
      if (parts.length != 2) return {'total_income': 0.0, 'total_expenses': 0.0};
      
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      
      double totalIncome = 0.0;
      double totalExpenses = 0.0;
      
      final allTransactions = [..._incomeTransactions, ..._expenseTransactions];
      
      for (var transaction in allTransactions) {
        final transDate = DateTime.parse(transaction['date']);
        
        if (transDate.year == year && transDate.month == month) {
          if (transaction['type'] == 'Income' && transaction['status'] == 'Approved') {
            totalIncome += transaction['amount'];
          } else if (transaction['type'] == 'Expense' && transaction['status'] == 'Approved') {
            totalExpenses += transaction['amount'];
          }
        }
      }
      
      return {'total_income': totalIncome, 'total_expenses': totalExpenses};
    } catch (e) {
      debugPrint('Error calculating monthly totals: $e');
      return {'total_income': 0.0, 'total_expenses': 0.0};
    }
  }

  // Load available monthly reports for selection
  Future<void> _loadAvailableMonthlyReports() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? reportsJson = prefs.getString("reports");
      if (reportsJson != null) {
        List<dynamic> reports = json.decode(reportsJson);
        if (mounted) {
          setState(() {
            _monthlyReportsForSelection = List<Map<String, dynamic>>.from(reports);
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading monthly reports for selection: $e');
    }
  }

  Future<void> _showMonthSelectionDialog() async {
    final now = DateTime.now();
    final List<String> months = [];
    
    for (int i = 0; i < 12; i++) {
      final date = DateTime(now.year, now.month - i);
      months.add("${date.year}-${date.month.toString().padLeft(2, '0')}");
    }
    
    String? selectedMonth;
    _selectedMonthlyReports.clear();
    _uploadedDocumentPath = null;
    _uploadedDocumentName = null;
    
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, dialogSetState) {
          final monthReports = _monthlyReportsForSelection.where((report) {
            if (selectedMonth == null) return false;
            try {
              final reportDate = DateTime.parse(report['date'] ?? report['created_at'] ?? '');
              final parts = selectedMonth!.split('-');
              final targetYear = int.parse(parts[0]);
              final targetMonth = int.parse(parts[1]);
              return reportDate.year == targetYear && reportDate.month == targetMonth;
            } catch (e) {
              return false;
            }
          }).toList();
          
          return AlertDialog(
            title: const Text("Generate Financial Report"),
            content: SizedBox(
              width: double.maxFinite,
              height: 500,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("Select Month:", style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(
                      height: 150,
                      child: ListView.builder(
                        itemCount: months.length,
                        itemBuilder: (context, index) {
                          return RadioListTile<String>(
                            title: Text(months[index]),
                            value: months[index],
                            groupValue: selectedMonth,
                            onChanged: (value) {
                              dialogSetState(() {
                                selectedMonth = value;
                                _selectedMonthlyReports.clear();
                              });
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    if (selectedMonth != null && monthReports.isNotEmpty) ...[
                      const Text("Include Reports:", style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 120,
                        child: ListView.builder(
                          itemCount: monthReports.length,
                          itemBuilder: (context, index) {
                            final report = monthReports[index];
                            final reportId = report['reportType'] ?? report['id']?.toString() ?? index.toString();
                            return CheckboxListTile(
                              dense: true,
                              title: Text(report['reportType'] ?? 'Report ${index + 1}', style: const TextStyle(fontSize: 12)),
                              subtitle: Text('Status: ${report['status'] ?? 'Draft'}', style: const TextStyle(fontSize: 10)),
                              value: _selectedMonthlyReports.contains(reportId),
                              onChanged: (value) {
                                dialogSetState(() {
                                  if (value == true) {
                                    _selectedMonthlyReports.add(reportId);
                                  } else {
                                    _selectedMonthlyReports.remove(reportId);
                                  }
                                });
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    
                    const Text("Upload Document (optional):", style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    if (_uploadedDocumentName != null) ...[
                      Row(
                        children: [
                          const Icon(Icons.attach_file, size: 16),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_uploadedDocumentName!, style: const TextStyle(fontSize: 12))),
                          IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              dialogSetState(() {
                                _uploadedDocumentPath = null;
                                _uploadedDocumentName = null;
                              });
                            },
                          ),
                        ],
                      ),
                    ] else ...[
                      ElevatedButton.icon(
                        onPressed: () async {
                          final result = await FilePicker.platform.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: ['pdf', 'doc', 'docx', 'png', 'jpg', 'jpeg'],
                          );
                          if (result != null) {
                            dialogSetState(() {
                              _uploadedDocumentPath = result.files.single.path;
                              _uploadedDocumentName = result.files.single.name;
                            });
                          }
                        },
                        icon: const Icon(Icons.upload_file, size: 16),
                        label: const Text('Upload Document', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                    const SizedBox(height: 16),
                    
                    TextField(
                      onChanged: (value) => _reportNotes = value,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                onPressed: selectedMonth == null ? null : () {
                  _selectedReportMonth = selectedMonth!;
                  Navigator.pop(context);
                },
                child: const Text("Continue"),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showReportPreviewDialog(Map<String, double> monthlyData) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Monthly Report: $_selectedReportMonth"),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildReportDetailRow("Opening Balance:", "\$${_reportOpeningBalance.toStringAsFixed(2)}"),
              _buildReportDetailRow("Total Income:", "\$${monthlyData['total_income']!.toStringAsFixed(2)}", isGreen: true),
              _buildReportDetailRow("Total Expenses:", "\$${monthlyData['total_expenses']!.toStringAsFixed(2)}", isRed: true),
              const Divider(),
              _buildReportDetailRow("Closing Balance:", "\$${_reportClosingBalance.toStringAsFixed(2)}", 
                isBold: true, 
                isGreen: _reportClosingBalance > 0,
                isRed: _reportClosingBalance < 0,
              ),
              if (_reportNotes.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text("Notes:", style: TextStyle(fontWeight: FontWeight.bold)),
                Text(_reportNotes),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _saveMonthlyReport(monthlyData);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: Text(widget.userRole == 'Secretary' ? "Submit for Approval" : "Save Report"),
          ),
        ],
      ),
    );
  }

  Widget _buildReportDetailRow(String label, String value, {bool isBold = false, bool isGreen = false, bool isRed = false}) {
    Color? textColor;
    if (isGreen) textColor = Colors.green;
    if (isRed) textColor = Colors.red;
    
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: isBold ? FontWeight.bold : FontWeight.normal)),
          Text(value, style: TextStyle(fontWeight: isBold ? FontWeight.bold : FontWeight.normal, color: textColor)),
        ],
      ),
    );
  }

  // Load pending reports
  Future<void> _loadPendingReports() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? reportsJson = prefs.getString('pending_reports');
      if (reportsJson != null) {
        _pendingReports = List<Map<String, dynamic>>.from(json.decode(reportsJson));
        if (mounted) {
          setState(() {});
        }
      }
    } catch (e) {
      debugPrint('Error loading pending reports: $e');
    }
  }

  // Save monthly report
  Future<void> _saveMonthlyReport(Map<String, double> monthlyData) async {
    try {
      final filename = "financial_report_${_selectedReportMonth.replaceAll('-', '_')}.pdf";
      SharedPreferences prefs = await SharedPreferences.getInstance();
      int? currentUserId = prefs.getInt('user_id');
      
      final reportData = {
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'month_year': _selectedReportMonth,
        'opening_balance': _reportOpeningBalance,
        'total_income': monthlyData['total_income'],
        'total_expenses': monthlyData['total_expenses'],
        'closing_balance': _reportClosingBalance,
        'notes': _reportNotes.isNotEmpty ? _reportNotes : null,
        'filename': _uploadedDocumentName ?? filename,
        'document_path': _uploadedDocumentPath,
        'included_reports': _selectedMonthlyReports,
        'created_by': currentUserId,
        'status': 'pending',
        'created_at': DateTime.now().toIso8601String(),
      };
      
      if (widget.userRole == 'Secretary') {
        _pendingReports.add(reportData);
        await prefs.setString('pending_reports', json.encode(_pendingReports));
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Financial statement sent to ${widget.userRole == 'Treasurer' ? 'Chairman' : 'Chairman'} for pending approval'),
              backgroundColor: Colors.blue,
            ),
          );
        }
      } else {
        await SupabaseService.client.from('monthly_financial_reports').insert(reportData);
        await _loadMonthlyReports();
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Monthly financial report saved to database'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
      
      _selectedReportMonth = '';
      _reportNotes = '';
      if (mounted) {
        setState(() {});
      }
      
    } catch (e) {
      debugPrint('Error saving monthly report: $e');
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

  // Approve pending report
  Future<void> _approveReport(int index) async {
    try {
      final report = _pendingReports[index];
      await SupabaseService.client.from('monthly_financial_reports').insert(report);
      
      _pendingReports.removeAt(index);
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('pending_reports', json.encode(_pendingReports));
      
      await _loadMonthlyReports();
      if (mounted) {
        setState(() {});
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Financial report approved and saved to database'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error approving report: $e');
    }
  }

  // Reject pending report
  Future<void> _rejectReport(int index) async {
    _pendingReports.removeAt(index);
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_reports', json.encode(_pendingReports));
    
    if (mounted) {
      setState(() {});
    }
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Financial report rejected'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showMonthlyReportsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Monthly Financial Reports"),
        content: SizedBox(
          width: double.maxFinite,
          height: 500,
          child: Column(
            children: [
              if (widget.userRole == 'Secretary')
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _generateMonthlyReport,
                    icon: const Icon(Icons.add),
                    label: const Text("Generate Report"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              
              Expanded(
                child: _monthlyReports.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.description, size: 50, color: Colors.grey),
                            SizedBox(height: 16),
                            Text("No monthly reports found"),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: _monthlyReports.length,
                        itemBuilder: (context, index) {
                          final report = _monthlyReports[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        report['month_year'],
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      ),
                                      Text(
                                        "\$${report['closing_balance'].toStringAsFixed(2)}",
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: (report['closing_balance'] as num) > 0 ? Colors.green : Colors.red,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (report['notes'] != null && report['notes'].isNotEmpty)
                                    Text(
                                      report['notes'].length > 50 ? "${report['notes'].substring(0, 50)}..." : report['notes'],
                                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                                    ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(child: Text("Income: \$${report['total_income'].toStringAsFixed(2)}", style: const TextStyle(fontSize: 12, color: Colors.green))),
                                      Expanded(child: Text("Expenses: \$${report['total_expenses'].toStringAsFixed(2)}", style: const TextStyle(fontSize: 12, color: Colors.red))),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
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
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredTransactions = _getFilteredTransactions();
    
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
              await _refreshProjects();
              await _loadBudgetData();
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Budget Management",
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.isChairman ? "Chairman View" : (widget.userRole == 'BMO' ? "BMO View" : "Treasurer View"),
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue[700],
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(height: 20),

                // Financial Overview - Clean white card
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.grey.shade300, width: 1),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Financial Overview",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),
                        const SizedBox(height: 16),
                        
                        // Vertical layout to prevent overflow
                        Column(
                          children: [
                            _buildStatItem(
                              title: "Total Budget",
                              amount: _totalBudgetAllocated,
                              icon: Icons.account_balance_wallet,
                              onTap: !widget.isChairman ? _showSetBudgetDialog : null,
                              showEdit: !widget.isChairman && _totalBudgetAllocated == 0,
                              isBlue: true,
                            ),
                            const SizedBox(height: 12),
                            
                            _buildStatItem(
                              title: "Current Balance",
                              amount: _currentBalance,
                              icon: Icons.balance,
                              isPositive: _currentBalance >= 0,
                              isBalance: true,
                            ),
                            const SizedBox(height: 12),
                            
                            _buildStatItem(
                              title: "Total Income",
                              amount: _totalIncome,
                              icon: Icons.arrow_circle_up,
                              isIncome: true,
                            ),
                            const SizedBox(height: 12),
                            
                            _buildStatItem(
                              title: "Total Expenses",
                              amount: _totalExpenses,
                              icon: Icons.arrow_circle_down,
                              isIncome: false,
                            ),
                          ],
                        ),
                        
                        const SizedBox(height: 16),
                        const Divider(),
                        const SizedBox(height: 16),
                        
                        // Monthly Reports Button
                        ElevatedButton.icon(
                          onPressed: _showMonthlyReportsDialog,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            minimumSize: const Size(double.infinity, 0),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.description, size: 20),
                          label: const Text("Monthly Financial Reports"),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Manage Transactions - Only for Treasurer and BMO
                if (widget.userRole == 'Treasurer' || widget.userRole == 'BMO')
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.grey.shade300, width: 1),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            "Manage Transactions",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _showAddTransactionDialog(isIncome: true),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  icon: const Icon(Icons.add, size: 20),
                                  label: const Text("Add Income"),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _showAddTransactionDialog(isIncome: false),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  icon: const Icon(Icons.remove, size: 20),
                                  label: const Text("Add Expense"),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: _showAllocateBudgetDialog,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              minimumSize: const Size(double.infinity, 0),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.account_balance, size: 20),
                            label: const Text("Allocate Budget to Project"),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 20),

                // Pending Transactions for Chairman
                if ((widget.userRole == 'SK_Chairman' || widget.userRole == 'Chairman') && _pendingTransactions.isNotEmpty)
                  Card(
                    elevation: 0,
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
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.pending_actions, color: Colors.orange),
                              const SizedBox(width: 8),
                              Text(
                                "${_pendingTransactions.length} Pending Transaction${_pendingTransactions.length > 1 ? 's' : ''}",
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: _showPendingTransactionsDialog,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              minimumSize: const Size(250, 0),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.check_circle, size: 20),
                            label: const Text("Review Transactions"),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 20),

                // Pending Financial Reports for Chairman
                if ((widget.userRole == 'SK_Chairman' || widget.userRole == 'Chairman') && _pendingReports.isNotEmpty)
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.purple.shade300, width: 2),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.purple.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.description, color: Colors.purple),
                              const SizedBox(width: 8),
                              Text(
                                "${_pendingReports.length} Pending Financial Report${_pendingReports.length > 1 ? 's' : ''}",
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.purple,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: () => showDialog(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text("Pending Financial Reports"),
                                content: SizedBox(
                                  width: double.maxFinite,
                                  height: 400,
                                  child: ListView.builder(
                                    itemCount: _pendingReports.length,
                                    itemBuilder: (context, index) {
                                      final report = _pendingReports[index];
                                      return Card(
                                        child: Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                "Month: ${report['month_year']}",
                                                style: const TextStyle(fontWeight: FontWeight.bold),
                                              ),
                                              Text("Closing Balance: \$${report['closing_balance'].toStringAsFixed(2)}"),
                                              if (report['notes'] != null) Text("Notes: ${report['notes']}"),
                                              const SizedBox(height: 8),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: ElevatedButton(
                                                      onPressed: () {
                                                        Navigator.pop(context);
                                                        _approveReport(index);
                                                      },
                                                      style: ElevatedButton.styleFrom(
                                                        backgroundColor: Colors.green,
                                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                                      ),
                                                      child: const Text('Approve', style: TextStyle(fontSize: 12)),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: ElevatedButton(
                                                      onPressed: () {
                                                        Navigator.pop(context);
                                                        _rejectReport(index);
                                                      },
                                                      style: ElevatedButton.styleFrom(
                                                        backgroundColor: Colors.red,
                                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                                      ),
                                                      child: const Text('Reject', style: TextStyle(fontSize: 12)),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text("Close"),
                                  ),
                                ],
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.purple,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              minimumSize: const Size(200, 0),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.check_circle, size: 18),
                            label: const Text("Review Reports", style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 20),

                // Pending Budget Allocations for Chairman
                if ((widget.userRole == 'SK_Chairman' || widget.userRole == 'Chairman') && _pendingAllocations.isNotEmpty)
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.blue.shade300, width: 2),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.account_balance, color: Colors.blue),
                              const SizedBox(width: 8),
                              Text(
                                "${_pendingAllocations.length} Pending Budget Allocation${_pendingAllocations.length > 1 ? 's' : ''}",
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: _showPendingAllocationsDialog,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.check_circle, size: 20),
                            label: const Text("Review Allocations"),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 20),

                // Recent Transactions - Clean white card
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.grey.shade300, width: 1),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              "Recent Transactions",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: DropdownButton<String>(
                                value: _selectedFilter,
                                underline: const SizedBox(),
                                borderRadius: BorderRadius.circular(8),
                                isDense: true,
                                items: _filterOptions.map((filter) {
                                  return DropdownMenuItem<String>(
                                    value: filter,
                                    child: Text(
                                      filter,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  );
                                }).toList(),
                                onChanged: (value) {
                                  if (mounted) {
                                    setState(() {
                                      _selectedFilter = value!;
                                    });
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Transactions List
                        if (filteredTransactions.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.account_balance_wallet,
                                    size: 50,
                                    color: Colors.grey[400],
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    "No transactions yet",
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: Colors.grey,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    "Add your first income or expense",
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          Column(
                            children: [
                              for (var transaction in filteredTransactions.take(3)) // Limit to 3
                                Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[50],
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.grey.shade200),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: transaction['type'] == 'Income' 
                                              ? Colors.green.withOpacity(0.1) 
                                              : Colors.red.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Icon(
                                          transaction['type'] == 'Income' 
                                              ? Icons.arrow_circle_up 
                                              : Icons.arrow_circle_down,
                                          color: transaction['type'] == 'Income' ? Colors.green : Colors.red,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              transaction['description'],
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              "${transaction['category']} • ${transaction['date']}",
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey[600],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            "${transaction['type'] == 'Income' ? '+' : '-'}\$${transaction['amount'].toStringAsFixed(2)}",
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: transaction['type'] == 'Income' ? Colors.green : Colors.red,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: _getStatusColor(transaction['status']).withOpacity(0.9),
                                                  borderRadius: BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  transaction['status'],
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ),
                                              if ((widget.userRole == 'SK_Chairman' || widget.userRole == 'Chairman') && transaction['status'] == 'Pending') ...[
                                                const SizedBox(width: 4),
                                                GestureDetector(
                                                  onTap: () {
                                                    final index = _pendingTransactions.indexWhere((t) => t['id'] == transaction['id']);
                                                    if (index != -1) {
                                                      showDialog(
                                                        context: context,
                                                        builder: (context) => AlertDialog(
                                                          title: const Text('Review Transaction'),
                                                          content: Text('Approve or reject this ${transaction['type'].toLowerCase()}?'),
                                                          actions: [
                                                            TextButton(
                                                              onPressed: () {
                                                                Navigator.pop(context);
                                                                _rejectTransaction(index, (fn) {});
                                                              },
                                                              child: const Text('Reject', style: TextStyle(color: Colors.red)),
                                                            ),
                                                            ElevatedButton(
                                                              onPressed: () {
                                                                Navigator.pop(context);
                                                                _approveTransaction(index, (fn) {});
                                                              },
                                                              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                                                              child: const Text('Approve'),
                                                            ),
                                                          ],
                                                        ),
                                                      );
                                                    }
                                                  },
                                                  child: Container(
                                                    padding: const EdgeInsets.all(4),
                                                    decoration: BoxDecoration(
                                                      color: Colors.blue.withOpacity(0.1),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(Icons.rate_review, size: 12, color: Colors.blue),
                                                  ),
                                                ),
                                              ],
                                              if ((widget.userRole == 'Secretary' || widget.userRole == 'Treasurer') && transaction['status'] == 'Approved') ...[
                                                const SizedBox(width: 4),
                                                GestureDetector(
                                                  onTap: () => _showEditTransactionDialog(transaction),
                                                  child: Container(
                                                    padding: const EdgeInsets.all(4),
                                                    decoration: BoxDecoration(
                                                      color: Colors.orange.withOpacity(0.1),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(Icons.edit, size: 12, color: Colors.orange),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Build stat item widget - Simplified to prevent overflow
  Widget _buildStatItem({
    required String title,
    required double amount,
    required IconData icon,
    VoidCallback? onTap,
    bool showEdit = false,
    bool isPositive = true,
    bool? isIncome,
    bool isBalance = false,
    bool isBlue = false,
  }) {
    Color iconColor = isBlue ? Colors.blue : Colors.blue;
    String statusText = "";
    
    // Determine colors based on card type
    if (isIncome != null) {
      iconColor = isIncome ? Colors.green : Colors.red;
    } else if (isBalance) {
      iconColor = isPositive ? Colors.green : Colors.red;
      statusText = isPositive ? "Positive Balance" : "Negative Balance";
    }
    
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(
          minHeight: 100, // Fixed height to prevent overflow
        ),
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(icon, color: iconColor, size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  "\$${amount.toStringAsFixed(2)}",
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                if (statusText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 10,
                        color: iconColor.withOpacity(0.8),
                      ),
                    ),
                  ),
              ],
            ),
            if (showEdit)
              Positioned(
                top: 0,
                right: 0,
                child: GestureDetector(
                  onTap: onTap,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.edit,
                      size: 12,
                      color: Colors.blue,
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