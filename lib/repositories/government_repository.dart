import 'package:cloud_firestore/cloud_firestore.dart';
class GovernmentRepository {
  final _firestore = FirebaseFirestore.instance;
  Future<void> bookAppointment(String uid, String oid, DateTime d) async {
    await _firestore.collection('office_appointments').add({'userId': uid, 'officeId': oid, 'date': d});
  }
}