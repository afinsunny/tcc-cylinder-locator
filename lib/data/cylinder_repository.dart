import '../models/models.dart';

/// The ONLY way the app reads or writes data.
///
/// Today: [JsonCylinderRepository] (one JSON file on the phone).
/// Later: an `ApiCylinderRepository` calling a .NET Web API can implement
/// this same interface without touching the screens.
abstract class CylinderRepository {
  Future<List<CylinderStack>> getStacks();

  /// Saves a stack. If [sourcePhotoPath] is given the photo is copied into
  /// app storage. A new scan of the same slot name replaces the old stack,
  /// and any cylinder ID found here is removed from other stacks (it moved).
  Future<CylinderStack> saveStack(CylinderStack stack,
      {String? sourcePhotoPath});

  Future<void> deleteStack(String stackId);

  /// Finds a cylinder by exact normalised ID.
  Future<CylinderLocation?> findCylinder(String id);

  Future<List<ReleaseOrder>> getOrders();
  Future<ReleaseOrder> saveOrder(ReleaseOrder order);
  Future<void> deleteOrder(String orderId);

  /// Marks the order verified and its cylinders released.
  Future<void> completeOrder(String orderId);

  Future<String> exportJson();
  Future<void> importJson(String json);
  Future<void> clearAll();
}
