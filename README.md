# Foldy 0.5

**Origami for MacBook**

Draw a crease on a virtual sheet, then lower your MacBook lid to fold it. Foldy reads the built-in lid angle sensor locally. You need macOS 14 or later and a MacBook with a compatible sensor.

[Website](https://foldy.simonlm.one) · [Build from source](#build) · [MIT license](LICENSE)

## Getting started

Open `dist/Foldy.app` on a MacBook with a supported lid angle sensor. Click the small angle display for the controls. If upgrading, finish any pending stroke, quit that copy and open the updated app. Committed sheets are saved locally.

## Writing with the marker

The black marker rests to the right of the sheet. Drag the silver barrel to move it. Pull the black cap away from the barrel until it pops off. A short tug springs back. Drop the loose cap over the tip to snap it on again.

Drag the uncapped marker to write. Ink follows the felt tip, so grab the dark neck near the nib for precise handwriting. Right-drag or hold Space while dragging to lift the tip. You can press and release Space between letters without dropping the marker. If a crease is pending, finish it or press Esc before writing.

Command-Z undoes the last stroke. Ink saves on the side of the sheet you wrote on and moves with the paper through folds and unfolds. Press **M** to return the capped marker to its starting place. The marker also starts capped each time you launch Foldy.

## Free folding

1. **Shift-drag** across a sheet or **Shift-click** two endpoints to place a crease. Start on the panel you want to fold. The line extends across the matching plane. The moving side is highlighted. A floating preview shows the fully folded result while you draw and after you release. Drag the preview anywhere to move it.
2. To fold just a tip, click inside the tip after drawing the line. The guide contracts to the connected flap. Option-click selects the far layer. Press **T** to toggle between that flap and all layers. Press **B** to fold underneath (orange) or over (blue).
3. Lower the lid to bend the flap. Reopening lets the paper lie flat again. To keep a partial angle, hold the lid steady for three seconds, then wait through the floating three-second countdown. Moving the lid cancels the countdown. A full fold sets immediately when you reach the target lid angle.
4. Reopen the lid comfortably. Drag normally to look around the sheet, including while a crease is selected. You can draw on a raised panel and fold it again. If a new crease would split a joined panel, Foldy rejects it.
5. Click **Unfold** or press **U** to open the last fold and keep its mark. Repeat to open earlier folds. Click a retained crease to arm it again. Command-Z instead restores the preceding state.

The starting lid angle must be at least 65°. Foldy allows 2° of play and reaches a flat fold at 40° of travel or a lid angle of 40°, whichever comes first. A 21° movement from 110° gives a 90° bend. The timer tolerates one degree of sensor jitter. Switching apps or losing the sensor cancels the timer. A new fold always requires physical sensor movement.

## Paper airplane tour

The first launch with the airplane tour starts a 12-step tutorial on a separate A4 sheet. Press **P** or choose **Help → Paper Airplane Tour** to start it again. Click **Exit tour** or press Esc to leave. If a crease is active, Esc cancels it first. Tab switches sheets. Existing cranes from earlier versions can still be viewed and unfolded.

The tour asks you to orbit the camera, use Command-0, draw the center line and unfold with U. Hold Shift and drag between the blue dots, or Shift-click both dots. You can start at either end. The tour checks your placement and waits for the lid. It hides the finished-fold preview during practice.

After shaping the nose, hold each wing near 90° through the countdown. The tour accepts bends from 78° to 102°. Draw the center seam again and press B to fold the body underneath. Rotate your finished plane to see the wings. Pull off the Sharpie’s cap and drag the tip over the plane to draw anything you like. Hold Space to lift the tip between strokes. Press Return to keep your plane, with or without decorations.

## Controls

| Gesture | Action |
| --- | --- |
| Shift-drag | Draw or replace a crease |
| Shift-click twice | Set the two ends of a new crease |
| Hold Option while drawing | Disable snapping |
| Click / Option-click after drawing | Select a connected front / back flap |
| T | Selected flap or all layers |
| B | Fold over or underneath |
| Steady lid for 3 seconds plus countdown | Lock a partial bend |
| Esc | Cancel a crease or exit the tour |
| Drag | Orbit in 3D |
| F | Flip over |
| Right-drag or Space-drag | Move |
| Scroll, twist, or Command-drag | Spin in the screen plane |
| Pinch or Command-scroll | Zoom |
| Command-0 | Reset the view and fit |
| U | Unfold and keep the crease |
| Command-Z | Undo |
| M | Return the marker and cap to their starting position |
| Stack or Command-N | New A4 sheet |
| S / P | Blank square / paper airplane tour |
| Tab | Switch sheets |
| Bin | Discard the front sheet or drop a sheet here |

The desk autosaves in `~/Library/Application Support/Foldy/Desk.json`. Undo history and uncommitted previews are temporary. The app pauses sampling in the background.

## Scope

Foldy models rigid paper panels with straight hinges. Creases and saved angles stay attached to the original material. Free folding uses one axis at a time and supports up to 1,024 facets per sheet. The airplane tour uses the same folding engine as free folding. Light stays at the upper left of the screen while you rotate the paper. There is no general solver for arbitrary pocket folds, paper thickness, or collisions. Layers can pass through one another. Depth sorting is approximate for intersecting faces or very large stacks.

Foldy reads the Apple HID lid sensor locally through IOKit. The report is undocumented and may vary by machine or OS. References include [LidAngleSensor](https://github.com/samhenrigold/LidAngleSensor) and the [Yamete feature report notes](https://github.com/Studnicky/yamete/blob/develop/Sources/SensorKit/LidAngleSource.swift). The build uses ad hoc signing with App Sandbox off. No network, helper service or login item is required.

## Build

Use Xcode’s Swift toolchain on macOS 14 or later. Open `Package.swift` in Xcode or run `make app` for a locally signed bundle. Run `make test` for the geometry and hinge tests. There are no third-party dependencies.

## License

[MIT](LICENSE) © 2026 SimonLM
