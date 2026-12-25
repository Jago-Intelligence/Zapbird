import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zapbird_runner/connection/preview_controller.dart';
import 'package:zapbird_runner/settings/runner_settings.dart';

import 'support/project_switch_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the settings', () {
    test(
      'start as nothing trusted and the button where it is by default',
      () async {
        final settings = RunnerSettings();
        await settings.load();
        expect(settings.trustedApps, isFalse);
        expect(settings.bolt, isNull);
        expect(settings.loaded, isTrue);
      },
    );

    test('Trusted Flutter apps is remembered for the next launch', () async {
      final first = RunnerSettings();
      await first.load();
      await first.setTrustedApps(true);
      final second = RunnerSettings();
      await second.load();
      expect(second.trustedApps, isTrue);
      await second.setTrustedApps(false);
      final third = RunnerSettings();
      await third.load();
      expect(third.trustedApps, isFalse);
    });

    test('where the button was put is remembered', () async {
      final first = RunnerSettings();
      await first.load();
      await first.setBolt(0.25, 0.6);
      final second = RunnerSettings();
      await second.load();
      expect(second.bolt!.x, 0.25);
      expect(second.bolt!.y, 0.6);
    });

    test('a place outside the screen is brought back to it', () async {
      final settings = RunnerSettings();
      await settings.setBolt(3, -2);
      expect(settings.bolt, (x: 1.0, y: 0.0));
    });

    test('only one of the two values is not enough for a place', () async {
      SharedPreferences.setMockInitialValues({'reload_button_x': 0.5});
      final settings = RunnerSettings();
      await settings.load();
      expect(settings.bolt, isNull);
    });
  });

  group('in the controller', () {
    test('the choice made in a run is there in the next one', () async {
      var controller = PreviewController(recentStore: ProjectHistoryStore());
      await controller.loadSettings();
      expect(controller.allowApplications, isFalse);
      controller.allowApplications = true;
      await Future<void>.delayed(Duration.zero);
      controller.dispose();
      controller = PreviewController(recentStore: ProjectHistoryStore());
      await controller.loadSettings();
      expect(controller.allowApplications, isTrue);
      controller.dispose();
    });

    test('turning it off is remembered too', () async {
      SharedPreferences.setMockInitialValues({'trusted_flutter_apps': true});
      var controller = PreviewController(recentStore: ProjectHistoryStore());
      await controller.loadSettings();
      expect(controller.allowApplications, isTrue);
      controller.allowApplications = false;
      await Future<void>.delayed(Duration.zero);
      controller.dispose();
      controller = PreviewController(recentStore: ProjectHistoryStore());
      await controller.loadSettings();
      expect(controller.allowApplications, isFalse);
      controller.dispose();
    });

    test('a controller listening is told when the setting changes', () async {
      final controller = PreviewController(recentStore: ProjectHistoryStore());
      var told = 0;
      controller.addListener(() => told++);
      controller.allowApplications = true;
      expect(told, 1);
      controller.dispose();
    });
  });
}
