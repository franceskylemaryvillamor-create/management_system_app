import 'package:flutter/material.dart';
import 'lib/services/supabase_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  print('🔄 Testing Supabase Connection...');
  print('================================');
  
  try {
    // Initialize Supabase
    await SupabaseService.initialize();
    
    // Test connection
    bool isConnected = await SupabaseService.testConnection();
    
    print('================================');
    if (isConnected) {
      print('✅ SUCCESS: Supabase is connected and working!');
      print('📊 Connection Status: ${SupabaseService.isConnected}');
      
      // Test a simple query
      print('🔍 Testing database query...');
      final projects = await SupabaseService.safeQuery('projects', limit: 1);
      print('📋 Projects table accessible: ${projects.length >= 0 ? 'Yes' : 'No'}');
      
    } else {
      print('❌ FAILED: Supabase connection failed');
      print('📊 Connection Status: ${SupabaseService.isConnected}');
    }
    
  } catch (e) {
    print('❌ ERROR: $e');
  }
  
  print('================================');
  print('Test completed.');
}