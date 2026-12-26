import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/home/presentation/screens/home_screen.dart';
import 'package:honkless/features/monitoring/data/local_noise_session_repository.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:permission_handler/permission_handler.dart';

class _FakePermissionService extends PermissionService {
  const _FakePermissionService(this.result);

  final PermissionSnapshot result;

  @override
  Future<PermissionSnapshot> snapshot() async => result;
}

Widget _pumpHome({
  required LocalNoiseSessionRepository repository,
  PermissionService? permissions,
  void Function(HomeDestination)? onNavigate,
}) =>
    HomeScreen(
      onNavigate: onNavigate ?? (_) {},
      sessionRepository: repository,
      permissionService: permissions ?? const PermissionService(),
    );

void main() {
  testWidgets('shows clearly labelled demo content and full navigation when empty',
      (tester) async {
    final repository = LocalNoiseSessionRepository(InMemoryLocalDatabase());
    await tester.pumpWidget(MaterialApp(home: _pumpHome(repository: repository)));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to HonkLess'), findsOneWidget);
    for (final label in [
      'Measure noise',
      'Noise map',
      'No-honking zones',
      'Rewards',
      'History',
      'Settings & privacy',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Microphone'), findsOneWidget);
    expect(find.text('Location'), findsOneWidget);
    expect(find.text(AppStrings.demoNotice), findsWidgets);
    expect(find.bySemanticsLabel(contains('demo content')), findsWidgets);
    expect(find.bySemanticsLabel(contains('Demo')), findsWidgets);
    expect(find.text('62.4 dB rel.'), findsOneWidget);
  });

  testWidgets('displays real permission statuses from the permission boundary',
      (tester) async {
    final repository = LocalNoiseSessionRepository(InMemoryLocalDatabase());
    await tester.pumpWidget(
      MaterialApp(
        home: _pumpHome(
          repository: repository,
          permissions: const _FakePermissionService(
            PermissionSnapshot(
              microphone: PermissionStatus.granted,
              location: PermissionStatus.denied,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Status: Granted'), findsOneWidget);
    expect(find.bySemanticsLabel('Status: Not granted'), findsOneWidget);
    expect(
      find.textContaining('Optional coarse area — enable in Measure noise'),
      findsOneWidget,
    );
  });

  testWidgets('shows the latest real session without demo labelling',
      (tester) async {
    final repository = LocalNoiseSessionRepository(InMemoryLocalDatabase());
    await repository.saveSession(
      NoiseSession(
        id: 'real-1',
        startedAt: DateTime(2026, 12, 23, 10),
        endedAt: DateTime(2026, 12, 23, 10, 12),
        averageDb: 68.5,
        peakDb: 88.2,
        hornCount: 2,
        sampleCount: 720,
        areaCellId: '28.61_77.21',
      ),
    );

    await tester.pumpWidget(MaterialApp(home: _pumpHome(repository: repository)));
    await tester.pumpAndSettle();

    expect(find.text('68.5 dB rel.'), findsOneWidget);
    expect(find.text('88.2 dB rel.'), findsOneWidget);
    expect(find.text(AppStrings.demoNotice), findsNothing);
    expect(find.bySemanticsLabel(contains('demo content')), findsNothing);
    expect(find.textContaining('Cell 28.61_77.21'), findsOneWidget);
  });

  testWidgets('navigates to the requested destination', (tester) async {
    final repository = LocalNoiseSessionRepository(InMemoryLocalDatabase());
    HomeDestination? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: _pumpHome(
          repository: repository,
          onNavigate: (destination) => selected = destination,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('History'));
    expect(selected, HomeDestination.history);

    await tester.ensureVisible(find.text('Aggregated insights'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aggregated insights'));
    expect(selected, HomeDestination.aggregatedInsights);
  });
}
