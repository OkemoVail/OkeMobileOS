#!/usr/bin/env python3
"""Download and verify official artifacts, extracting QEMU only inside vm/."""
import concurrent.futures
import hashlib
import json
from pathlib import Path
import subprocess
import urllib.request

BASE = Path(__file__).resolve().parent
DOWNLOADS = BASE / "downloads"
PREFIX = BASE / "prefix"
DOWNLOADS.mkdir(exist_ok=True)
PREFIX.mkdir(exist_ok=True)
lines = subprocess.check_output([
    "pacman", "-Sp", "--print-format", "%n %l", "qemu-system-x86",
    "qemu-common", "qemu-system-x86-firmware", "seabios", "libslirp",
], text=True).splitlines()
sources = [line.split(" ", 1)[1] for line in lines if " https://" in line]
iso_url = "https://dl-cdn.alpinelinux.org/alpine/v3.23/releases/x86_64/alpine-virt-3.23.8-x86_64.iso"


def download(url):
    path = DOWNLOADS / url.rsplit("/", 1)[1]
    if not path.exists():
        with urllib.request.urlopen(url, timeout=90) as response:
            with path.with_suffix(path.suffix + ".part").open("wb") as output:
                count = 0
                while chunk := response.read(1024 * 1024):
                    count += len(chunk)
                    if count > 512 * 1024 * 1024:
                        raise RuntimeError("Single download exceeds 512 MiB cap")
                    output.write(chunk)
        path.with_suffix(path.suffix + ".part").rename(path)
    return path


urls = sources + [url + ".sig" for url in sources] + [
    iso_url, iso_url + ".sha256", iso_url + ".asc", "https://www.alpinelinux.org/keys/ncopa.asc",
]
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    list(pool.map(download, urls))
if sum(p.stat().st_size for p in DOWNLOADS.iterdir()) > 4 * 1024**3:
    raise RuntimeError("Download cap exceeded")

records = []
keyring = BASE / "archlinux-keyring.gpg"
with keyring.open("wb") as output:
    subprocess.run(["gpg", "--batch", "--dearmor"],
                   input=Path("/usr/share/pacman/keyrings/archlinux.gpg").read_bytes(),
                   stdout=output, check=True)
for url in sources:
    path = download(url)
    result = subprocess.run([
        "gpgv", "--keyring", str(keyring),
        str(path) + ".sig", str(path),
    ], capture_output=True, text=True, check=True)
    (DOWNLOADS / (path.name + ".verification.txt")).write_text(result.stderr)
    # No package install hooks are executed. No ownership or permissions copied.
    subprocess.run(["bsdtar", "-xf", str(path), "-C", str(PREFIX),
                    "--no-same-owner", "--no-same-permissions"], check=True)
    records.append({"url": url, "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                    "verification": "gpgv: signature valid against host Arch keyring"})
iso = download(iso_url)
expected = download(iso_url + ".sha256").read_text().split()[0]
actual = hashlib.sha256(iso.read_bytes()).hexdigest()
if actual != expected:
    raise RuntimeError("Alpine ISO published SHA256 mismatch")
alpine_key = download("https://www.alpinelinux.org/keys/ncopa.asc")
gnupg = BASE / "gnupg"
gnupg.mkdir(mode=0o700, exist_ok=True)
key_info = subprocess.check_output([
    "gpg", "--homedir", str(gnupg), "--batch", "--with-colons", "--show-keys", str(alpine_key),
], text=True)
fingerprint = next(line.split(":")[9] for line in key_info.splitlines() if line.startswith("fpr:"))
if fingerprint != "0482D84022F52DF1C4E7CD43293ACD0907D9495A":
    raise RuntimeError("Alpine signing key differs from fingerprint on official downloads page")
alpine_ring = BASE / "alpine-keyring.gpg"
with alpine_ring.open("wb") as output:
    subprocess.run(["gpg", "--batch", "--dearmor"], input=alpine_key.read_bytes(), stdout=output, check=True)
result = subprocess.run(["gpgv", "--keyring", str(alpine_ring), str(iso) + ".asc", str(iso)],
                        capture_output=True, text=True, check=True)
(DOWNLOADS / (iso.name + ".verification.txt")).write_text(result.stderr)
records.append({"url": iso_url, "sha256": actual,
                "verification": "published HTTPS SHA256 matches; gpgv signature valid",
                "signer_fingerprint": fingerprint,
                "key_source": "https://www.alpinelinux.org/keys/ncopa.asc"})
(BASE / "provenance.json").write_text(json.dumps(records, indent=2) + "\n")
boot = BASE / "boot"
boot.mkdir(exist_ok=True)
subprocess.run(["bsdtar", "-xf", str(iso), "-C", str(boot),
                "--no-same-owner", "--no-same-permissions", "boot/vmlinuz-virt",
                "boot/initramfs-virt"], check=True)
print("Prepared verified private QEMU packages and checksum-verified Alpine ISO")
hashes = {str(path.relative_to(BASE)): hashlib.sha256(path.read_bytes()).hexdigest()
          for path in [iso, boot / "boot/vmlinuz-virt", boot / "boot/initramfs-virt", PREFIX / "usr/bin/qemu-system-x86_64"]}
(BASE / "runtime-sha256.json").write_text(json.dumps(hashes, indent=2) + "\n")
