import 'dart:math' as math;

import 'package:chihchi/domain/models/app_language.dart';
import 'package:chihchi/features/turbo_race/turbo_race_content.dart';
import 'package:chihchi/features/turbo_race/turbo_race_simulation.dart';
import 'package:chihchi/features/turbo_race/turbo_track.dart';
import 'package:chihchi/game/scenes/turbo_race_scene.dart';
import 'package:flutter_test/flutter_test.dart';

double _flat(V3 a, V3 b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.z - b.z, 2));

void main() {
  for (final race in TurboRaceCatalog.races) {
    test('race ${race.number}: no scenery stands on the road or its barrier', () {
      final simulation = TurboRaceSimulation(race);
      final scene = TurboRaceScene(race, simulation, AppLanguage.english);
      final road = simulation.track.samples(1);
      // The barrier is 2.6 m outside the road's edge.
      const barrier = TurboTrack.halfWidth + 2.6;
      for (final (centre, reach, top) in scene.sceneryFootprints) {
        for (final p in road) {
          if (p.y >= top) continue; // a bridge high above
          expect(_flat(p, centre) - reach, greaterThanOrEqualTo(barrier),
              reason: 'scenery at (${centre.x.round()}, ${centre.z.round()}) reaches the road');
        }
      }
      for (final (centre, height) in scene.pillarFootprints) {
        for (final p in road) {
          if (p.y >= height - 3) continue; // the road the pillar holds up
          expect(_flat(p, centre), greaterThanOrEqualTo(TurboTrack.halfWidth + 1.5),
              reason: 'pillar at (${centre.x.round()}, ${centre.z.round()}) stands in the road');
        }
      }
    });
  }
}
