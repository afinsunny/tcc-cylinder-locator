import '../models/models.dart';

/// The ONLY way the app reads or writes data.
///
/// Today: [JsonCylinderRepository] (one JSON file on the phone).
/// Later: an `ApiCylinderRepository` calling a .NET Web API can implement
/// this same interface without touching the screens.
abstract class CylinderRepository {
  /// ALL scans (history), any order.
  Future<List<CylinderStack>> getStacks();

  /// Saves a scan. If [sourcePhotoPath] is given the photo is copied into
  /// app storage. Earlier scans are kept as history: the newest scan of a
  /// slot (godown + slot) defines what is in that slot now, and a cylinder's
  /// current place is the newest such scan containing it.
  Future<CylinderStack> saveStack(
    CylinderStack stack, {
    String? sourcePhotoPath,
  });

  /// Deletes one scan (and its photo).
  Future<void> deleteStack(String stackId);

  /// Finds a cylinder's CURRENT place by normalised ID.
  Future<CylinderLocation?> findCylinder(String id);

  /// Current place of every cylinder (compact ID -> location).
  Future<Map<String, CylinderLocation>> getCurrentLocations();

  Future<List<ReleaseOrder>> getOrders();
  Future<ReleaseOrder> saveOrder(ReleaseOrder order);
  Future<void> deleteOrder(String orderId);

  /// Marks the order verified and its cylinders released.
  Future<void> completeOrder(String orderId);

  Future<String> exportJson();
  Future<void> importJson(String json);
  Future<void> clearAll();
}
