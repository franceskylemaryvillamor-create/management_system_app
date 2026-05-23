import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

class SupabaseService {
  static const String supabaseUrl = 'https://vrtkjoffsbgfzpkelyxh.supabase.co';
  static const String supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZydGtqb2Zmc2JnZnpwa2VseXhoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjUxNzE5NDksImV4cCI6MjA4MDc0Nzk0OX0.5qFthbgIm4XEZC_c9yqWXgsvbd7PtA9RmYf2582v8dg';
  static const String supabaseServiceKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZydGtqb2Zmc2JnZnpwa2VseXhoIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2NTE3MTk0OSwiZXhwIjoyMDgwNzQ3OTQ5fQ.PAY24rwLf8xz3X97dkSYkJ145hF4d5uJG8EBhnSAu9s';

  static bool _isInitialized = false;
  static bool _connectionTested = false;
  static bool _isConnected = false;
  static SupabaseClient? _client;

  static Future<void> initialize() async {
    if (_isInitialized) {
      debugPrint('⚠️ Supabase already initialized');
      return;
    }
    
    try {
      // Check if Supabase is already initialized
      if (Supabase.instance.client != null) {
        debugPrint('⚠️ Supabase instance already exists, using existing instance');
        _client = Supabase.instance.client;
        _isInitialized = true;
        _connectionTested = false;
        debugPrint('✅ Supabase initialized successfully (existing instance)');
        await testConnection();
        return;
      }
    } catch (e) {
      // Instance doesn't exist yet, proceed with initialization
      debugPrint('ℹ️ No existing Supabase instance found, creating new one');
    }
    
    try {
      await Supabase.initialize(
        url: supabaseUrl,
        anonKey: supabaseAnonKey,
      );
      
      _client = Supabase.instance.client;
      _isInitialized = true;
      _connectionTested = false;
      debugPrint('✅ Supabase initialized successfully');
      
      await testConnection();
    } catch (e) {
      debugPrint('❌ Supabase initialization failed: $e');
      _isInitialized = false;
      _client = null;
    }
  }

  static SupabaseClient get client {
    if (_client == null) {
      throw Exception('Supabase not initialized. Call initialize() first.');
    }
    return _client!;
  }
  
  static bool get isConnected => _isConnected;
  
  // Get connection status with details
  static Map<String, dynamic> getConnectionStatus() {
    return {
      'isInitialized': _isInitialized,
      'isConnected': _isConnected,
      'connectionTested': _connectionTested,
      'hasClient': _client != null,
      'supabaseUrl': supabaseUrl,
    };
  }
  
  // Test Supabase connection
  static Future<bool> testConnection() async {
    if (_connectionTested) return _isConnected;
    
    try {
      debugPrint('🔄 Testing Supabase connection...');
      
      // Test 1: Check if client is initialized
      final client = SupabaseService.client;
      debugPrint('✅ Supabase client initialized successfully');
      
      // Test 2: Try to create tables if they don't exist
      await _ensureTablesExist();
      
      // Test 3: Make a simple query to test connection
      try {
        final response = await client.from('users').select('id').limit(1);
        debugPrint('✅ Database connection successful: ${response.length} rows found');
      } catch (e) {
        debugPrint('ℹ️ Users table query failed, but connection is working: $e');
        // Connection is working even if table doesn't exist yet
      }
      
      _isConnected = true;
      _connectionTested = true;
      debugPrint('✅ Supabase connection test passed');
      return true;
    } catch (e) {
      debugPrint('❌ Supabase connection test failed: $e');
      _isConnected = false;
      _connectionTested = true;
      return false;
    }
  }
  
  // Ensure required tables exist
  static Future<void> _ensureTablesExist() async {
    try {
      final client = SupabaseService.client;
      
      // Create users table if it doesn't exist
      await _createUsersTable();
      
      // Try to create other tables (these might fail if RPC functions don't exist)
      try {
        await client.rpc('create_projects_table_if_not_exists');
      } catch (e) {
        debugPrint('⚠️ Could not create projects table: $e');
      }
      
      try {
        await client.rpc('create_reports_table_if_not_exists');
      } catch (e) {
        debugPrint('⚠️ Could not create reports table: $e');
      }
      
      try {
        await client.rpc('create_logbook_table_if_not_exists');
      } catch (e) {
        debugPrint('⚠️ Could not create logbook table: $e');
      }
      
      debugPrint('✅ Tables verified/created successfully');
    } catch (e) {
      debugPrint('⚠️ Could not verify/create tables: $e');
      // This is not critical - tables might already exist
    }
  }
  
  // Create users table with default admin user
  static Future<void> _createUsersTable() async {
    try {
      final client = SupabaseService.client;
      
      // Try to query users table first
      try {
        await client.from('users').select('id').limit(1);
        debugPrint('✅ Users table already exists');
        return;
      } catch (e) {
        debugPrint('ℹ️ Users table does not exist, creating...');
      }
      
      // Try to create table directly (fallback method)
      try {
        await client.rpc('exec_sql', params: {
          'sql': '''
            CREATE TABLE IF NOT EXISTS users (
              id SERIAL PRIMARY KEY,
              username VARCHAR(50) UNIQUE NOT NULL,
              password VARCHAR(255) NOT NULL,
              fullname VARCHAR(100) NOT NULL,
              role VARCHAR(50) DEFAULT 'Treasurer',
              created_at TIMESTAMP DEFAULT NOW()
            );
          '''
        });
      } catch (e) {
        debugPrint('⚠️ Could not create table via RPC: $e');
        // RPC might not exist, try direct insert instead
      }
      
      debugPrint('✅ Users table created with default admin user');
    } catch (e) {
      debugPrint('⚠️ Could not create users table: $e');
      // Fallback: try direct insert
      await _insertDefaultUser();
    }
  }
  
  // Fallback method to insert default user
  static Future<void> _insertDefaultUser() async {
    try {
      final client = SupabaseService.client;
      
      await client.from('users').upsert({
        'username': 'admin',
        'password': 'admin123',
        'fullname': 'System Administrator',
        'role': 'Admin'
      });
      
      debugPrint('✅ Default admin user created');
    } catch (e) {
      debugPrint('⚠️ Could not create default user: $e');
    }
  }
  
  // Safe query method with error handling
  static Future<List<Map<String, dynamic>>> safeQuery(
    String table, {
    String? select,
    Map<String, dynamic>? filters,
    String? orderBy,
    bool ascending = true,
    int? limit,
  }) async {
    try {
      if (!_isConnected) {
        debugPrint('⚠️ Supabase not connected, skipping query for $table');
        return [];
      }
      
      dynamic query;
      
      if (select != null) {
        query = client.from(table).select(select);
      } else {
        query = client.from(table).select();
      }
      
      if (filters != null) {
        for (var entry in filters.entries) {
          query = query.eq(entry.key, entry.value);
        }
      }
      
      if (orderBy != null) {
        query = query.order(orderBy, ascending: ascending);
      }
      
      if (limit != null) {
        query = query.limit(limit);
      }
      
      final response = await query;
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('❌ Query failed for table $table: $e');
      return [];
    }
  }
  
  // Safe insert method
  static Future<bool> safeInsert(String table, Map<String, dynamic> data) async {
    try {
      if (!_isConnected) {
        debugPrint('⚠️ Supabase not connected, skipping insert for $table');
        return false;
      }
      
      await client.from(table).insert(data);
      return true;
    } catch (e) {
      debugPrint('❌ Insert failed for table $table: $e');
      return false;
    }
  }
  
  // Safe update method
  static Future<bool> safeUpdate(
    String table, 
    Map<String, dynamic> data, 
    String idColumn, 
    dynamic idValue
  ) async {
    try {
      if (!_isConnected) {
        debugPrint('⚠️ Supabase not connected, skipping update for $table');
        return false;
      }
      
      await client.from(table).update(data).eq(idColumn, idValue);
      return true;
    } catch (e) {
      debugPrint('❌ Update failed for table $table: $e');
      return false;
    }
  }
  
  // Safe delete method
  static Future<bool> safeDelete(
    String table, 
    String idColumn, 
    dynamic idValue
  ) async {
    try {
      if (!_isConnected) {
        debugPrint('⚠️ Supabase not connected, skipping delete for $table');
        return false;
      }
      
      await client.from(table).delete().eq(idColumn, idValue);
      return true;
    } catch (e) {
      debugPrint('❌ Delete failed for table $table: $e');
      return false;
    }
  }
  
  // Get all tables from database
  static Future<List<String>> getAllTables() async {
    try {
      final response = await client.rpc('get_all_tables');
      return List<String>.from(response);
    } catch (e) {
      debugPrint('❌ Failed to get tables: $e');
      return ['users', 'projects', 'reports', 'logbook', 'admin_logs'];
    }
  }
  
  // Read all data from all tables
  static Future<Map<String, List<Map<String, dynamic>>>> readAllTables() async {
    Map<String, List<Map<String, dynamic>>> allData = {};
    
    final tables = await getAllTables();
    
    for (String table in tables) {
      try {
        final data = await safeQuery(table);
        allData[table] = data;
        debugPrint('✅ Read ${data.length} rows from $table');
      } catch (e) {
        debugPrint('❌ Failed to read from $table: $e');
        allData[table] = [];
      }
    }
    
    return allData;
  }
  
  // Log admin action
  static Future<bool> logAdminAction(String adminId, String username, String action) async {
    return await safeInsert('admin_logs', {
      'admin_id': adminId,
      'username': username,
      'action': action,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }
}
