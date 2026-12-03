import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:prototype_derma_condition/core/validators.dart';
import 'package:prototype_derma_condition/main.dart';
import 'package:prototype_derma_condition/screens/admin_page.dart';
import 'package:prototype_derma_condition/screens/history_page.dart';
import 'package:prototype_derma_condition/screens/reviewer_page.dart';
import 'package:prototype_derma_condition/screens/scan_page.dart';
import 'package:prototype_derma_condition/screens/splash_screen.dart';
import 'package:prototype_derma_condition/services/admin_service.dart';
import 'package:prototype_derma_condition/widgets/app_background.dart';
import 'package:prototype_derma_condition/widgets/human_check.dart';
import 'package:prototype_derma_condition/widgets/smart_image.dart';

void main() {
  testWidgets('Portal renders Facebook-style clinical feed on desktop and mobile',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const DermaScreenApp());
    await tester.pumpAndSettle();

    expect(find.text('DermaScreen Dermatology Portal'), findsOneWidget);
    expect(find.text('Dermatology Conditions Feed'), findsOneWidget);
    expect(find.text('Acne Vulgaris'), findsWidgets);
    expect(find.text('Sign in'), findsWidgets);

    // Search filters the feed down to matching condition(s)
    await tester.enterText(find.byType(TextField).first, 'Melasma');
    await tester.pumpAndSettle();
    expect(find.text('Melasma'), findsWidgets);
    expect(find.text('1 shown'), findsOneWidget);

    // Responsive mobile width renders cleanly without overflow
    await tester.binding.setSurfaceSize(const Size(400, 800));
    await tester.pumpAndSettle();
    expect(find.text('DermaScreen Dermatology Portal'), findsOneWidget);
  });

  testWidgets('Navigates to Sign In and Create Patient Account views',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const DermaScreenApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign in').first);
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Patient Portal'), findsOneWidget);
    expect(find.text('DermaScreen Patient Portal'), findsOneWidget);
    expect(find.textContaining('Type the characters shown'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);

    final createBtn = find.text('Create new patient account');
    await tester.ensureVisible(createBtn);
    await tester.pumpAndSettle();
    await tester.tap(createBtn);
    await tester.pumpAndSettle();
    expect(find.text('Create Patient Account'), findsWidgets);
    expect(find.text('Gmail address (for OTP verification)'), findsOneWidget);
    expect(find.textContaining('Type the characters shown'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);

    final signInLink = find.text('Sign in').first;
    await tester.ensureVisible(signInLink);
    await tester.pumpAndSettle();
    await tester.tap(signInLink);
    await tester.pumpAndSettle();
    final forgotBtn = find.text('Forgot password?');
    await tester.ensureVisible(forgotBtn);
    await tester.pumpAndSettle();
    await tester.tap(forgotBtn);
    await tester.pumpAndSettle();
    expect(find.text('Forgot Password'), findsOneWidget);
    expect(find.text('Find Account'), findsOneWidget);
  });

  testWidgets('Image-style HumanCheck renders Refresh button and input field',
      (WidgetTester tester) async {
    var verified = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: HumanCheck(onChanged: (v) => verified = v),
          ),
        ),
      ),
    );

    expect(find.textContaining('Type the characters shown'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text('Refresh'));
    await tester.pump();
    expect(verified, isFalse);
  });

  testWidgets('Dark mode and light mode toggle updates app theme cleanly',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const DermaScreenApp());
    await tester.pumpAndSettle();

    expect(Theme.of(tester.element(find.text('DermaScreen Dermatology Portal'))).brightness,
        Brightness.light);

    await tester.tap(find.byIcon(Icons.dark_mode_rounded));
    await tester.pumpAndSettle();

    expect(Theme.of(tester.element(find.text('DermaScreen Dermatology Portal'))).brightness,
        Brightness.dark);

    await tester.tap(find.byIcon(Icons.light_mode_rounded));
    await tester.pumpAndSettle();

    expect(Theme.of(tester.element(find.text('DermaScreen Dermatology Portal'))).brightness,
        Brightness.light);
  });

  test('Form validators enforce clinical registration rules', () {
    expect(Validators.name('Juan', label: 'First name'), isNull);
    expect(Validators.name('J', label: 'First name'), isNotNull);
    expect(Validators.contact('09171234567'), isNull);
    expect(Validators.contact('12345'), isNotNull);
    expect(Validators.email('patient@gmail.com'), isNull);
    expect(Validators.email('invalid-email'), isNotNull);
    expect(Validators.age('25'), isNull);
    expect(Validators.age('150'), isNotNull);
    expect(Validators.username('juan_01'), isNull);
    expect(Validators.password('Strong@123'), isNull);
    expect(Validators.password('weak'), isNotNull);
    expect(Validators.confirm('Strong@123', 'Strong@123'), isNull);
    expect(Validators.confirm('mismatch', 'Strong@123'), isNotNull);
  });

  testWidgets('Screening, History, and Admin pages render illustrated backgrounds',
      (WidgetTester tester) async {
    Future<String?> noToken() async => null;

    await tester.pumpWidget(
      MaterialApp(
        home: ScanPage(baseUrl: 'http://localhost:8000', getToken: noToken),
      ),
    );
    await tester.pump();
    expect(find.byType(AppBackground), findsOneWidget);
    expect(find.text('Clinical Skin Screening'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: HistoryPage(baseUrl: 'http://localhost:8000', getToken: noToken),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppBackground), findsOneWidget);
    expect(find.text('My Screening Records'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminPage(
          baseUrl: 'http://localhost:8000',
          getToken: noToken,
          currentUsername: 'admin',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppBackground), findsOneWidget);
    expect(find.text('Admin Clinical Dashboard'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewerPage(
          baseUrl: 'http://localhost:8000',
          getToken: noToken,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppBackground), findsOneWidget);
    expect(find.text('Medical Reviewer Queue'), findsOneWidget);
  });

  testWidgets('SplashScreen displays branding before transitioning to portal',
      (WidgetTester tester) async {
    await tester.pumpWidget(const DermaScreenApp());
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('DERMASCREEN CLINICAL PORTAL · v1.0'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('DermaScreen Dermatology Portal'), findsOneWidget);
  });

  testWidgets('SmartImage renders fallback when placeholder asset is absent',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SmartImage(
            asset: 'assets/images/conditions/non_existent_placeholder.jpg',
            fallback: Text('Fallback Shown'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fallback Shown'), findsOneWidget);
  });

  test('AdminConditionItem parses JSON payload accurately', () {
    final item = AdminConditionItem.fromJson({
      'condition_id': 7,
      'code': 'tinea',
      'name': 'Tinea (Ringworm)',
      'category': 'Fungal',
      'description': 'Superficial fungal skin infection.',
      'common_signs': ['Ring-shaped rash', 'Itching'],
      'reference_source': 'DermNet NZ',
      'reference_url': 'https://dermnetnz.org/topics/tinea',
      'is_active': true,
    });
    expect(item.conditionId, 7);
    expect(item.code, 'tinea');
    expect(item.commonSigns, ['Ring-shaped rash', 'Itching']);
    expect(item.isActive, isTrue);
  });
}
