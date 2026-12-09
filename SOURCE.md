# Corresponding source: RMD Nexon Solutions

This repository holds the complete corresponding source code (GNU AGPL-3.0) of the RMD Nexon Solutions
client that Nexon Solutions distributes. Each released version has its own tag; this tag is **v1.4.19**
(installer `rmdnexon-setup-x64.msi`, product version 1.4.19).

- Licence: `LICENCE` (GNU AGPL-3.0). What Nexon Solutions changed compared with RustDesk: `NOTICE.md`.
- `libs/hbb_common` is included as plain files (Nexon fork, commit `d180fabb02c8a0cee311175dc53eec37bf098c3d`,
  also at https://github.com/Jjustmee23/hbb_common, branch `nexon-rmd`).
- The Flutter/Rust bridge files that `flutter_rust_bridge_codegen` generates (`src/bridge_generated*.rs`,
  `flutter/lib/generated_bridge*.dart`) are included, so the tree builds as shipped.
- Windows build: `build-windows-c.ps1 -Msi` (see the header of that script; requires Rust, Flutter, vcpkg, Visual Studio Build Tools, WiX via MSBuild, Python). Signing with
  `-SignThumbprint` needs Nexon's own code-signing certificate and is optional for building.

Only what is needed to build the distributed Windows client is included. Nexon's separate management
portal, server configuration, release tooling and internal documents are separate programs or not part
of the program and are not included.

Questions about the source: info@nexonsolutions.be
