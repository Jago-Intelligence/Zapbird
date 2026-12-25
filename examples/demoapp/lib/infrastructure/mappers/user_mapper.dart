import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/app_user.dart';

abstract final class UserMapper {
  static AppUser? toEntity(User? user) {
    if (user == null) return null;
    return AppUser(id: user.id, email: user.email ?? '');
  }
}
