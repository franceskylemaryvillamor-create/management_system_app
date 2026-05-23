import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../services/supabase_service.dart';

class HomePage extends StatefulWidget {
  final Map<String, int> projectStatusCount;
  final Map<String, int> reportCategoryCount;
  final double monthlyIncome;
  final double monthlyExpenses;

  const HomePage({
    super.key,
    this.projectStatusCount = const {},
    this.reportCategoryCount = const {},
    this.monthlyIncome = 0.0,
    this.monthlyExpenses = 0.0,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _projectCount = 0;
  int _reportCount = 0;
  int _logbookCount = 0;
  int _budgetTransactionCount = 0;
  List<Map<String, dynamic>> _recentActivities = [];
  List<Map<String, dynamic>> _logbookData = [];
  List<Map<String, dynamic>> _officials = [];
  String _selectedView = 'projects'; // projects, reports, logbook, budget
  
  // Carousel controller and current index
  final PageController _carouselController = PageController();
  int _currentCarouselIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadAllData();
    _loadOfficials();
  }

  @override
  void dispose() {
    _carouselController.dispose();
    super.dispose();
  }

  Future<void> _loadAllData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    List<Map<String, dynamic>> activities = [];
    List<Map<String, dynamic>> logbookEntries = [];

    // Projects
    String? projectsJson = prefs.getString("projects");
    int newProjectCount = 0;
    if (projectsJson != null) {
      try {
        final List<dynamic> list = json.decode(projectsJson);
        newProjectCount = list.length;
        for (var project in list) {
          activities.add({
            'type': 'Project',
            'action': project['name'] ?? project['program_name'] ?? 'Unnamed',
            'date': project['created_at'] ?? project['start_date'] ?? DateTime.now().toIso8601String(),
          });
        }
      } catch (e) {}
    }

    // Reports
    String? reportsJson = prefs.getString("reports");
    int newReportCount = 0;
    if (reportsJson != null) {
      try {
        final List<dynamic> list = json.decode(reportsJson);
        newReportCount = list.length;
        for (var report in list) {
          activities.add({
            'type': 'Report',
            'action': report['reportType'] ?? 'Report',
            'date': report['date'] ?? DateTime.now().toIso8601String(),
          });
        }
      } catch (e) {}
    }

    // Logbook - Process for chart data
    String? logbooksJson = prefs.getString("logbooks");
    int newLogbookCount = 0;
    if (logbooksJson != null) {
      try {
        final List<dynamic> list = json.decode(logbooksJson);
        newLogbookCount = list.length;
        
        // Group logbook entries by date for the chart
        Map<String, int> dailyLogs = {};
        for (var log in list) {
          String? dateStr = log['date'];
          if (dateStr != null) {
            // Extract date part (YYYY-MM-DD)
            String dateKey = dateStr.split(' ')[0];
            dailyLogs[dateKey] = (dailyLogs[dateKey] ?? 0) + 1;
          }
          
          activities.add({
            'type': 'Logbook',
            'action': '${log['name']} logged in',
            'date': log['date'] ?? DateTime.now().toString().split(' ')[0],
          });
        }
        
        // Get last 7 days
        final now = DateTime.now();
        for (int i = 6; i >= 0; i--) {
          final date = now.subtract(Duration(days: i));
          final dateStr = DateFormat('MM/dd').format(date);
          final count = dailyLogs[DateFormat('yyyy-MM-dd').format(date)] ?? 0;
          logbookEntries.add({
            'date': dateStr,
            'count': count,
            'fullDate': date,
          });
        }
      } catch (e) {}
    }

    // Budget - Load actual budget transactions
    int budgetCount = 0;
    try {
      String? incomeJson = prefs.getString('income_transactions');
      String? expenseJson = prefs.getString('expense_transactions');
      String? pendingJson = prefs.getString('pending_transactions');
      
      if (incomeJson != null) {
        final incomeList = json.decode(incomeJson) as List;
        budgetCount += incomeList.length;
        for (var transaction in incomeList) {
          activities.add({
            'type': 'Income',
            'action': '${transaction['description']} - \$${transaction['amount'].toStringAsFixed(2)}',
            'date': transaction['date'] ?? DateTime.now().toIso8601String(),
          });
        }
      }
      
      if (expenseJson != null) {
        final expenseList = json.decode(expenseJson) as List;
        budgetCount += expenseList.length;
        for (var transaction in expenseList) {
          activities.add({
            'type': 'Expense',
            'action': '${transaction['description']} - \$${transaction['amount'].toStringAsFixed(2)}',
            'date': transaction['date'] ?? DateTime.now().toIso8601String(),
          });
        }
      }
      
      if (pendingJson != null) {
        final pendingList = json.decode(pendingJson) as List;
        budgetCount += pendingList.length;
        for (var transaction in pendingList) {
          activities.add({
            'type': transaction['type'] == 'Income' ? 'Income' : 'Expense',
            'action': '${transaction['description']} - \$${transaction['amount'].toStringAsFixed(2)} (Pending)',
            'date': transaction['date'] ?? DateTime.now().toIso8601String(),
          });
        }
      }
    } catch (e) {}

    activities.sort((a, b) => b['date'].compareTo(a['date']));

    setState(() {
      _projectCount = newProjectCount;
      _reportCount = newReportCount;
      _logbookCount = newLogbookCount;
      _budgetTransactionCount = budgetCount;
      _recentActivities = activities.take(5).toList();
      _logbookData = logbookEntries;
    });
  }

  // Load SK Officials from Supabase
  Future<void> _loadOfficials() async {
    try {
      final response = await SupabaseService.client
        .from('sk_officials')
        .select()
        .order('position_order', ascending: true);
      
      if (mounted) {
        setState(() {
          _officials = response.map((official) => {
            'name': official['name'] ?? 'Unknown Official',
            'role': official['role'] ?? 'Official',
            'image': official['image_path'] ?? 'assets/carousel/sk1.jpg',
          }).toList();
        });
        
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('sk_officials', json.encode(_officials));
      }
    } catch (e) {
      debugPrint('Error loading officials from Supabase: $e');
      // Fallback to local storage
      SharedPreferences prefs = await SharedPreferences.getInstance();
      String? officialsJson = prefs.getString('sk_officials');
      if (officialsJson != null && mounted) {
        setState(() {
          _officials = List<Map<String, dynamic>>.from(json.decode(officialsJson));
        });
      } else {
        // Default fallback data
        if (mounted) {
          setState(() {
            _officials = [
              {'name': 'Hon. Mikayla Cara S. Ramos', 'role': 'SK Councilor', 'image': 'assets/carousel/sk1.jpg'},
              {'name': 'Hon. John Lloyd M. Lumidao', 'role': 'SK Councilor', 'image': 'assets/carousel/sk2.jpg'},
              {'name': 'Hon. Mark Jem V. Palomaria', 'role': 'SK Councilor', 'image': 'assets/carousel/sk3.jpg'},
              {'name': 'Hon. Jenerose J. Evangelio', 'role': 'SK Councilor', 'image': 'assets/carousel/sk4.jpg'},
              {'name': 'Hon. John Rovic P. Patino', 'role': 'SK Councilor', 'image': 'assets/carousel/sk5.jpg'},
              {'name': 'Hon. Princess Joy T. Tuazon', 'role': 'SK Councilor', 'image': 'assets/carousel/sk6.jpg'},
              {'name': 'Ms. Zaira Jean J. Pabellon', 'role': 'SK Treasurer', 'image': 'assets/carousel/sk7.jpg'},
              {'name': 'Ms. Jewelyn S. Guico', 'role': 'Secretary', 'image': 'assets/carousel/sk8.jpg'},
            ];
          });
        }
      }
    }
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
            padding: const EdgeInsets.all(20),
            child: RefreshIndicator(
              onRefresh: _loadAllData,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const Text(
                    "Dashboard Overview",
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  ),
                  const SizedBox(height: 20),
                  
                  // SK Officials Carousel - UPDATED WITH NEW STYLE
                  SizedBox(
                    height: 400,
                    child: Stack(
                      children: [
                        // Main carousel
                        Positioned.fill(
                          child: PageView.builder(
                            controller: _carouselController,
                            itemCount: _officials.length,
                            onPageChanged: (index) {
                              setState(() {
                                _currentCarouselIndex = index;
                              });
                            },
                            itemBuilder: (context, index) {
                              return Container(
                                margin: const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 8,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      // Background Image
                                      Image.asset(
                                        _officials[index]['image']!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stackTrace) {
                                          return Container(
                                            color: Colors.grey[300],
                                            child: Center(
                                              child: Column(
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  const Icon(Icons.person, size: 64, color: Colors.grey),
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    _officials[index]['name']!,
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      fontSize: 16,
                                                      fontWeight: FontWeight.bold,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      
                                      // Gradient overlay
                                      Container(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.bottomCenter,
                                            end: Alignment.topCenter,
                                            colors: [
                                              Colors.black.withOpacity(0.8),
                                              Colors.black.withOpacity(0.3),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                      ),
                                      
                                      // Content overlay
                                      Positioned(
                                        bottom: 0,
                                        left: 0,
                                        right: 0,
                                        child: Container(
                                          padding: const EdgeInsets.all(20),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _officials[index]['name']!,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.bold,
                                                  shadows: [
                                                    Shadow(
                                                      blurRadius: 10,
                                                      color: Colors.black,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                _officials[index]['role']!,
                                                style: TextStyle(
                                                  color: Colors.white.withOpacity(0.9),
                                                  fontSize: 14,
                                                  shadows: [
                                                    const Shadow(
                                                      blurRadius: 5,
                                                      color: Colors.black,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        
                        // Previous button (left)
                        if (_officials.length > 1)
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: AnimatedOpacity(
                                opacity: _currentCarouselIndex > 0 ? 1.0 : 0.3,
                                duration: const Duration(milliseconds: 200),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.6),
                                    shape: BoxShape.circle,
                                  ),
                                  child: IconButton(
                                    icon: const Icon(Icons.chevron_left, color: Colors.white, size: 32),
                                    onPressed: _currentCarouselIndex > 0
                                        ? () {
                                            _carouselController.previousPage(
                                              duration: const Duration(milliseconds: 300),
                                              curve: Curves.easeInOut,
                                            );
                                          }
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        
                        // Next button (right)
                        if (_officials.length > 1)
                          Positioned(
                            right: 0,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: AnimatedOpacity(
                                opacity: _currentCarouselIndex < _officials.length - 1 ? 1.0 : 0.3,
                                duration: const Duration(milliseconds: 200),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.6),
                                    shape: BoxShape.circle,
                                  ),
                                  child: IconButton(
                                    icon: const Icon(Icons.chevron_right, color: Colors.white, size: 32),
                                    onPressed: _currentCarouselIndex < _officials.length - 1
                                        ? () {
                                            _carouselController.nextPage(
                                              duration: const Duration(milliseconds: 300),
                                              curve: Curves.easeInOut,
                                            );
                                          }
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        
                        // Bottom indicators
                        if (_officials.length > 1)
                          Positioned(
                            bottom: 10,
                            left: 0,
                            right: 0,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(_officials.length, (index) {
                                return GestureDetector(
                                  onTap: () {
                                    _carouselController.animateToPage(
                                      index,
                                      duration: const Duration(milliseconds: 300),
                                      curve: Curves.easeInOut,
                                    );
                                  },
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(horizontal: 4),
                                    width: _currentCarouselIndex == index ? 12 : 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: _currentCarouselIndex == index ? BoxShape.rectangle : BoxShape.circle,
                                      borderRadius: _currentCarouselIndex == index ? BorderRadius.circular(4) : null,
                                      color: _currentCarouselIndex == index ? Colors.orange : Colors.white.withOpacity(0.7),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),
                  
                  // Quick Stats
                  const Text('📊 Quick Stats', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blue)),
                  const SizedBox(height: 16),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildStatItem('Projects', _projectCount, Icons.folder, 'projects'),
                        const SizedBox(width: 16),
                        _buildStatItem('Reports', _reportCount, Icons.bar_chart, 'reports'),
                        const SizedBox(width: 16),
                        _buildStatItem('Logbook', _logbookCount, Icons.book, 'logbook'),
                        const SizedBox(width: 16),
                        _buildStatItem('Budget', _budgetTransactionCount, Icons.wallet, 'budget'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  
                  // Dynamic Content Based on Selected View
                  if (_selectedView == 'projects')
                    Card(
                      elevation: 4,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('📋 Project Overview', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange)),
                            const SizedBox(height: 12),
                            if ((widget.projectStatusCount['Planned'] ?? 0) + (widget.projectStatusCount['On-going'] ?? 0) + (widget.projectStatusCount['Completed'] ?? 0) > 0)
                              SizedBox(
                                height: 200,
                                child: PieChart(
                                  PieChartData(
                                    sections: [
                                      if ((widget.projectStatusCount['Planned'] ?? 0) > 0)
                                        PieChartSectionData(
                                          value: (widget.projectStatusCount['Planned'] ?? 0).toDouble(),
                                          title: '${widget.projectStatusCount['Planned']}',
                                          color: Colors.blue,
                                          radius: 50,
                                          titleStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                                        ),
                                      if ((widget.projectStatusCount['On-going'] ?? 0) > 0)
                                        PieChartSectionData(
                                          value: (widget.projectStatusCount['On-going'] ?? 0).toDouble(),
                                          title: '${widget.projectStatusCount['On-going']}',
                                          color: Colors.orange,
                                          radius: 50,
                                          titleStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                                        ),
                                      if ((widget.projectStatusCount['Completed'] ?? 0) > 0)
                                        PieChartSectionData(
                                          value: (widget.projectStatusCount['Completed'] ?? 0).toDouble(),
                                          title: '${widget.projectStatusCount['Completed']}',
                                          color: Colors.green,
                                          radius: 50,
                                          titleStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                                        ),
                                    ],
                                    sectionsSpace: 2,
                                    centerSpaceRadius: 40,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            _buildLegendItem('Planned', Colors.blue, widget.projectStatusCount['Planned'] ?? 0),
                            _buildLegendItem('On-going', Colors.orange, widget.projectStatusCount['On-going'] ?? 0),
                            _buildLegendItem('Completed', Colors.green, widget.projectStatusCount['Completed'] ?? 0),
                            const SizedBox(height: 16),
                            const Divider(),
                            const SizedBox(height: 8),
                            const Text('Recent Activities', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.orange)),
                            const SizedBox(height: 8),
                            if (_recentActivities.where((a) => a['type'] == 'Project').isEmpty)
                              const Center(child: Text('No recent project activities', style: TextStyle(color: Colors.grey)))
                            else
                              ..._recentActivities.where((a) => a['type'] == 'Project').take(3).map((activity) => ListTile(
                                dense: true,
                                leading: Icon(_getActivityIcon(activity['type']), color: Colors.blue, size: 20),
                                title: Text(activity['action']),
                                subtitle: Text('${activity['type']} • ${activity['date']}'),
                              )),
                          ],
                        ),
                      ),
                    ),
                  
                  if (_selectedView == 'reports')
                    Card(
                      elevation: 4,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('📊 Report Categories', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange)),
                            const SizedBox(height: 12),
                            
                            // Bar Chart for Report Categories
                            if (widget.reportCategoryCount.isNotEmpty)
                              SizedBox(
                                height: 180,
                                child: BarChart(
                                  BarChartData(
                                    alignment: BarChartAlignment.center,
                                    maxY: widget.reportCategoryCount.values.reduce((a, b) => a > b ? a : b).toDouble() + 1,
                                    barTouchData: BarTouchData(
                                      enabled: true,
                                      touchTooltipData: BarTouchTooltipData(
                                        tooltipBgColor: Colors.white,
                                        tooltipPadding: const EdgeInsets.all(8),
                                        tooltipMargin: 8,
                                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                                          final category = widget.reportCategoryCount.keys.elementAt(groupIndex);
                                          return BarTooltipItem(
                                            '$category\n${rod.toY.toInt()}',
                                            const TextStyle(
                                              color: Colors.black,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    titlesData: FlTitlesData(
                                      show: true,
                                      bottomTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          getTitlesWidget: (value, meta) {
                                            final index = value.toInt();
                                            if (index >= 0 && index < widget.reportCategoryCount.length) {
                                              final category = widget.reportCategoryCount.keys.elementAt(index);
                                              return Padding(
                                                padding: const EdgeInsets.only(top: 8.0),
                                                child: Text(
                                                  category.length > 8 ? '${category.substring(0, 8)}...' : category,
                                                  style: const TextStyle(fontSize: 10),
                                                  textAlign: TextAlign.center,
                                                ),
                                              );
                                            }
                                            return const Text('');
                                          },
                                        ),
                                      ),
                                      leftTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          getTitlesWidget: (value, meta) {
                                            return Text(
                                              value.toInt().toString(),
                                              style: const TextStyle(fontSize: 10),
                                            );
                                          },
                                          interval: 1,
                                        ),
                                      ),
                                      rightTitles: const AxisTitles(),
                                      topTitles: const AxisTitles(),
                                    ),
                                    gridData: const FlGridData(show: false),
                                    borderData: FlBorderData(
                                      show: true,
                                      border: Border.all(color: Colors.grey.shade300),
                                    ),
                                    barGroups: widget.reportCategoryCount.entries.map((entry) {
                                      final index = widget.reportCategoryCount.keys.toList().indexOf(entry.key);
                                      return BarChartGroupData(
                                        x: index,
                                        barRods: [
                                          BarChartRodData(
                                            toY: entry.value.toDouble(),
                                            width: 16,
                                            borderRadius: const BorderRadius.vertical(
                                              top: Radius.circular(4),
                                            ),
                                            color: _getReportCategoryColor(index),
                                          ),
                                        ],
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),
                            
                            const SizedBox(height: 16),
                            // Legend
                            Wrap(
                              spacing: 16,
                              runSpacing: 8,
                              children: widget.reportCategoryCount.entries.map((entry) {
                                final index = widget.reportCategoryCount.keys.toList().indexOf(entry.key);
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: _getReportCategoryColor(index),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${entry.key} (${entry.value})',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 16),
                            const Divider(),
                            const SizedBox(height: 8),
                            const Text('Recent Activities', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.orange)),
                            const SizedBox(height: 8),
                            if (_recentActivities.where((a) => a['type'] == 'Report').isEmpty)
                              const Center(child: Text('No recent report activities', style: TextStyle(color: Colors.grey)))
                            else
                              ..._recentActivities.where((a) => a['type'] == 'Report').take(3).map((activity) => ListTile(
                                dense: true,
                                leading: Icon(_getActivityIcon(activity['type']), color: Colors.green, size: 20),
                                title: Text(activity['action']),
                                subtitle: Text('${activity['type']} • ${activity['date']}'),
                              )),
                          ],
                        ),
                      ),
                    ),
                  
                  if (_selectedView == 'budget')
                    Card(
                      elevation: 4,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('💰 Financial Overview (This Month)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange)),
                            const SizedBox(height: 12),
                            _buildLegendItem('Income', Colors.green, widget.monthlyIncome.toInt()),
                            _buildLegendItem('Expenses', Colors.red, widget.monthlyExpenses.toInt()),
                            const Divider(),
                            _buildLegendItem('Net Balance', (widget.monthlyIncome - widget.monthlyExpenses) >= 0 ? Colors.green : Colors.red, (widget.monthlyIncome - widget.monthlyExpenses).toInt()),
                            const SizedBox(height: 16),
                            const Divider(),
                            const SizedBox(height: 8),
                            const Text('Recent Activities', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.orange)),
                            const SizedBox(height: 8),
                            if (_recentActivities.where((a) => a['type'] == 'Income' || a['type'] == 'Expense').isEmpty)
                              const Center(child: Text('No recent budget activities', style: TextStyle(color: Colors.grey)))
                            else
                              ..._recentActivities.where((a) => a['type'] == 'Income' || a['type'] == 'Expense').take(3).map((activity) => ListTile(
                                dense: true,
                                leading: Icon(_getActivityIcon(activity['type']), color: activity['type'] == 'Income' ? Colors.green : Colors.red, size: 20),
                                title: Text(activity['action'], overflow: TextOverflow.ellipsis),
                                subtitle: Text('${activity['type']} • ${activity['date']}'),
                              )),
                          ],
                        ),
                      ),
                    ),
                  
                  if (_selectedView == 'logbook')
                    Card(
                      elevation: 4,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('📝 Logbook Activity (Last 7 Days)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange)),
                            const SizedBox(height: 12),
                            
                            // Line Chart for Logbook Activity
                            if (_logbookData.isNotEmpty)
                              SizedBox(
                                height: 200,
                                child: LineChart(
                                  LineChartData(
                                    gridData: const FlGridData(show: true, drawVerticalLine: false),
                                    titlesData: FlTitlesData(
                                      show: true,
                                      bottomTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          getTitlesWidget: (value, meta) {
                                            final index = value.toInt();
                                            if (index >= 0 && index < _logbookData.length) {
                                              return Padding(
                                                padding: const EdgeInsets.only(top: 8.0),
                                                child: Text(
                                                  _logbookData[index]['date'],
                                                  style: const TextStyle(fontSize: 10),
                                                ),
                                              );
                                            }
                                            return const Text('');
                                          },
                                        ),
                                      ),
                                      leftTitles: AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: true,
                                          getTitlesWidget: (value, meta) {
                                            return Text(
                                              value.toInt().toString(),
                                              style: const TextStyle(fontSize: 10),
                                            );
                                          },
                                          interval: 1,
                                        ),
                                      ),
                                      rightTitles: const AxisTitles(),
                                      topTitles: const AxisTitles(),
                                    ),
                                    borderData: FlBorderData(
                                      show: true,
                                      border: Border.all(color: Colors.grey.shade300),
                                    ),
                                    minX: 0,
                                    maxX: (_logbookData.length - 1).toDouble(),
                                    minY: 0,
                                    maxY: _logbookData.map((e) => e['count']).reduce((a, b) => a > b ? a : b).toDouble() + 1,
                                    lineBarsData: [
                                      LineChartBarData(
                                        spots: _logbookData.asMap().entries.map((entry) {
                                          return FlSpot(
                                            entry.key.toDouble(),
                                            entry.value['count'].toDouble(),
                                          );
                                        }).toList(),
                                        isCurved: true,
                                        color: Colors.orange,
                                        barWidth: 3,
                                        isStrokeCapRound: true,
                                        dotData: const FlDotData(show: true),
                                        belowBarData: BarAreaData(
                                          show: true,
                                          gradient: LinearGradient(
                                            colors: [
                                              Colors.orange.withOpacity(0.3),
                                              Colors.orange.withOpacity(0.1),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              const Center(
                                child: Column(
                                  children: [
                                    SizedBox(height: 40),
                                    Icon(Icons.show_chart, size: 50, color: Colors.grey),
                                    SizedBox(height: 16),
                                    Text('No logbook data for the last 7 days', style: TextStyle(color: Colors.grey)),
                                  ],
                                ),
                              ),
                            
                            const SizedBox(height: 16),
                            
                            // Recent Logbook Entries
                            const Text('Recent Activities', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.orange)),
                            const SizedBox(height: 8),
                            if (_recentActivities.where((a) => a['type'] == 'Logbook').isEmpty)
                              const Center(child: Text('No recent logbook activities', style: TextStyle(color: Colors.grey)))
                            else
                              ..._recentActivities.where((a) => a['type'] == 'Logbook').take(3).map((activity) => ListTile(
                                dense: true,
                                leading: Icon(_getActivityIcon(activity['type']), color: Colors.orange, size: 20),
                                title: Text(activity['action']),
                                subtitle: Text('${activity['type']} • ${activity['date']}'),
                              )),
                          ],
                        ),
                      ),
                    )
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, int count, IconData icon, String viewKey) {
    bool isSelected = _selectedView == viewKey;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedView = viewKey;
        });
      },
      child: Container(
        width: 100,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? Colors.orange : Colors.orange.shade50,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: isSelected ? Colors.white : Colors.orange, size: 28),
            const SizedBox(height: 8),
            Text(count.toString(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: isSelected ? Colors.white : Colors.black)),
            Text(label, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color, int count) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(width: 16, height: 16, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          Text('$count', style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  IconData _getActivityIcon(String type) {
    switch (type) {
      case 'Project': return Icons.folder;
      case 'Report': return Icons.bar_chart;
      case 'Logbook': return Icons.book;
      case 'Budget': return Icons.wallet;
      case 'Income': return Icons.arrow_circle_up;
      case 'Expense': return Icons.arrow_circle_down;
      default: return Icons.history;
    }
  }

  Color _getReportCategoryColor(int index) {
    final colors = [
      Colors.blue,
      Colors.green,
      Colors.orange,
      Colors.purple,
      Colors.red,
      Colors.teal,
      Colors.pink,
    ];
    return colors[index % colors.length];
  }
}