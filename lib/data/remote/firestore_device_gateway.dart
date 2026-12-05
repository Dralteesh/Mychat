import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/device_registration.dart';
import '../../domain/repositories/device_gateway.dart';
import 'firestore_paths.dart';

class FirestoreDeviceGateway implements DeviceGateway {
  FirestoreDeviceGateway([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _doc(String uid, String id) =>
      _db.collection(FirestorePaths.userDevices(uid)).doc(id);

  @override
  Future<void> upsert(String uid, DeviceRegistration device) {
    return _doc(uid, device.id).set(
      {
        'fcmToken': device.token,
        'platform': device.platform,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> delete(String uid, String deviceId) => _doc(uid, deviceId).delete();
}
