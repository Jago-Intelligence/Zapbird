import 'dart:convert';
import 'package:flutter/widgets.dart';

/// What makes the App Store app different from the open-source runner, read
/// when the app starts. The open-source runner has none of it: no privacy,
/// terms or support addresses. The store build adds a file with them to the
/// app, so the Dart code is the same in both.
@immutable
class Branding {
  const Branding({this.privacy, this.terms, this.support});

  /// The open-source runner: no addresses of its own.
  static const openSource = Branding();

  /// Where the file goes in the app, and what a build that has none gets.
  static const asset = 'assets/brand/branding.json';

  final Uri? privacy;
  final Uri? terms;
  final Uri? support;

  bool get hasLinks => privacy != null || terms != null || support != null;

  /// `{"links": {"privacy": "https://…", "terms": "…", "support": "…"}}`. An
  /// address that is not a web address is left out.
  static Branding parse(Object? json) {
    final links = json is Map ? json['links'] : null;
    if (links is! Map) return openSource;
    Uri? address(String key) {
      final value = links[key];
      final uri = value is String ? Uri.tryParse(value.trim()) : null;
      return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
          ? uri
          : null;
    }

    return Branding(
      privacy: address('privacy'),
      terms: address('terms'),
      support: address('support'),
    );
  }

  /// Reads the file from the app. Without one, or with one that is broken, the
  /// app is the open-source one.
  static Future<Branding> load(AssetBundle bundle) async {
    try {
      return parse(jsonDecode(await bundle.loadString(asset)));
    } on Object {
      return openSource;
    }
  }

  static Branding of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BrandingScope>()?.branding ??
      openSource;
}

/// Gives the pages below it the app's [Branding].
class BrandingScope extends InheritedWidget {
  const BrandingScope({
    super.key,
    required this.branding,
    required super.child,
  });

  final Branding branding;

  @override
  bool updateShouldNotify(BrandingScope old) => old.branding != branding;
}
