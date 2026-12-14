# Vita Native for the AYN Thor

Vita Native turns PS Vita games you own into native programs for the AYN Thor on ArmadaOS. No emulator runs: the
game's code is translated once, on the Thor, and built into a normal Linux arm64 program.

It is [Project Nativ](https://github.com/TheLostPantheon/nativ) and
[Phantasy Star Nova Recomp](https://github.com/aggc01/phantasy-star-nova-recomp), packed for the Thor as one AppImage.

Like Peanuts Native, it **only shows games known to work.** A game without a game pack is left out.

| Game | Release you need | Notes |
|---|---|---|
| **Phantasy Star Nova** | Japanese, PCSG00351, the 1.00 game **and** the 1.05 update | Played in English (built from your copy) |
| Killzone: Mercenary | US, PCSA00107, 1.00 or 1.12 | |
| Uncharted: Golden Abyss | US, PCSA00029, 1.00 | |
| Unit 13 | US, PCSA00014, 1.00 | |
| Shovel Knight | US, PCSE00640, 1.00 | |

Nothing from Sony or any game is in the AppImage. You bring your own.

## What you need

1. **The AppImage:** `Vita-Native-aarch64.AppImage`.
2. **Sony's Vita system software file:** `PSVUPDAT.PUP` (version 3.74), free from
   [PlayStation's download page](https://www.playstation.com/en-us/support/hardware/psvita/system-software/).
3. **Your game.** For Phantasy Star Nova: the 1.00 game and the 1.05 update, as PKG files, as Vita3K `.zip` / `.vpk` files, or as the `app` and `patch`
   folders copied from your Vita.
4. **Your game's licence file:** `work.bin` or a `.rif`. A game folder copied from a Vita already has it, in
   `sce_sys/package/`.
5. **About 15 GB free** for Phantasy Star Nova.

## Set it up (Desktop Mode)

1. Put the AppImage somewhere it can stay, for example `~/Applications`.
2. Right-click it, **Properties > Permissions**, tick **Is executable**. (Or in a terminal:
   `chmod +x Vita-Native-aarch64.AppImage`.)
3. Double-click it. The setup opens.
4. **Firmware:** choose your `PSVUPDAT.PUP`.
5. **Games:** choose **Search a folder** and pick the folder holding your game and its update. Only games that work are
   listed. Tick Phantasy Star Nova and its update, then **Add**.
6. Wait while the Thor builds it. **This takes a while the first time: an hour or more for Phantasy Star Nova.** Keep
   the Thor plugged in. You can watch the steps in the launcher.
7. Press **Play**.

## Add-ons (DLC)

Keep your add-ons with your game (a Vita's `addcont/PCSG00351` folder, Vita3K's, add-on PKGs with their `.rif`, or a
`.zip` / `.vpk`) and **Search a folder** lists each one. Ticked, it's installed into its game; Phantasy Star Nova's get
English text the next time you press **Play**. An encrypted add-on needs its own licence, like a game. The game has to be
in your library first (add it in the same search).

## Play from Game Mode

1. In Desktop Mode, **close Steam** first (Steam rewrites its game list when it quits).
2. In Vita Native, open the game card's **⋯** menu and choose **Add to Steam**.
3. Go back to Game Mode. The game is in your library with its own art.

## Clocks at max

While a game runs, the CPU and GPU are held at their top clocks. When the game exits, they go back to what they were.
To turn this off, start the AppImage with `VITA_NATIVE_MAXCLOCKS=0`.

If ArmadaOS doesn't let your user change the clocks, nothing breaks: the game just runs at normal clocks. What
happened is written to `$XDG_RUNTIME_DIR/vita-native-clocks.log`.

## Where your things are

- Games, builds and saves: `~/.local/share/VitaNative/library`
- Settings and the launcher's log: `~/.local/share/VitaNative/`
- The compiler's cache: `~/.cache/VitaNative/zig`

A new AppImage keeps all of these.

## If something goes wrong

- Open the launcher's activity drawer and choose **Show the log**.
- A game's own log is `~/.local/share/VitaNative/library/decrypted/<title>/recomp/session.log`.
- Run the command line from a terminal: `./Vita-Native-aarch64.AppImage --cli --help`.

## Building the AppImage (developers)

On an x86_64 Linux machine:

```bash
thor/setup-toolchain.sh <downloads>     # once: the aarch64 toolchain in ~/toolchains/thor
thor/build-appimage.sh <downloads>      # build/Vita-Native-aarch64.AppImage
```

The downloads folder is listed at the top of `thor/setup-toolchain.sh`.
