"""Serialized HTTPS transfers with a persistent aggregate byte allowance.

Buildroot still owns hash checking and publication. Failed transfers consume
allowance too. This hook deliberately supports only the wget backend contract.
"""
import fcntl
import json
import os
import time
import urllib.request
from pathlib import Path
from .source import open_directory


def remaining_limit(ceiling: int, cache_bytes: int, ledger_bytes: int) -> int:
    """Ledger already counts downloaded cache payload; add only untracked bytes."""
    return ceiling - max(0, cache_bytes - ledger_bytes)


class HTTPSRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not newurl.startswith("https://"):
            raise ValueError("Non-HTTPS redirect refused")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def open_https(url):
    return urllib.request.build_opener(HTTPSRedirect()).open(url, timeout=15)


def fetch(url: str, output: Path, ledger: Path, limit: int) -> None:
    if not url.startswith("https://") or type(limit) is not int or limit <= 0:
        raise ValueError("HTTPS and a positive download budget required")
    parent = open_directory(ledger.parent)
    fd = os.open(ledger.name, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600, dir_fd=parent)
    os.close(parent)
    with os.fdopen(fd, "r+") as state:
        fcntl.flock(state, fcntl.LOCK_EX)
        text = state.read()
        received = json.loads(text)["received_bytes"] if text else 0
        if type(received) is not int or not 0 <= received < limit:
            raise ValueError("Download budget exhausted or invalid ledger")
        out_parent = open_directory(output.parent)
        try:
            out = os.open(output.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                          0o600, dir_fd=out_parent)
        finally:
            os.close(out_parent)
        deadline = time.monotonic() + 120
        with os.fdopen(out, "wb") as stream:
            try:
                with open_https(url) as response:
                    if hasattr(response, "geturl") and not response.geturl().startswith("https://"):
                        raise ValueError("Non-HTTPS redirect refused")
                    while True:
                        if time.monotonic() >= deadline:
                            raise ValueError("Download deadline exceeded")
                        if received >= limit:
                            raise ValueError("Download budget exhausted")
                        chunk = response.read(min(65536, limit - received))
                        if not chunk:
                            break
                        received += len(chunk)
                        # Persist before writing payload: a crash can overcount,
                        # never grant the same allowance to the next transfer.
                        state.seek(0)
                        state.write(json.dumps({"received_bytes": received}) + "\n")
                        state.truncate()
                        state.flush()
                        os.fsync(state.fileno())
                        stream.write(chunk)
            finally:
                state.flush()


def main(argv=None):
    import argparse
    import sys
    if "--unsupported-backend" in (argv if argv is not None else sys.argv[1:]):
        raise SystemExit("unsupported acquisition backend: bounded HTTPS tarballs only")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-q", action="store_true")
    parser.add_argument("-O", type=Path, required=True)
    parser.add_argument("url")
    args = parser.parse_args(argv)
    try:
        fetch(args.url, args.O, Path(os.environ["OKEMOS_DOWNLOAD_LEDGER"]),
              int(os.environ["OKEMOS_DOWNLOAD_LIMIT"]))
    except (OSError, ValueError, KeyError) as exc:
        parser.exit(1, str(exc) + "\n")


if __name__ == "__main__":
    main()
