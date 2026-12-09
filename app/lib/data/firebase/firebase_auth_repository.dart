import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../models/app_user.dart';
import '../auth_repository.dart';
import 'firebase_errors.dart';
import 'firestore_mappers.dart';

/// Firebase Authentication (email + password) + the `users/{uid}` profile.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, FirebaseFirestore? db})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// While true, a signed-in user without a profile document is expected
  /// (the document is being created).
  bool _registering = false;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection(Col.users);

  /// Profile writes wait at most this long for the server. If the phone is
  /// offline the write stays queued by Firestore and is sent later; the
  /// screen already shows the new values.
  static const _ackTimeout = Duration(seconds: 12);

  @override
  Stream<AppUser?> userChanges() {
    StreamSubscription<User?>? authSub;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? docSub;
    late final StreamController<AppUser?> out;

    out = StreamController<AppUser?>(
      onListen: () {
        authSub = _auth.authStateChanges().listen((user) {
          // Switch to the new user's document (cancel the previous one).
          docSub?.cancel();
          if (user == null) {
            out.add(null);
            return;
          }
          docSub = _users.doc(user.uid).snapshots().listen((snap) {
            if (snap.exists) {
              out.add(UserMapper.fromDoc(snap));
            } else if (!_registering && !snap.metadata.isFromCache) {
              // Account without profile (registration interrupted):
              // sign out so the user can register again cleanly.
              _auth.signOut();
            }
          }, onError: (Object e) => out.addError(mapFirebaseError(e)));
        }, onError: (Object e) => out.addError(mapFirebaseError(e)));
      },
      onCancel: () async {
        await docSub?.cancel();
        await authSub?.cancel();
      },
    );
    return out.stream;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } catch (e) {
      throw mapFirebaseError(e);
    }
  }

  @override
  Future<void> register({
    required String email,
    required String password,
    required UserRole role,
    String firstName = '',
    String lastName = '',
    String phoneNumber = '',
  }) async {
    _registering = true;
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final fbUser = cred.user!;
      final now = DateTime.now();
      final profile = AppUser(
        uid: fbUser.uid,
        role: role,
        email: fbUser.email ?? email.trim().toLowerCase(),
        firstName: firstName,
        lastName: lastName,
        phoneNumber: phoneNumber,
        createdAt: now,
        updatedAt: now,
      );
      try {
        await _users.doc(fbUser.uid).set(UserMapper.forCreate(profile));
      } catch (e) {
        // Never leave an account without its profile.
        await fbUser.delete();
        rethrow;
      }
    } catch (e) {
      throw mapFirebaseError(e);
    } finally {
      _registering = false;
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> saveProfile(AppUser user) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid != user.uid) {
      throw const AuthFailure('لازمك تدخل للحساب');
    }

    try {
      final before = UserMapper.fromDoc(await _users.doc(uid).get());
      final productsChanged =
          before.selectedProducts.join('|') != user.selectedProducts.join('|');
      final batch = _db.batch();
      batch.update(
        _users.doc(uid),
        UserMapper.forUpdate(user, productsChanged: productsChanged),
      );

      // Linking a cart: claim the new one and release the old one in the same
      // atomic write (the security rules check both sides).
      final newCart = user.cartId;
      if (user.isFarmer && newCart != null && newCart != before.cartId) {
        final oldCart = before.cartId;
        if (oldCart != null) {
          batch.update(_db.collection(Col.carts).doc(oldCart), {
            'ownerId': null,
            'linkedAt': FieldValue.serverTimestamp(),
          });
        }
        batch.update(_db.collection(Col.carts).doc(newCart), {
          'ownerId': uid,
          'linkedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit().timeout(_ackTimeout);
    } on TimeoutException {
      // Queued offline; Firestore sends it when the connection returns.
    } catch (e) {
      throw mapFirebaseError(e);
    }
  }

  @override
  Future<void> verifyCartAvailable(String cartId) async {
    final DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await _db
          .collection(Col.carts)
          .doc(cartId)
          .get(const GetOptions(source: Source.server));
    } catch (e) {
      throw mapFirebaseError(e);
    }
    if (!snap.exists) {
      throw const AuthFailure('رقم الشاريو هذا موش مسجّل. ثبّتي في الرقم.');
    }
    final owner = snap.data()?['ownerId'];
    if (owner != null && owner != _auth.currentUser?.uid) {
      throw const AuthFailure('الشاريو هذا مربوط بفلاحة أخرى.');
    }
  }

  @override
  Future<Duration?> measureServerClockOffset() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    try {
      final ref = _users.doc(uid);
      final sentAt = DateTime.now();
      await ref
          .update({'lastSeenAt': FieldValue.serverTimestamp()})
          .timeout(_ackTimeout);
      final snap = await ref.get(const GetOptions(source: Source.server));
      final receivedAt = DateTime.now();
      final server = snap.data()?['lastSeenAt'];
      if (server is! Timestamp) return null;
      // The server stamped the write roughly halfway through the round trip.
      final localMid = sentAt.add(receivedAt.difference(sentAt) ~/ 2);
      return server.toDate().difference(localMid);
    } catch (_) {
      return null; // offline: keep the phone clock for now
    }
  }
}
