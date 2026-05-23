import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'supabase_service.dart';

class FileService {
  static const String bucketName = 'documents';
  
  // Get list of files from Supabase storage
  static Future<List<Map<String, dynamic>>> getFilesList() async {
    try {
      final files = await SupabaseService.client.storage
          .from(bucketName)
          .list();
      
      return files.map((file) => {
        'name': file.name,
        'id': file.id,
        'updated_at': file.updatedAt,
        'created_at': file.createdAt,
        'last_accessed_at': file.lastAccessedAt,
        'metadata': file.metadata,
      }).toList();
    } catch (e) {
      debugPrint('Error getting files list: $e');
      return [];
    }
  }
  
  // Download and cache file from Supabase
  static Future<File?> downloadFile(String fileName) async {
    try {
      // Get app documents directory
      final directory = await getApplicationDocumentsDirectory();
      final localPath = path.join(directory.path, 'cached_files', fileName);
      final localFile = File(localPath);
      
      // Create directory if it doesn't exist
      await localFile.parent.create(recursive: true);
      
      // Check if file already exists locally
      if (await localFile.exists()) {
        debugPrint('File already cached: $fileName');
        return localFile;
      }
      
      // Download from Supabase
      final bytes = await SupabaseService.client.storage
          .from(bucketName)
          .download(fileName);
      
      // Save to local file
      await localFile.writeAsBytes(bytes);
      debugPrint('File downloaded and cached: $fileName');
      
      return localFile;
    } catch (e) {
      debugPrint('Error downloading file $fileName: $e');
      return null;
    }
  }
  
  // Get file bytes directly (for in-memory operations)
  static Future<Uint8List?> getFileBytes(String fileName) async {
    try {
      final bytes = await SupabaseService.client.storage
          .from(bucketName)
          .download(fileName);
      
      return bytes;
    } catch (e) {
      debugPrint('Error getting file bytes for $fileName: $e');
      return null;
    }
  }
  
  // Get public URL for file (if bucket is public)
  static String getPublicUrl(String fileName) {
    try {
      return SupabaseService.client.storage
          .from(bucketName)
          .getPublicUrl(fileName);
    } catch (e) {
      debugPrint('Error getting public URL for $fileName: $e');
      return '';
    }
  }
  
  // Check if file is supported for viewing
  static bool isSupportedFile(String fileName) {
    final extension = path.extension(fileName).toLowerCase();
    return ['.pdf', '.docx', '.jpg', '.jpeg', '.png'].contains(extension);
  }
  
  // Get file type based on extension
  static String getFileType(String fileName) {
    final extension = path.extension(fileName).toLowerCase();
    switch (extension) {
      case '.pdf':
        return 'PDF Document';
      case '.docx':
        return 'Word Document';
      case '.jpg':
      case '.jpeg':
        return 'JPEG Image';
      case '.png':
        return 'PNG Image';
      default:
        return 'Unknown';
    }
  }
  
  // Clear cached files
  static Future<void> clearCache() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final cacheDir = Directory(path.join(directory.path, 'cached_files'));
      
      if (await cacheDir.exists()) {
        await cacheDir.delete(recursive: true);
        debugPrint('Cache cleared successfully');
      }
    } catch (e) {
      debugPrint('Error clearing cache: $e');
    }
  }
}