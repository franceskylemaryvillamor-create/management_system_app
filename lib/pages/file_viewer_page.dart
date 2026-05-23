import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as path;
import '../services/file_service.dart';

class FileViewerPage extends StatefulWidget {
  final String fileName;
  
  const FileViewerPage({super.key, required this.fileName});

  @override
  State<FileViewerPage> createState() => _FileViewerPageState();
}

class _FileViewerPageState extends State<FileViewerPage> {
  File? _localFile;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFile();
  }

  Future<void> _loadFile() async {
    try {
      setState(() {
        _isLoading = true;
        _error = null;
      });

      final file = await FileService.downloadFile(widget.fileName);
      
      if (file != null && await file.exists()) {
        setState(() {
          _localFile = file;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Failed to download file';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Error loading file: $e';
        _isLoading = false;
      });
    }
  }

  Widget _buildFileViewer() {
    if (_localFile == null) return const SizedBox();
    
    final extension = path.extension(widget.fileName).toLowerCase();
    
    switch (extension) {
      case '.pdf':
        return PDFView(
          filePath: _localFile!.path,
          enableSwipe: true,
          swipeHorizontal: false,
          autoSpacing: false,
          pageFling: false,
        );
      
      case '.jpg':
      case '.jpeg':
      case '.png':
        return InteractiveViewer(
          child: Image.file(
            _localFile!,
            fit: BoxFit.contain,
          ),
        );
      
      case '.docx':
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.description, size: 64, color: Colors.blue),
              const SizedBox(height: 16),
              Text(
                'Word Document',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                widget.fileName,
                style: Theme.of(context).textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => _openWithExternalApp(),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Open with External App'),
              ),
            ],
          ),
        );
      
      default:
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.file_present, size: 64, color: Colors.grey),
              const SizedBox(height: 16),
              Text(
                'Unsupported File Type',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                widget.fileName,
                style: Theme.of(context).textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
    }
  }

  Future<void> _openWithExternalApp() async {
    if (_localFile != null) {
      await OpenFile.open(_localFile!.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.fileName),
        actions: [
          if (_localFile != null)
            IconButton(
              onPressed: _openWithExternalApp,
              icon: const Icon(Icons.open_in_new),
              tooltip: 'Open with external app',
            ),
          IconButton(
            onPressed: _loadFile,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error, size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text(
                        'Error',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: Theme.of(context).textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: _loadFile,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _buildFileViewer(),
    );
  }
}