# Cullette

An iPhone app for cleaning up your photo library, one spin at a time. Swipe through your photos one at a time: swipe right to keep, left to mark for deletion. Then check what you marked and delete it all at once.

Deleted photos go to **Recently Deleted** in the Photos app, so you can get them back for 30 days. Your photos never leave the phone.

## Running it

You need Xcode 26 or later.

- **In Xcode:** open `Cull.xcodeproj` and press ⌘R.
- **From the terminal:** start an iPhone simulator, then run:

  ```sh
  make run
  ```

  `make clean` deletes the build output.

## Project layout

```
Cull/
├── CullApp.swift        App entry point (always dark mode)
├── Models/              Small shared types (swipe direction, decisions)
├── Views/
│   ├── ContentView      Main swipe screen
│   ├── PhotoView        The swipeable full-screen photo
│   ├── PhotoPreviewView Full-size photo with zoom
│   ├── ReviewView       Check marked photos before deleting
│   └── OnboardingView   "How Cullette works"
├── Services/
│   └── PhotoLoader      Loading, prefetching and size estimates
├── Styling/
│   └── CullColors       Brand colors
└── Assets.xcassets      App icon and logos
```
