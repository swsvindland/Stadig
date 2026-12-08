# Stadig Macro: one camera, two modes

December 8, 2026. A short design: one screen's behaviour, and the bug that came with it.

## Why

On a phone the camera on the field opens the barcode and label scanner. A photo of the plate for Apple's model to read is only reached by a long press, which nobody finds, or by the round shutter under the scanner, which opens the Photo page and then iOS's camera, and that camera is black. The widget's Photo and Barcode buttons reach both ways fine, so the app should be at least as easy as the widget.

The black camera: the shutter switches the logger from the scanner to the Photo page, which opens iOS's camera the moment it appears, while the scanner's own camera session is still running or stopping on the same back camera. The widget's Photo button opens iOS's camera with no scanner before it, and works. This is the same kind of fault as the white scanner fixed on 2026-11-10 (two sessions on one camera). It isn't confirmed from a device log (no iPhone was connected, and the simulators have no camera), so the fix removes the handoff rather than tuning its timing.

## Decided by the owner

- One camera page, opening on **Barcode** by default, with a switch to **Photo** (a picture of the meal, read by Apple's model).
- The approach: **one camera, two modes**. The switch changes what the camera that's already running does. Photo mode's shutter takes the picture from that camera; iOS's camera isn't opened on top of it.

## Goals

- From the field's camera button, a photo log is one visible tap away (the switch), then the shutter.
- No black camera: in the food logger nothing opens iOS's camera over, or straight after, the live scanner.
- Every way in still lands where it did: the widget's and Shortcuts' Photo, the `macrotrack://camera` link and the long-press "Photo of Your Plate" open the camera on Photo; the camera button, Barcode and `macrotrack://scan` open it on Barcode.

## Non-goals

- No change on the Mac or Vision Pro, which have no live camera: Barcode stays typed and Photo stays the page that chooses a photo.
- No change to how a photo is read, reviewed or logged, or to how barcodes and labels are read live.
- No change to the supplements scanner (its label photo is chosen from Photos, never taken over a running scanner).

## Anti-goals

- Barcode scanning getting slower or noisier: Barcode is still what opens, and looks as it does now apart from the switch taking the plate shutter's place.
- A Photo mode that reads barcodes behind your back: in Photo mode the camera only shows; nothing it sees is looked up.

## Approaches considered

1. **One camera, two modes (picked).** A Barcode | Photo switch under the camera; Photo shows a shutter and takes the still from the running camera. No second camera, so nothing to go black, and the label photo gets the same fix. More work: the scanner's camera learns to take a still.
2. **The switch jumps to today's Photo page**, which opens iOS's camera after making the scanner let go of the camera first. Less work, but still a hop from one camera to another, and a timing fix that can only be tested on a real phone.

## The design

```
 ┌───────────────────────┐
 │ ⋯                  🔦 │
 │      [ reticle ]      │   Barcode: reads live, as now
 │ Point at a barcode…   │   Photo: no reticle, "Get the whole plate in"
 └───────────────────────┘
     ( Barcode | Photo )     the design's segmented control
   🖼        ◯       ✎      Photo only: Photos, shutter, note
 [ Search foods    📷 🎤 ]
```

- **One screen for both.** On a device with a live camera (iPhone, iPad, and the simulator's `-liveScanDemo`), the logger shows one camera for `.scan` and `.camera`. Both `LogMode`s stay, since the widgets, Shortcuts, links, the iPad pane's ribbon and a waiting review all name them; the switch sets the session's mode, and the camera keeps running across it.
- **Barcode** is the scanner as it is now, with the switch where the plate shutter was. The found food's card and the label's card still rise under the camera.
- **Photo** keeps the camera showing, with no reticle and nothing read from it; the light still works. Under the switch: a Photos button (choose one instead), the shutter, and a note. The shutter takes the still from the camera, the camera stops, and the read and review run as they do now ("Reading…" over the photo, then the foods to check). Logging them goes back to the search, as every way of logging does; a read that finds no food comes back to the camera, on Photo, with the reason as its hint.
- **The note** ("no dressing", "half eaten") is a small button beside the shutter that opens a one-line field; what's typed goes with the next photo, as the Photo page's note does now.
- **The label photo** (⋯ "Photograph the label", and the "Not in the food database" screen's button) also takes its still from the running camera: the hint asks for the Nutrition Facts to fill the frame, reading pauses, and a shutter shows until the shot or Cancel. The food logger no longer opens iOS's camera anywhere it has the live one.
- **Where the switch shows.** On a phone's logger sheet, wherever Apple's model can read photos (or a photo review is waiting). Without the model it's the scanner alone, as now. In the iPad and Mac pane the ribbon already has Scan and Photo, so the camera shows no second switch there; the ribbon's two go to the same live camera.
- **The way in.** The camera button stays one button that opens Barcode. Its long press keeps "Scan a Barcode or Label", "Photo of Your Plate" (the camera on Photo) and "Choose a Photo" (the Photo page, as now).
- **Without camera access** the camera says so, as the scanner does now; in Photo mode the Photos button still works.

## Left to the builder

- Where the still comes from: a photo output added to `LiveCamera`'s session, returning an upright image off the main actor. In DEBUG with `-liveScanDemo`, the demo's current frame (or the `-photo` file) stands in.
- How the camera view is split between `BarcodeLogView`, `LiveLabelScanner` and `PhotoLogView`, as long as switching modes never rebuilds the camera.
- The words of the hints, in the voice the scanner's already use.
- Unit tests for what the switch decides (which mode the camera opens on for each way in, when the switch shows, what a review waiting on one mode does when the other is picked); no new UI test, per CLAUDE.md. The store screenshot of the scan will show the switch; recapturing it is for the next release.
