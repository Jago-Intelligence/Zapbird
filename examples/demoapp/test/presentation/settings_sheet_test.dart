import 'package:demoapp/application/usecases/save_appearance.dart';
import 'package:demoapp/application/usecases/sign_in.dart';
import 'package:demoapp/application/usecases/sign_out.dart';
import 'package:demoapp/application/usecases/sign_up.dart';
import 'package:demoapp/application/usecases/watch_session.dart';
import 'package:demoapp/domain/entities/appearance.dart';
import 'package:demoapp/core/theme/palette.dart';
import 'package:demoapp/presentation/state/appearance_controller.dart';
import 'package:demoapp/presentation/state/auth_controller.dart';
import 'package:demoapp/presentation/widgets/settings_sheet.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('root popup keeps project controllers across navigator scopes', (
    tester,
  ) async {
    final repository = FakeAuthRepository()..signedIn = testUser;
    final appearance = AppearanceController(
      initial: Appearance.light,
      save: SaveAppearance(FakeAppearanceRepository()),
    );
    final auth = AuthController(
      signIn: SignIn(repository),
      signUp: SignUp(repository),
      signOut: SignOut(repository),
      watchSession: WatchSession(repository),
    );
    await tester.pumpWidget(
      CupertinoApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: appearance),
            ChangeNotifierProvider.value(value: auth),
          ],
          child: CupertinoApp(
            home: Builder(
              builder: (context) => CupertinoButton(
                onPressed: () => showSettingsSheet(context, testUser.email),
                child: const Text('Account'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Dark mode'), findsOneWidget);
    final labelContext = tester.element(find.text('Dark mode'));
    expect(
      DefaultTextStyle.of(labelContext).style.decoration,
      TextDecoration.none,
    );
    expect(DefaultTextStyle.of(labelContext).style.color, Palette.light.ink);
    final signOutButton = find.ancestor(
      of: find.text('Sign out'),
      matching: find.byType(CupertinoButton),
    );
    expect(
      tester.widget<CupertinoButton>(signOutButton).color,
      Palette.light.danger,
    );
    await tester.tap(find.byType(CupertinoSwitch));
    await tester.pumpAndSettle();
    expect(appearance.isDark, isTrue);
    expect(
      DefaultTextStyle.of(tester.element(find.text('Dark mode'))).style.color,
      Palette.dark.ink,
    );
    expect(
      tester.widget<CupertinoButton>(signOutButton).color,
      Palette.dark.danger,
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(repository.signedIn, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    auth.dispose();
    appearance.dispose();
    await repository.changes.close();
  });
}
