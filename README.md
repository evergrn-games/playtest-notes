# Playtest Notes

Take notes while you play your own Godot game, without stopping to write things down.

- **In VR (Quest / Android):** click the left thumbstick and just talk. Your speech is turned
  into text on the headset, offline (Vosk). Click again to stop.
- **On desktop:** press **F9**, type, press **Enter**. The game pauses while you type.

Every note goes into one text file with the play time, the scene, where you stood, which way you
faced, and the nearest thing you've named:

```
=== notes, 2026-12-02 08:14:02, My Game ===
[03:12] level_2, at (-3.0, 1.6, -2.0), facing (0.0, 0.0, -1.0), shot_014, near Red crate (2.3 m) | the red crate is too dark
```

While notes are on, a screenshot of what you're looking at is saved every 2.5 seconds
(`shot_014.jpg`), and each note names the latest one. In VR this uses a small second camera,
because the headset's own picture can't be read back.

Made by [EVERGRN Games](https://games.evergrn.co) for our VR detective game, *Street Wizard*. Free
under the MIT license.

## Install

1. Copy `addons/playtest_notes/` into your project's `addons/` folder.
2. **Project > Project Settings > Plugins:** enable **Playtest Notes**. This adds the
   `PlaytestNotes` autoload and the `playtest_notes_toggle` action (F9; remap it as you like).
3. That's it on desktop. For Quest / Android, also see below.

Works with Godot 4.3 and later (built and tested on 4.6).

### Quest / Android

- Use a **Gradle build** export (Export > Android > Gradle Build > Use Gradle Build). The speech
  plugin and the `RECORD_AUDIO` permission come in automatically.
- The first time notes are switched on, the player is asked for the microphone.
- The speech model adds about 40 MB to debug APKs. It's left out of release exports unless
  `playtest_notes/in_release_builds` is on.
- Get the notes off the headset (debug builds):
  ```
  adb exec-out run-as <your.package.name> cat files/playtest_notes/notes.txt
  adb logcat -d -s godot | grep PLAYNOTE
  ```

## Safe by default

Notes only run in **debug builds**. In a release export the autoload does nothing, no button
works, and the speech plugin isn't packed. Turn `playtest_notes/in_release_builds` on for an
in-house test build, and off again before it goes anywhere public.

## Settings (Project Settings > playtest_notes)

| Setting | Default | What it does |
|---|---|---|
| `in_release_builds` | off | take notes in release builds too |
| `folder` | `user://playtest_notes` | where notes and screenshots go |
| `shot_interval` | 2.5 | seconds between screenshots while notes are on |
| `shot_width` | 960 | screenshot width in pixels |
| `xr_hand` / `xr_button` | `left_hand` / `primary_click` | the VR button |
| `nearby_groups` | `["playtest_notes"]` | groups whose members are named in notes |
| `nearby_range` | 6.0 | how close (metres) a thing must be to be named |
| `pause_while_typing` | on | pause the game while the desktop box is open |

## Name things, add context

Put nodes in the `playtest_notes` group to have them named in notes. Give one a
`note_name` metadata value to use instead of its node name.

Add your own words to every note's "where":

```gdscript
PlaytestNotes.context = func() -> String: return "chapter %d, %s" % [chapter, quest_name]
```

Other calls: `PlaytestNotes.toggle()`, `PlaytestNotes.add_note("text")`, signals
`toggled(on)` and `note_added(line)`. Set `PlaytestNotes.writing = false` in automated tests.

## Turn playtest feedback into code changes

Playtest Notes is designed to help developers, including those learning Godot and working
with AI coding assistants, turn an observed problem into a specific, testable change:

1. Record what happened, what you expected, and how to reproduce it.
2. Review the note's scene, position, nearby object, and screenshot reference. Find the
   relevant scene and scripts in your project.
3. If using an AI assistant, share the relevant note and code, ask for an explanation of
   the proposed fix, and review the changes before applying them. Remove private information
   from notes and screenshots before sharing them.
4. Replay the same situation to check the result, and add a regression test when practical.

The notes provide context; they do not automatically identify source files or change code.
This feedback loop is intended to help newer developers understand their changes as they
continue building their tools and games.

### Maintenance

Maintained by Kevin Davis at EVERGRN Games. The ongoing plan is to improve and maintain
Playtest Notes and develop additional open-source Godot addons informed by real
game-development workflows. Bug reports are most useful with the Godot version, platform,
reproduction steps, and a relevant note or screenshot with private information removed.

## Demo

Open this folder as a Godot project and run it: walk with WASD, click to look around, press F9.

## Building the speech plugin

The `.aar` in `bin/` is prebuilt. To rebuild it, see `android_plugin/build.gradle`.

## Licenses

Playtest Notes is MIT. The speech plugin bundles Vosk and its English model (Apache 2.0); see
`addons/playtest_notes/THIRD_PARTY.md`.
