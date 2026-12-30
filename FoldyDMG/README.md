# Foldy disk image

Use macOS with Xcode command line tools and Python 3.11 or later. From the project root, build the app and then package it.

```sh
make app
./FoldyDMG/build.sh
```

To package an existing signed `dist/Foldy.app`, run only the second command. It installs the packaging dependencies into `.build/dmg/env`, draws the background at 1× and 2×, creates a disk image with an Applications shortcut, mounts the result read-only, verifies its contents and Finder layout, then ejects it. The installer replaces `dist/Foldy-<version>.dmg` only after the checks pass.

The approximate icon layout is visible in `.build/dmg/preview.png`. The actual icons and filenames come from Finder.

The packager preserves the bundle signature and does not sign or notarize the disk image. The project's ad hoc build can trigger a macOS warning. It does not create tags or upload files.
