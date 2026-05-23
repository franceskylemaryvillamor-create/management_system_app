import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'pages/dashboard.dart';
import 'services/supabase_service.dart';
import 'connection_test_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  final FocusNode _usernameFocusNode = FocusNode();
  final FocusNode _passwordFocusNode = FocusNode();

  // Authenticate with Supabase database
  Future<Map<String, dynamic>?> _authenticateUser(String username, String password) async {
    try {
      // Check if Supabase is connected
      if (!SupabaseService.isConnected) {
        print('Supabase not connected, testing connection...');
        bool connected = await SupabaseService.testConnection();
        if (!connected) {
          throw Exception('Database connection failed');
        }
      }
      
      final response = await SupabaseService.client
          .from('users')
          .select()
          .eq('username', username)
          .eq('password', password)
          .maybeSingle();
      
      return response;
    } catch (e) {
      print('Authentication error: $e');
      return null;
    }
  }

  // Fixed function to record user login
  Future<void> _recordUserLogin(String username, String fullname, String role) async {
    if (username.isEmpty) return;

    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? logbooksJson = prefs.getString("logbooks");
    List<Map<String, dynamic>> logbooks = [];

    if (logbooksJson != null) {
      List<dynamic> decodedList = json.decode(logbooksJson);
      logbooks = decodedList.map((item) => Map<String, dynamic>.from(item)).toList();
    }

    DateTime now = DateTime.now();
    String currentDate = "${now.year}-${_twoDigits(now.month)}-${_twoDigits(now.day)}";
    String currentTime = "${_twoDigits(now.hour)}:${_twoDigits(now.minute)}:${_twoDigits(now.second)}";

    // Check if user already logged today
    bool alreadyLoggedToday = logbooks.any((log) {
      String logName = log['name']?.toString() ?? '';
      String logDate = log['date']?.toString() ?? '';
      return logName == username && logDate == currentDate;
    });

    print('Duplicate check: $alreadyLoggedToday for user $username on $currentDate');
    
    if (!alreadyLoggedToday) {
      // Create new log entry
      Map<String, dynamic> newLog = {
        'name': username,
        'fullname': fullname,
        'role': role,
        'date': currentDate,
        'time': currentTime,
      };

      logbooks.insert(0, newLog);

      // Save to local storage only
      await prefs.setString("logbooks", json.encode(logbooks));
      print('New login recorded for $username at $currentTime');
    } else {
      print('Login already recorded for $username today');
    }
  }

  String _twoDigits(int n) => n >= 10 ? "$n" : "0$n";

  void _login() async {
    if (_usernameController.text.isEmpty || _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter username and password')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Test database connection first
      print('Testing database connection...');
      bool isConnected = await SupabaseService.testConnection();
      
      if (!isConnected) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Database connection failed. Please check your internet connection.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
      
      // Authenticate with database
      final user = await _authenticateUser(
        _usernameController.text,
        _passwordController.text,
      );

      if (user != null) {
        String fullname = user['fullname'] ?? _usernameController.text;
        String role = user['role'] ?? 'Treasurer';
        
        // Record login locally
        await _recordUserLogin(_usernameController.text, fullname, role);
        
        // Navigate to dashboard
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => DashboardScreen(
                username: _usernameController.text,
                fullname: fullname,
                role: role,
              ),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Invalid username or password. Try: admin / admin123'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Login error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _usernameFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Prevent resizing when keyboard appears - FORM WILL SCROLL INSTEAD
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // FIXED BACKGROUND - WON'T MOVE
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                image: DecorationImage(
                  image: AssetImage('assets/skbg.png'),
                  fit: BoxFit.cover,
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.orange.withOpacity(0.3),
                      Colors.black.withOpacity(0.4)
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
            ),
          ),
          
          // BLUR OVERLAY
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
              child: Container(color: Colors.transparent),
            ),
          ),

          // SCROLLABLE CONTENT
          SafeArea(
            child: GestureDetector(
              onTap: () {
                FocusScope.of(context).unfocus();
              },
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom,
                ),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Login Form
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 25),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(25),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                            child: Container(
                              width: 340,
                              padding: const EdgeInsets.all(25),
                              decoration: BoxDecoration(
                                color: const Color.fromARGB(255, 26, 26, 26).withOpacity(0.85),
                                borderRadius: BorderRadius.circular(25),
                                border: Border.all(
                                  color: const Color.fromARGB(255, 255, 255, 255).withOpacity(0.2),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Logo
                                  CircleAvatar(
                                    radius: 45,
                                    backgroundColor: const Color.fromARGB(255, 0, 0, 0),
                                    backgroundImage: const AssetImage('assets/sk.png'),
                                  ),
                                  const SizedBox(height: 15),

                                  const Text(
                                    'Welcome!',
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  const Text(
                                    'Please log in to continue',
                                    style: TextStyle(
                                      color: Color.fromARGB(137, 255, 255, 255),
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 25),

                                  // Username field
                                  TextField(
                                    controller: _usernameController,
                                    focusNode: _usernameFocusNode,
                                    decoration: InputDecoration(
                                      labelText: 'Username',
                                      prefixIcon: const Icon(Icons.person_outline),
                                      filled: true,
                                      fillColor: Colors.orange[50],
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 15),

                                  // Password field - SWAPPED ICONS
                                  TextField(
                                    controller: _passwordController,
                                    focusNode: _passwordFocusNode,
                                    decoration: InputDecoration(
                                      labelText: 'Password',
                                      prefixIcon: const Icon(Icons.lock_outline), // Lock on left
                                      suffixIcon: IconButton(
                                        icon: Icon(
                                          _obscurePassword 
                                              ? Icons.visibility_off 
                                              : Icons.visibility,
                                          color: Colors.grey[600],
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            _obscurePassword = !_obscurePassword;
                                          });
                                        },
                                      ), // Eye on right
                                      filled: true,
                                      fillColor: Colors.orange[50],
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    obscureText: _obscurePassword,
                                  ),
                                  const SizedBox(height: 25),

                                  // Login button
                                  ElevatedButton(
                                    onPressed: _isLoading ? null : _login,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.orange[700],
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(double.infinity, 50),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    child: _isLoading
                                        ? const SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                            ),
                                          )
                                        : const Text(
                                            'Login',
                                            style: TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                  ),
                                  const SizedBox(height: 10),

                                  // Forgot Password link
                                  TextButton(
                                    onPressed: () {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Please contact the system administrator'),
                                          duration: Duration(seconds: 2),
                                        ),
                                      );
                                    },
                                    child: const Text(
                                      'Forgot Password?',
                                      style: TextStyle(color: Colors.orange),
                                    ),
                                  ),
                                  
                                  // Connection Test button
                                  TextButton(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => const ConnectionTestScreen(),
                                        ),
                                      );
                                    },
                                    child: const Text(
                                      'Test Database Connection',
                                      style: TextStyle(color: Colors.blue),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}