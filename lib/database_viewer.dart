import 'package:flutter/material.dart';
import 'services/supabase_service.dart';

class DatabaseViewer extends StatefulWidget {
  const DatabaseViewer({super.key});

  @override
  State<DatabaseViewer> createState() => _DatabaseViewerState();
}

class _DatabaseViewerState extends State<DatabaseViewer> {
  Map<String, List<Map<String, dynamic>>> _allData = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAllTables();
  }

  Future<void> _loadAllTables() async {
    setState(() => _isLoading = true);
    
    final data = await SupabaseService.readAllTables();
    
    setState(() {
      _allData = data;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Database Viewer'),
        backgroundColor: Colors.orange,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAllTables,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _allData.keys.length,
              itemBuilder: (context, index) {
                final tableName = _allData.keys.elementAt(index);
                final tableData = _allData[tableName]!;
                
                return Card(
                  margin: const EdgeInsets.all(8),
                  child: ExpansionTile(
                    title: Text(
                      '$tableName (${tableData.length} rows)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    children: [
                      if (tableData.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('No data'),
                        )
                      else
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            columns: tableData.first.keys
                                .map((key) => DataColumn(label: Text(key)))
                                .toList(),
                            rows: tableData
                                .map((row) => DataRow(
                                      cells: row.values
                                          .map((value) => DataCell(
                                                Text(value?.toString() ?? ''),
                                              ))
                                          .toList(),
                                    ))
                                .toList(),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}