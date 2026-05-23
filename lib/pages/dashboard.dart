import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../login_screen.dart';
import '../services/supabase_service.dart';
import '../debug_screen.dart';
import '../database_viewer.dart';
import 'home_page.dart';
import 'projects_page.dart';
import 'logbook_page.dart';
import 'reports_page.dart';
import 'budget_page.dart';
import 'files_list_page.dart';

class DashboardScreen extends StatefulWidget {
  final String username;
  final String fullname;
  final String role;

  const DashboardScreen({
    super.key, 
    required this.username,
    required this.fullname,
    required this.role,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  Map<String, int> _projectStatusCount = {};
  Map<String, int> _reportCategoryCount = {};
  double _monthlyIncome = 0.0;
  double _monthlyExpenses = 0.0;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final firstDayOfMonth = DateTime(now.year, now.month, 1);

    // Project Status - Load from Supabase first
    Map<String, int> projectStatus = {'Planned': 0, 'On-going': 0, 'Completed': 0};
    try {
      final response = await SupabaseService.client.from('projects').select();
      for (var project in response) {
        String status = project['status'] ?? 'Planned';
        projectStatus[status] = (projectStatus[status] ?? 0) + 1;
      }
      // Save to local storage
      await prefs.setString('projects', json.encode(response));
        } catch (e) {
      // Fallback to local storage
      String? projectsJson = prefs.getString('projects');
      if (projectsJson != null) {
        try {
          List<dynamic> projects = json.decode(projectsJson);
          for (var project in projects) {
            String status = project['status'] ?? 'Planned';
            projectStatus[status] = (projectStatus[status] ?? 0) + 1;
          }
        } catch (e) {}
      }
    }

    // Report Categories
    Map<String, int> reportCategories = {};
    String? reportsJson = prefs.getString('reports');
    if (reportsJson != null) {
      try {
        List<dynamic> reports = json.decode(reportsJson);
        for (var report in reports) {
          String type = report['reportType'] ?? 'Other';
          reportCategories[type] = (reportCategories[type] ?? 0) + 1;
        }
      } catch (e) {}
    }

    // Financial Overview (Past Month)
    double income = 0.0;
    double expenses = 0.0;
    try {
      String? incomeJson = prefs.getString('income_transactions');
      if (incomeJson != null) {
        List<dynamic> transactions = json.decode(incomeJson);
        for (var t in transactions) {
          if (t['status'] == 'Approved') {
            DateTime date = DateTime.parse(t['date']);
            if (date.isAfter(firstDayOfMonth)) {
              income += (t['amount'] as num).toDouble();
            }
          }
        }
      }
      String? expenseJson = prefs.getString('expense_transactions');
      if (expenseJson != null) {
        List<dynamic> transactions = json.decode(expenseJson);
        for (var t in transactions) {
          if (t['status'] == 'Approved') {
            DateTime date = DateTime.parse(t['date']);
            if (date.isAfter(firstDayOfMonth)) {
              expenses += (t['amount'] as num).toDouble();
            }
          }
        }
      }
    } catch (e) {}

    setState(() {
      _projectStatusCount = projectStatus;
      _reportCategoryCount = reportCategories;
      _monthlyIncome = income;
      _monthlyExpenses = expenses;
    });
  }



  // Called when page changes
  void _onPageChanged(int newIndex) {
    setState(() => _selectedIndex = newIndex);
    if (newIndex == 0) {
      _loadDashboardData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      HomePage(
        projectStatusCount: _projectStatusCount,
        reportCategoryCount: _reportCategoryCount,
        monthlyIncome: _monthlyIncome,
        monthlyExpenses: _monthlyExpenses,
      ),
      ProjectsPage(userRole: widget.role),
      LogbookPage(username: widget.username),
      ReportsPage(userRole: widget.role),
      BudgetPage(isChairman: widget.role == 'SK_Chairman', userRole: widget.role),
      const FilesListPage(),
    ];

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text('Welcome, ${widget.fullname}'),
        backgroundColor: Colors.orange,
        actions: [
          IconButton(
            icon: const Icon(Icons.storage),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const DatabaseViewer()),
              );
            },
            tooltip: 'Database Viewer',
          ),
          IconButton(
            icon: const Icon(Icons.bug_report),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const DebugScreen()),
              );
            },
            tooltip: 'Debug & Diagnostics',
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
              );
            },
            tooltip: 'Logout',
          ),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.orange[800],
        unselectedItemColor: Colors.grey,
        onTap: _onPageChanged,
        type: BottomNavigationBarType.fixed,
        showSelectedLabels: false,
        showUnselectedLabels: false,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.folder), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.book), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.account_balance_wallet), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.file_present), label: ''),
        ],
      ),
    );
  }
}