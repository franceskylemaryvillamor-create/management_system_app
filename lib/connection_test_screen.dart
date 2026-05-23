import 'package:flutter/material.dart';
import 'services/supabase_service.dart';

class ConnectionTestScreen extends StatefulWidget {
  const ConnectionTestScreen({super.key});

  @override
  State<ConnectionTestScreen> createState() => _ConnectionTestScreenState();
}

class _ConnectionTestScreenState extends State<ConnectionTestScreen> {
  Map<String, dynamic>? connectionStatus;
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    _checkConnection();
  }

  Future<void> _checkConnection() async {
    setState(() {
      isLoading = true;
    });

    try {
      // Get current status
      final status = SupabaseService.getConnectionStatus();
      
      // Test connection if not already tested
      if (!status['connectionTested']) {
        await SupabaseService.testConnection();
      }
      
      // Get updated status
      final updatedStatus = SupabaseService.getConnectionStatus();
      
      setState(() {
        connectionStatus = updatedStatus;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        connectionStatus = {
          'error': e.toString(),
          ...SupabaseService.getConnectionStatus(),
        };
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Supabase Connection Test'),
        backgroundColor: Colors.orange,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Supabase Connection Status',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            
            if (isLoading)
              const Center(child: CircularProgressIndicator())
            else if (connectionStatus != null) ...[
              _buildStatusCard(),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _checkConnection,
                child: const Text('Refresh Connection Status'),
              ),
            ] else
              const Text('No connection data available'),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard() {
    final status = connectionStatus!;
    final isConnected = status['isConnected'] ?? false;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isConnected ? Icons.check_circle : Icons.error,
                  color: isConnected ? Colors.green : Colors.red,
                  size: 32,
                ),
                const SizedBox(width: 12),
                Text(
                  isConnected ? 'Connected' : 'Not Connected',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isConnected ? Colors.green : Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            _buildStatusRow('Initialized', status['isInitialized']),
            _buildStatusRow('Has Client', status['hasClient']),
            _buildStatusRow('Connection Tested', status['connectionTested']),
            _buildStatusRow('Connected', status['isConnected']),
            
            const SizedBox(height: 12),
            Text('Supabase URL: ${status['supabaseUrl']}'),
            
            if (status['error'] != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  border: Border.all(color: Colors.red.shade200),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Error: ${status['error']}',
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusRow(String label, bool? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 150,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Icon(
            value == true ? Icons.check : Icons.close,
            color: value == true ? Colors.green : Colors.red,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(value == true ? 'Yes' : 'No'),
        ],
      ),
    );
  }
}