# Sakura Blossom Line

Part of the environments engine: [`docs/environments.md`](../../environments.md) has the design and says where each part is.

`app/environments/sakura_line.env.json` (Trains), tested by `app/tests/test_room_sakura_line.gd`. The fifth of the
journeys that never were (`docs/fantasy-journeys-ideas.md`): a spring train up a river valley, the hillsides in pink
and white blossom, petals on the air. The track, the seven tunnels, the bridges and the stations are the Conwy Valley
line's (route `conwy`); the spring, the trees, the lanterns, the night beyond the long tunnel and the names are this
room's own (the profile `sakura`). The shared pieces are described in
[`docs/environments/hillroad.md`](../hillroad.md), "Journeys that never were".

## The parts

- **The line** (`hillroad`, id `motorway`): route `conwy`, `profile` `sakura`. The carriages, the stops, the services
  and the pace are the Conwy Valley room's. Always clear.
- **The trees and plants:** sixteen cards. Cherry trees in pink, in white and weeping; maples in new leaf; bamboo;
  cloud-pruned pines; azaleas, irises, dwarf bamboo grass, drifts of fallen petals, mossy boulders.
- **By the line** (the profile's `specimens`): stone lanterns and red timber gates.
- **On the water** (`specimens`, standing `"water"`): rafts of paper lanterns afloat on the river, the lake and the
  estuary, 16 to 120 m from the line.
- **The petals** (`weather`, `falls: petals`): a drift, not weather. 22 % in the film, full on a pause (the cues
  `petals_fall` and `petals_ease`). More petals near the line are the profile's `motes`.
- **The curtain** (the profile's `stages`): the long tunnel at the line's top (the seventh, 3.5 km) is the one
  curtain. Beyond it the telling's second form begins, changed in the tunnel's dark. Once changed it stays: the
  whole way back down the valley, and every later leg.
- **The light in the cabin** (`light`, bound to `journey.light` and `journey.light_level`): rose from the dusk, warm
  at stations; eased (the test measures it: never faster than 0.75 of its range a second). No flicker.
- **The cabin:** the trim **Blossom & Cherry Wood** by default; the film-time accent in rose.
- **The map** (`route_map`): skin `blossom`, titled "The Blossom Line".

## The tellings

| Telling | Before the long tunnel | Beyond it, and all the way back |
|---|---|---|
| Blossom dusk (default) | the sun just down, a rose and pale gold sky, mist on the river | night: a full moon five times its size low in the east-north-east, stars; the lanterns shine |
| Spring morning | a low sun in the east through the river's mist | later in the morning: the mist gone, a clear blue sky |

The direction **To Hanamachi** starts beyond the tunnel: the second form from the first minute.

## The moments

| When | What |
|---|---|
| The way out | the blossom in the dusk; a crane stands 12 to 30 m from the line, once |
| The long tunnel | the telling changes in the dark |
| The way back | Blossom dusk: the lanterns' night, the moon over the valley. Spring morning: the clear day; a red fox sitting among fallen cherry petals, 8 to 18 m from the line, once |
| Later runs (the third leg on) | as the way back; a spotted sika deer standing among fallen cherry petals, 10 to 24 m from the line, once |
| Paused, intermission, credits, ended | the petals come down thick; a nightingale (Blossom dusk), wind in bamboo |
| Credits | the crane (if it has not yet shown) |
| At a station | a bell |

## The stations

Hanamachi (Llandudno), Tidegate (Deganwy), Willow Junction (Llandudno Junction), Heron Reach (Glan Conwy), Plum Ferry
(Tal-y-Cafn), Jade Falls (Dolgarrog), Petal Halt (North Llanrwst), Blossom Bridge (Llanrwst), Maplewood
(Betws-y-Coed), Mossy Steps (Pont-y-Pant), Lantern Hollow (Dolwyddelan), Old Stone Bridge (Roman Bridge), Moonslate
(Blaenau Ffestiniog).

## Sounds

| Bed | Sound | What |
|---|---|---|
| the Conwy Valley room's train beds | as that room | the train |
| `brook` | `valley_brook` (recording) | the river, all the way; none in a tunnel |
| `birds` | `spring_birds` (recording) | while there is day |
| `nightingale` | `nightingale` (recording) | Blossom dusk only, in the show only |
| `bamboo` | `bamboo_wind` (recording) | in the show only |
| `halt_bell` | `halt_bell` (recording) | at a station, never over the film |

The recordings (`tools/journey_samples/make.py`; each page says Creative Commons 0; chosen by measurement, not by ear):

- `valley_brook`: Freesound 819768 by pepasystem, https://freesound.org/people/pepasystem/sounds/819768/
- `spring_birds`: Freesound 566147 by jakubp.jp, https://freesound.org/people/jakubp.jp/sounds/566147/
- `nightingale`: Freesound 816644 by maucigo, https://freesound.org/people/maucigo/sounds/816644/
- `bamboo_wind`: Freesound 667575 by Yoyodaman234, https://freesound.org/people/Yoyodaman234/sounds/667575/
- `halt_bell`: Freesound 390202 by ganapataye, https://freesound.org/people/ganapataye/sounds/390202/

No synth is used.

## Cards

Fourteen made for this room by an image model from written descriptions (`tools/flora`), each looked at before it was
packed (the gate was made twice: the first was seen from its side): `tree_sakura_pink`, `tree_sakura_white`,
`tree_sakura_weeping`, `tree_maple_fresh`, `tree_bamboo_grove`, `tree_pine_cloud`, `azalea_pink`, `azalea_white`,
`iris_violet_drift`, `petal_drift`, `sasa_drift`, `moss_rock`, `wood_gate`, `crane`. Two are the Lantern Sea's:
`lantern_stone`, `lantern_raft`.

Added for the way back and the later runs (made and checked the same way): `sakura_fox`, `sakura_deer`.

## Not done

- Petals on the window pane (the idea's "petals on the pane"): the petals are in the air only.
- The buildings are the real line's shapes in pale plaster: no temple, no pagoda.
- The renders did not catch a lantern raft in view; the test counts them afloat (three or more near the train on the
  lower river).

## To judge in the headset

- The colour: is the blossom too much pink at dusk? Are the azaleas and irises by the line too bright?
- The night beyond the tunnel: the blossom under the moon (the land's light is 0.34 of the day's).
- The lantern rafts: can they be seen from the seat, and how often?
- The petals in the film (22 %): a distraction or not; the thick fall on a pause.
- The trim's rose hide.
- The brook's level against the train; the nightingale and the bamboo on a pause.
