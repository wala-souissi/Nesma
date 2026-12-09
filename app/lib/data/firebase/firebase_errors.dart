import 'package:firebase_auth/firebase_auth.dart';

import '../auth_repository.dart';

/// Turns Firebase errors into messages the user can understand.
AuthFailure mapFirebaseError(Object error) {
  if (error is AuthFailure) return error;
  if (error is FirebaseAuthException) {
    return AuthFailure(switch (error.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' ||
      'invalid-email' => 'الإيميل ولا كلمة السر موش صحاح',
      'email-already-in-use' => 'فما حساب بالإيميل هذا',
      'weak-password' => 'كلمة السر ضعيفة برشا',
      'user-disabled' => 'الحساب هذا موقوف',
      'too-many-requests' => 'برشا محاولات. استنّى شوية وعاود',
      'network-request-failed' => 'ما فماش إنترنت. ثبّت في الكونكسيون وعاود',
      'operation-not-allowed' => 'الدخول بالإيميل موش مفعّل في Firebase (Authentication ← Sign-in method)',
      _ => 'صار مشكل في الدخول (${error.code})',
    });
  }
  if (error is FirebaseException) {
    return AuthFailure(switch (error.code) {
      'unavailable' => 'ما فماش إنترنت. ثبّت في الكونكسيون وعاود',
      'permission-denied' => 'ما عندكش الحق تعمل هذا',
      'not-found' => 'المعلومة هاذي ما لقيناهاش',
      _ => 'صار مشكل في قاعدة البيانات (${error.code})',
    });
  }
  return const AuthFailure('صار مشكل، عاود جرّب');
}
