import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/app_user.dart';
import '../../domain/failures/failure.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/supabase_auth_source.dart';
import '../mappers/user_mapper.dart';

class AuthRepositoryImpl implements AuthRepository {
  const AuthRepositoryImpl(this._source);

  final SupabaseAuthSource _source;

  @override
  AppUser? get currentUser => UserMapper.toEntity(_source.currentUser);

  @override
  Stream<AppUser?> watchUser() {
    return _source.userChanges.map(UserMapper.toEntity);
  }

  @override
  Future<AppUser?> signIn(String email, String password) async {
    final user = await _guard(() => _source.signIn(email, password));
    return UserMapper.toEntity(user);
  }

  @override
  Future<AppUser?> signUp(String email, String password) async {
    final user = await _guard(() => _source.signUp(email, password));
    return UserMapper.toEntity(user);
  }

  @override
  Future<void> signOut() => _guard(_source.signOut);

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthException catch (error) {
      throw Failure(error.message);
    } on SocketException {
      throw const Failure('No internet connection.');
    }
  }
}
