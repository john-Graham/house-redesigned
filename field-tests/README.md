# House Redesigned: technical tests

Throwaway iPhone app for the four technical tests in the House Redesigned plan. This version contains **Test 1: Linking rooms**.

> This code was written without access to Xcode, so it has not been compiled or run yet. The syntax has been checked, but expect to fix a few build errors on the first build. See "If the build fails" below.

## What you need

- A Mac with Xcode 16 or later
- An iPhone Pro or iPad Pro with LiDAR, on iOS 17 or later
- A free Apple ID is enough to run it on your own phone
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), to create the Xcode project from `project.yml`

## Set up

```sh
brew install xcodegen
cd house-redesigned/field-tests
xcodegen generate
open HouseRedesignedTests.xcodeproj
```

In Xcode:

1. Select the **HouseRedesignedTests** target, then **Signing & Capabilities**, and pick your team.
2. If Xcode says the bundle identifier is taken, change `com.houseredesigned.fieldtests` to something of your own.
3. Plug in the phone, choose it as the run destination, and press Run. The simulator can't scan.

Without XcodeGen: create a new iOS App project in Xcode (SwiftUI, iOS 17), delete its two starter Swift files, drag the `Sources` folder in, and add a camera usage description (`NSCameraUsageDescription`) to the target's Info settings.

## Running Test 1

Before you start, tape-measure a few things and write them down: two or three wall lengths per room, each doorway's width, and the overall width of the house if you can.

1. Tap **Start a scan** and scan the first room. Apple's own on-screen coaching tells you when to slow down or move closer.
2. While scanning, say the room's name out loud, for example "this is the kitchen" or "upstairs hallway". A caption shows what was heard. The first time, allow Microphone and Speech Recognition.
3. Tap **Finish room**. The name you said is filled in; change it if it's wrong. If nothing was heard, the app suggests a name from what it found.
4. Keep the app open, carry the phone through the doorway, and tap **Scan next room**. Start each new room at the doorway you came through, so both rooms see it.
5. After the last room, tap **Finish house**.

The results screen shows:

- **The joined plan**, each room in its own colour.
- **Doorways shared by two rooms.** "Sideways offset" is how far apart the same doorway lands when seen from each side. This is the most direct measure of how well rooms link. "Gap between sides" is roughly the wall's thickness.
- **Every wall and doorway** with its scanned length and a box for your tape measurement in inches. The app shows the difference and whether it is within 5 cm, the proposed pass bar.
- **Notes**, for anything that looked wrong.

Repeat the run in a different room order, and once with a long pause between rooms, as the test plan says.

## Files from each run

Saved on the phone and visible in the Files app under **On My iPhone › House Tests › Runs**. The results screen can also share them (AirDrop to the Mac works well).

| File | What it is |
| --- | --- |
| `house.usdz` | All rooms joined into one model. Open in Blender (File › Import › USD) and look for doubled or crooked walls where rooms meet. |
| `room-N.usdz` | Each room on its own. |
| `room-N-roomplan.json` | Apple's full data for the room: every wall, door, window and object with its position. |
| `run.json` | The app's summary: wall lengths, doorway links, your tape measurements and notes. |

## How it works

- `Sources/Scan/RoomScanViewController.swift` runs Apple's RoomPlan scanner. Each room is stopped with `pauseARSession: false`, so the phone keeps tracking while you walk to the next room and every room shares one set of coordinates.
- `Sources/Model/Exporter.swift` joins the rooms with RoomPlan's `StructureBuilder` and writes the files.
- `Sources/Model/PlanGeometry.swift` flattens walls to lines on a plan and matches up doorways seen from both sides.
- `Sources/Results/` draws the plan and the measurement list.

## Known limits

- The live mini plan sits at the top right and can overlap Apple's coaching text.
- Curved walls are drawn as straight lines.
- Objects are listed with a first furniture-or-fixed guess, ready for Test 4, but nothing is removed yet.
- One floor only. Stacking floors is Test 2.
- Voice naming understands English and keeps a transcript of what was said in each room. It does not save the audio itself.

## If the build fails

The most likely trouble spots, since none of this has been through the compiler:

- **RoomPlan calls** in `RoomScanViewController.swift` and `Exporter.swift` (method names and arguments).
- **Swift concurrency warnings or errors** around the scanner's delegate methods. The project is set to Swift 5 language mode to keep these as warnings.

Paste any build errors back into the chat and they can be fixed quickly.
