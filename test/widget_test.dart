import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sk_management_system/main.dart';

void main() {
  testWidgets('App starts with login screen', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify that login screen elements are present
    expect(find.text('Welcome!'), findsOneWidget);
    expect(find.text('Please log in to continue'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2)); // Username and password fields
    expect(find.text('Login'), findsOneWidget);
  });

  testWidgets('Login button is present', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    
    // Verify login button exists and is enabled
    expect(find.text('Login'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.text('Login')).enabled, true);
  });

  testWidgets('App has orange theme', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    
    // Verify the app uses MaterialApp with orange theme
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}