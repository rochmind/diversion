# diversion

Curated DNS blocklists tailored for Australian and home network use cases, compatible with **Pi-hole** and **Asuswrt-Merlin Diversion**.

## Blocklist URLs (Ready for Pi-hole / Diversion)

| List | Raw URL | Description |
| :--- | :--- | :--- |
| **Combined Master List** | `https://githubusercontent.com` | Deduplicated upstream blocklist generated from `urls.txt` (`0.0.0.0 domain` format) |
| **AU & Home Custom List** | `https://githubusercontent.com` | Unique Australian (`*.com.au`) and home-network custom domains not already covered by `output.txt` |

## Repository Structure

* **`blacklist.txt`** — Hand-curated Australian and home-network custom blocklist (`0.0.0.0 domain`).
* **`urls.txt`** — Upstream blocklist sources fetched and merged by `harvest.sh`.
* **`output.txt`** — Normalized, deduplicated master blocklist generated from `blacklist.txt` + `urls.txt`.
* **`harvest.sh`** — Fetches all sources in `urls.txt`, merges `blacklist.txt`, strips comments/localhost/IPv6 duplicates, and outputs sorted unique `0.0.0.0` entries.
* **`upload.sh`** — Runs `harvest.sh` and appends timestamped byte-size and domain-count deltas to `stat.txt` whenever `output.txt` changes.
* **`folders.sh`** — Helper alias (`source folders.sh` → `diversion`) to jump to the repository directory.
* **`stat.txt`** — Historical log of `output.txt` size and domain count changes.

## Usage

```bash
# Harvest upstream feeds + custom blacklist.txt and update stat.txt if changed
./upload.sh

# Or run harvest directly with custom input/output paths
./harvest.sh ./urls.txt ./output.txt
```
