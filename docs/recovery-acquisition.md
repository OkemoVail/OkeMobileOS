# Official Pixel 4 recovery acquisition

On 2026-12-15 the user explicitly agreed to Google's download terms and
authorized acquisition for their personal Pixel 4. The official factory-image
page's **Acknowledge** button was clicked in a browser session. This closes
the earlier terms/metadata-access blocker; it does not authorize flashing.

The exact official `flame` row for Android 11 `RQ3A.211001.001` was inspected.
Its URL and full published SHA-256 are recorded in
[`../manifests/recovery.json`](../manifests/recovery.json).
No Android 13 firmware upgrade was selected.

The download runs into `artifacts/recovery/` on this project's host storage.
It is capped at 8 GiB, uses an exclusive partial-file creation, and must match
Google's full published SHA-256 before being promoted to the final ZIP.
`artifacts/recovery/verification.json` is written only after the digest matches.
Check `download_verified` in the manifest for the final result; starting the
download is not a claim of successful verification.

The verification report lists the outer ZIP directory without extracting,
mounting, modifying, or executing any image or bundled script. Preserve the
original private ZIP. Do not publish or redistribute it. Any further inspection
must respect the applicable license restrictions.

Even after file verification, recovery has **not been hardware-tested**.
Firmware compatibility, current slot health, manual exit behavior, and a
separately approved restoration procedure remain unresolved. No phone commands
or Passport-drive access are part of acquisition.
