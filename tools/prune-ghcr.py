#!/usr/bin/env python3
"""Keep the newest images per channel on ghcr.io and list (or, with --delete, remove) the rest.

Usage: prune-ghcr.py [--keep 2] [--delete]      needs `gh` logged in with package rights
A channel is latest or testing, told apart by the commit tags (latest-<sha>, testing-<sha>).
Always kept: whatever the plain latest/testing tags point at, the newest --keep per channel, their
signatures (sha256-<digest>.sig), and anything this script doesn't recognise."""
import json
import re
import subprocess
import sys

OWNER, PKG = "castilloa27", "obsidian-bloom"
API = f"/users/{OWNER}/packages/container/{PKG}/versions"


def gh(*args):
    return subprocess.run(["gh", "api", *args], check=True, capture_output=True, text=True).stdout


def plan(versions, keep):
    """versions: newest first -> (kept digests, versions to delete)"""
    kept, channels = set(), {"latest": [], "testing": []}
    images, sigs, odd = [], [], []
    for v in versions:
        tags = v["metadata"]["container"]["tags"]
        if any(re.fullmatch(r"sha256-[0-9a-f]{64}\.sig", t) for t in tags):
            sigs.append(v)
        elif any(re.match(r"(latest|testing)(-|$)", t) for t in tags):
            images.append(v)
            channels["testing" if any(t.startswith("testing") for t in tags) else "latest"].append(v)
            if {"latest", "testing"} & set(tags):
                kept.add(v["name"])
        elif tags:
            odd.append(v)          # unknown tag: leave it alone
        else:
            images.append(v)       # untagged: an image whose tags moved on
    for vs in channels.values():
        kept |= {v["name"] for v in vs[:keep]}
    drop = [v for v in images if v["name"] not in kept]
    known = {v["name"] for v in images}
    for s in sigs:
        digest = s["metadata"]["container"]["tags"][0][:-4].replace("sha256-", "sha256:")
        if digest not in kept and (digest in known or digest not in {o["name"] for o in odd}):
            drop.append(s)
    return kept, drop


def main():
    keep = int(sys.argv[sys.argv.index("--keep") + 1]) if "--keep" in sys.argv else 2
    if keep < 1:
        sys.exit("--keep must be at least 1")
    versions = json.loads(gh("--paginate", "--slurp", API + "?per_page=100"))
    versions = sorted((v for page in versions for v in page), key=lambda v: v["created_at"], reverse=True)
    kept, drop = plan(versions, keep)
    if not any("latest" in v["metadata"]["container"]["tags"] for v in versions if v["name"] in kept):
        sys.exit("no :latest among the kept images: refusing to go on")
    for v in versions:
        mark = "DELETE" if v in drop else "keep  "
        print(mark, v["created_at"][:16], v["name"][7:19], " ".join(v["metadata"]["container"]["tags"]) or "(untagged)")
    print(f"{len(drop)} of {len(versions)} versions to delete")
    if "--delete" in sys.argv:
        for v in drop:
            gh("--method", "DELETE", f"{API}/{v['id']}")
        print("deleted")


if __name__ == "__main__":
    main()
