import '../core/geometry.dart';

enum CylinderStatus { stored, released }

class Cylinder {
  final String id; // e.g. G.C-1841-54
  final String stackId;
  final int row;
  final int col;
  final Box box; // in stack photo pixels
  final CylinderStatus status;
  final double confidence; // 1.0 = typed/edited by a person
  final DateTime? releasedAt;

  const Cylinder({
    required this.id,
    required this.stackId,
    required this.row,
    required this.col,
    required this.box,
    this.status = CylinderStatus.stored,
    this.confidence = 1.0,
    this.releasedAt,
  });

  Cylinder copyWith({
    String? stackId,
    int? row,
    int? col,
    CylinderStatus? status,
    DateTime? releasedAt,
  }) => Cylinder(
    id: id,
    stackId: stackId ?? this.stackId,
    row: row ?? this.row,
    col: col ?? this.col,
    box: box,
    status: status ?? this.status,
    confidence: confidence,
    releasedAt: releasedAt ?? this.releasedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'stackId': stackId,
    'row': row,
    'col': col,
    'box': box.toJson(),
    'status': status.name,
    'confidence': confidence,
    if (releasedAt != null) 'releasedAt': releasedAt!.toIso8601String(),
  };

  factory Cylinder.fromJson(Map<String, dynamic> j) => Cylinder(
    id: j['id'] as String,
    stackId: j['stackId'] as String,
    row: j['row'] as int,
    col: j['col'] as int,
    box: Box.fromJson(Map<String, dynamic>.from(j['box'] as Map)),
    status: CylinderStatus.values.byName(j['status'] as String? ?? 'stored'),
    confidence: (j['confidence'] as num?)?.toDouble() ?? 1.0,
    releasedAt: j['releasedAt'] == null
        ? null
        : DateTime.parse(j['releasedAt'] as String),
  );
}

/// Godown used when none is given (and for records saved before godowns).
const String defaultGodown = 'Godown 1';

/// One scan (photo) of a stack in one godown slot. Every scan is kept as
/// history; the newest scan of a slot defines what is in that slot now.
class CylinderStack {
  final String id;
  final String godown;
  final String slotName;
  final String photoPath; // file inside app storage
  final int imageWidth;
  final int imageHeight;
  final DateTime createdAt;
  final List<Cylinder> cylinders;

  const CylinderStack({
    required this.id,
    this.godown = defaultGodown,
    required this.slotName,
    required this.photoPath,
    required this.imageWidth,
    required this.imageHeight,
    required this.createdAt,
    required this.cylinders,
  });

  CylinderStack copyWith({String? photoPath, List<Cylinder>? cylinders}) =>
      CylinderStack(
        id: id,
        godown: godown,
        slotName: slotName,
        photoPath: photoPath ?? this.photoPath,
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        createdAt: createdAt,
        cylinders: cylinders ?? this.cylinders,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'godown': godown,
    'slotName': slotName,
    'photoPath': photoPath,
    'imageWidth': imageWidth,
    'imageHeight': imageHeight,
    'createdAt': createdAt.toIso8601String(),
    'cylinders': cylinders.map((c) => c.toJson()).toList(),
  };

  factory CylinderStack.fromJson(Map<String, dynamic> j) => CylinderStack(
    id: j['id'] as String,
    // Records saved before godowns existed belong to "Godown 1".
    godown: (j['godown'] as String?)?.trim().isNotEmpty == true
        ? (j['godown'] as String).trim()
        : defaultGodown,
    slotName: j['slotName'] as String,
    photoPath: j['photoPath'] as String? ?? '',
    imageWidth: j['imageWidth'] as int? ?? 0,
    imageHeight: j['imageHeight'] as int? ?? 0,
    createdAt: DateTime.parse(j['createdAt'] as String),
    cylinders: (j['cylinders'] as List? ?? [])
        .map((c) => Cylinder.fromJson(Map<String, dynamic>.from(c as Map)))
        .toList(),
  );
}

enum OrderStatus { open, verified }

class ReleaseOrder {
  final String id;
  final String name; // e.g. "Chennai"
  final List<String> cylinderIds;
  final OrderStatus status;
  final DateTime createdAt;
  final DateTime? verifiedAt;

  const ReleaseOrder({
    required this.id,
    required this.name,
    required this.cylinderIds,
    this.status = OrderStatus.open,
    required this.createdAt,
    this.verifiedAt,
  });

  ReleaseOrder copyWith({OrderStatus? status, DateTime? verifiedAt}) =>
      ReleaseOrder(
        id: id,
        name: name,
        cylinderIds: cylinderIds,
        status: status ?? this.status,
        createdAt: createdAt,
        verifiedAt: verifiedAt ?? this.verifiedAt,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'cylinderIds': cylinderIds,
    'status': status.name,
    'createdAt': createdAt.toIso8601String(),
    if (verifiedAt != null) 'verifiedAt': verifiedAt!.toIso8601String(),
  };

  factory ReleaseOrder.fromJson(Map<String, dynamic> j) => ReleaseOrder(
    id: j['id'] as String,
    name: j['name'] as String,
    cylinderIds: List<String>.from(j['cylinderIds'] as List),
    status: OrderStatus.values.byName(j['status'] as String? ?? 'open'),
    createdAt: DateTime.parse(j['createdAt'] as String),
    verifiedAt: j['verifiedAt'] == null
        ? null
        : DateTime.parse(j['verifiedAt'] as String),
  );
}

/// A cylinder together with the stack it is in (for search results).
class CylinderLocation {
  final Cylinder cylinder;
  final CylinderStack stack;
  const CylinderLocation(this.cylinder, this.stack);
}
