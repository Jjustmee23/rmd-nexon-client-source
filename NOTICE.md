# NOTICE: RMD Nexon Solutions

RMD Nexon Solutions is a **modified version of RustDesk** (https://github.com/rustdesk/rustdesk).

- Original work: Copyright (C) Purslane Ltd. and the RustDesk contributors.
- Modifications: Copyright (C) 2026 Nexon Solutions, Antwerpen, Belgium.
- Licence: GNU Affero General Public License, version 3 (AGPL-3.0). The full text is in `LICENCE`
  (installed as `LICENCE.txt`). This program comes with ABSOLUTELY NO WARRANTY.
- Corresponding source of every version Nexon Solutions distributes:
  https://github.com/Jjustmee23/rmd-nexon-client-source (one tag per released version, for example `v1.4.18`).
- "RustDesk" is the name of the original project. This build is made and supported by Nexon Solutions and
  is not an official RustDesk release.

## What Nexon Solutions changed (since May 2026)

- Branding: application name, organisation, icons, installer name, `rmdnexon://` link scheme and the
  default rendezvous server `rmd.nexonsolutions.be` (also in the `hbb_common` fork,
  https://github.com/Jjustmee23/hbb_common, branch `nexon-rmd`).
- Connect countdown: a configurable waiting time with "allow now" and "refuse" for the person at the
  computer before a technician's session starts.
- Passwordless connect from the Nexon portal with a short-lived one-time code.
- Customer installer with an enrolment code, automatic enrolment and a per-device secret.
- Signed automatic updates (Ed25519) with staged rollout; the upstream updater is disabled.
- Optional, announced logging of foreground program names during a session, for intervention reports.
- Group panel, group policy and address-book options for managed fleets.
- In-app support tickets.
- Windows installer (WiX) custom actions, Dutch translations, and Authenticode signing in the build script.

Files changed by Nexon Solutions can be found by comparing this source with the upstream RustDesk source
of the 1.4.x series.
