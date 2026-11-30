# diversion

Curated DNS blocklists tailored for Australian and home network use cases, compatible with **Pi-hole** and **Asuswrt-Merlin Diversion**.

## Blocklist URLs & Repository Structure

* **`output.txt`** (`https://githubusercontent.com`) — Deduplicated upstream blocklist with `# Generated:` and `# Domains:` headers.
* **`blacklist.txt`** (`https://githubusercontent.com`) — Curated Australian and home-network custom domains.
* **`harvest.sh` & `upload.sh`** — Scripts to fetch feeds, update blocklists, and log 7-day rolling metrics to `stat.txt`.
* **`test-prune.sh` & `folders.sh`** — Utility scripts for previewing/applying duplicate prunes and navigating to the repository.
* **`.github/workflows/update.yml`** — Daily GitHub Actions automation running `./upload.sh` at `03:00 AM AEDT`.

## Quick Usage

```bash
# Harvest feeds, prune overlaps, and log rolling stats
./upload.sh

# Preview or apply duplicate pruning against output.txt
./test-prune.sh /path/to/list.txt ./output.txt [--apply]
```
