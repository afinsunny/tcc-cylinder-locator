import '../models/models.dart';
import 'detection.dart';
import 'id_parser.dart';

/// Pure-Dart rules over the scan history (no Flutter, unit tested).
///
/// Every scan is kept. The NEWEST scan of a slot (godown + slot name) says
/// what is in that slot now. A cylinder's current place is the newest of
/// those "latest" scans that contains its ID (it may have moved).

/// Key that identifies a slot: godown + slot, case/space-insensitive.
String slotKey(String godown, String slotName) =>
    '${godown.trim().toLowerCase()}|${slotName.trim().toLowerCase()}';

String stackSlotKey(CylinderStack s) => slotKey(s.godown, s.slotName);

/// Newest first; on equal time the later-saved one wins (stable by id).
int _newestFirst(CylinderStack a, CylinderStack b) =>
    b.createdAt.compareTo(a.createdAt);

/// The newest scan of every slot.
List<CylinderStack> latestScans(Iterable<CylinderStack> scans) {
  final latest = <String, CylinderStack>{};
  for (final s in scans) {
    final k = stackSlotKey(s);
    final cur = latest[k];
    if (cur == null || !s.createdAt.isBefore(cur.createdAt)) latest[k] = s;
  }
  return latest.values.toList()..sort(_newestFirst);
}

/// Where every cylinder is now: compact ID -> location.
Map<String, CylinderLocation> currentLocations(Iterable<CylinderStack> scans) {
  final out = <String, CylinderLocation>{};
  // latestScans is newest first, so the first one seen wins.
  for (final s in latestScans(scans)) {
    for (final c in s.cylinders) {
      out.putIfAbsent(IdParser.compact(c.id), () => CylinderLocation(c, s));
    }
  }
  return out;
}

/// Godown names already used (sorted), always including [defaultGodown].
List<String> knownGodowns(Iterable<CylinderStack> scans) {
  final byKey = <String, String>{defaultGodown.toLowerCase(): defaultGodown};
  for (final s in scans) {
    byKey.putIfAbsent(s.godown.trim().toLowerCase(), () => s.godown.trim());
  }
  return byKey.values.toList()..sort(_naturalCompare);
}

/// Slot names already used in [godown] (sorted).
List<String> knownSlots(Iterable<CylinderStack> scans, String godown) {
  final g = godown.trim().toLowerCase();
  final byKey = <String, String>{};
  for (final s in scans) {
    if (s.godown.trim().toLowerCase() != g) continue;
    byKey.putIfAbsent(s.slotName.trim().toLowerCase(), () => s.slotName.trim());
  }
  return byKey.values.toList()..sort(_naturalCompare);
}

/// "Godown 2" before "Godown 10".
int _naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final pa = re.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
  final pb = re.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]), nb = int.tryParse(pb[i]);
    final c = (na != null && nb != null)
        ? na.compareTo(nb)
        : pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

// ---------------------------------------------------------------- Records

class SlotGroup {
  final String godown;
  final String slotName;

  /// All scans of this slot, newest first. `scans.first` is the current one.
  final List<CylinderStack> scans;
  SlotGroup(this.godown, this.slotName, this.scans);
  CylinderStack get latest => scans.first;
}

class GodownGroup {
  final String name;
  final List<SlotGroup> slots;

  /// Cylinders whose current place is in this godown.
  final int cylindersNow;
  final int releasedNow;
  GodownGroup(this.name, this.slots, this.cylindersNow, this.releasedNow);
  int get scanCount => slots.fold(0, (n, s) => n + s.scans.length);
}

/// Godown -> slot -> scans, for the Records screen.
List<GodownGroup> groupByGodown(Iterable<CylinderStack> scans) {
  final all = scans.toList();
  final now = currentLocations(all);
  final godowns = <String, Map<String, List<CylinderStack>>>{};
  final names = <String, String>{};
  for (final s in all) {
    final g = s.godown.trim().toLowerCase();
    names.putIfAbsent(g, () => s.godown.trim());
    godowns
        .putIfAbsent(g, () => {})
        .putIfAbsent(s.slotName.trim().toLowerCase(), () => [])
        .add(s);
  }
  final out = <GodownGroup>[];
  for (final g in godowns.entries) {
    final slots = [
      for (final e in g.value.entries)
        SlotGroup(
          names[g.key]!,
          e.value.first.slotName.trim(),
          [...e.value]..sort(_newestFirst),
        ),
    ]..sort((a, b) => _naturalCompare(a.slotName, b.slotName));
    final here = now.values
        .where((l) => l.stack.godown.trim().toLowerCase() == g.key)
        .toList();
    out.add(
      GodownGroup(
        names[g.key]!,
        slots,
        here.length,
        here.where((l) => l.cylinder.status == CylinderStatus.released).length,
      ),
    );
  }
  return out..sort((a, b) => _naturalCompare(a.name, b.name));
}

// ---------------------------------------------------------------- Find

/// Search key that ignores case, dots, dashes and spaces.
String searchKey(String s) => IdParser.compact(s);

/// Typeahead: every location whose ID contains [query] anywhere
/// (normalised with [searchKey]). IDs that START with the query come first
/// (with or without the `GC` prefix), then the rest; each group sorted by ID.
List<CylinderLocation> suggestIds(
  String query,
  Iterable<CylinderLocation> locations, {
  int limit = 50,
}) {
  final q = searchKey(query);
  if (q.isEmpty) return [];
  final starts = <CylinderLocation>[], contains = <CylinderLocation>[];
  for (final l in locations) {
    final k = searchKey(l.cylinder.id);
    final digits = k.startsWith('GC') ? k.substring(2) : k;
    if (k.startsWith(q) || digits.startsWith(q)) {
      starts.add(l);
    } else if (k.contains(q)) {
      contains.add(l);
    }
  }
  int byId(CylinderLocation a, CylinderLocation b) =>
      a.cylinder.id.compareTo(b.cylinder.id);
  return [...starts..sort(byId), ...contains..sort(byId)].take(limit).toList();
}

// ---------------------------------------------------------------- Scan

enum DuplicateKind {
  /// The same ID was read twice (or more) in this photo.
  inThisPhoto,

  /// The ID is already saved in a different slot.
  savedElsewhere,
}

class DuplicateInfo {
  final int index; // index in the detections list
  final String id;
  final DuplicateKind kind;

  /// [inThisPhoto]: index of the first read of the same ID.
  final int? firstIndex;

  /// [savedElsewhere]: where it is saved now.
  final CylinderLocation? savedAt;
  const DuplicateInfo(
    this.index,
    this.id,
    this.kind, {
    this.firstIndex,
    this.savedAt,
  });
}

/// Finds duplicates in a new scan of [godown]/[slotName].
///
/// - The 2nd, 3rd... read of the same ID in the photo -> [inThisPhoto].
/// - An ID whose current place is a DIFFERENT slot -> [savedElsewhere]
///   (only the first read in the photo is reported this way).
/// Re-scanning the same slot is not a duplicate.
Map<int, DuplicateInfo> findDuplicates(
  List<Detection> detections,
  Map<String, CylinderLocation> current,
  String godown,
  String slotName,
) {
  final here = slotKey(godown, slotName);
  final first = <String, int>{};
  final out = <int, DuplicateInfo>{};
  for (var i = 0; i < detections.length; i++) {
    final id = detections[i].id;
    final k = IdParser.compact(id);
    final seen = first[k];
    if (seen != null) {
      out[i] = DuplicateInfo(
        i,
        id,
        DuplicateKind.inThisPhoto,
        firstIndex: seen,
      );
      continue;
    }
    first[k] = i;
    final loc = current[k];
    if (loc != null && stackSlotKey(loc.stack) != here) {
      out[i] = DuplicateInfo(i, id, DuplicateKind.savedElsewhere, savedAt: loc);
    }
  }
  return out;
}

/// Indexes of the detections to save: duplicates in the photo are always
/// skipped; IDs saved elsewhere are skipped unless their compact ID is in
/// [moveHere] (the user chose to move them to this slot).
List<int> indexesToSave(
  int count,
  Map<int, DuplicateInfo> duplicates,
  Set<String> moveHere,
) {
  return [
    for (var i = 0; i < count; i++)
      if (duplicates[i] == null ||
          (duplicates[i]!.kind == DuplicateKind.savedElsewhere &&
              moveHere.contains(IdParser.compact(duplicates[i]!.id))))
        i,
  ];
}
