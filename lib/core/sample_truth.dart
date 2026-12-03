import 'id_parser.dart';

/// Ground truth for the photos in test_photos/ (read by eye).
class SampleTruth {
  final String asset;
  final List<String> sure;
  final List<String> uncertain; // approximate reading by eye
  const SampleTruth(this.asset, this.sure, this.uncertain);

  List<String> get all => [...sure, ...uncertain];
}

const sampleTruths = [
  SampleTruth('test_photos/sample2_rows.jpg', [
    'G.C-1841-54',
    'G.C-1855-20',
    'G.C-1859-92',
  ], [
    'G.C-1841-81',
    'G.C-1822-40',
    'G.C-1838-02',
  ]),
  // Far overhead shot: IDs not readable by eye; expected 0.
  SampleTruth('test_photos/sample1_overhead.jpg', [], []),
];

class SampleScore {
  final List<String> foundSure;
  final List<String> foundUncertain;
  final List<String> nearMisses; // found ID 1 char off a truth ID
  final List<String> falsePositives;
  const SampleScore(
      this.foundSure, this.foundUncertain, this.nearMisses, this.falsePositives);
}

SampleScore scoreSample(SampleTruth t, List<String> found) {
  final keys = {for (final f in found) IdParser.compact(f): f};
  final fs = [for (final s in t.sure) if (keys.containsKey(IdParser.compact(s))) s];
  final fu = [
    for (final s in t.uncertain)
      if (keys.containsKey(IdParser.compact(s))) s
  ];
  final truthKeys = t.all.map(IdParser.compact).toSet();
  final near = <String>[];
  final fp = <String>[];
  for (final e in keys.entries) {
    if (truthKeys.contains(e.key)) continue;
    final close =
        truthKeys.any((k) => IdParser.editDistance(k, e.key) == 1);
    (close ? near : fp).add(e.value);
  }
  return SampleScore(fs, fu, near, fp);
}
