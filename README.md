# Recon Automation Framework

## Overview

This framework automates reconnaissance and narrows large datasets into a small set of high-value targets, primarily focused on:

- IDOR
- Authentication flaws
- Access control issues

It collects assets, filters aggressively, classifies endpoints, runs lightweight scans, and prioritizes targets for manual testing.

---

## Folder Structure

```
recon/
├── config/
│   ├── scope.txt
│   ├── settings.conf
├── data/
│   ├── hosts.txt
│   ├── master_urls.tsv
├── stages/
│   ├── 01_discovery.sh
│   ├── 02_collection.sh
│   ├── 03_filtering.sh
│   ├── 04_bucketize.sh
│   ├── 05_scan.sh
│   ├── 06_prioritize.sh
├── output/
│   ├── web/
│   ├── api/
│   ├── findings/
│   ├── priority.txt
│   ├── manual_review.txt
├── logs/
├── evidence/
└── run.sh
```

---

## How It Works

### 1. Discovery

- Finds subdomains
- Resolves live hosts

Output: `data/hosts.txt`

---

### 2. Collection

- Crawls with katana
- Fetches historical URLs (gau)
- Extracts endpoints from JS
- Assigns unique IDs

Output: `data/master_urls.tsv`

Format:

```
ID    URL    SOURCE    TAGS
```

---

### 3. Filtering (Core Step)

- Removes noise
- Keeps high-signal endpoints:
    - ID parameters
    - Auth endpoints
    - API paths
    - Admin/internal

- Splits into:
    - `output/web/`
    - `output/api/`

---

### 4. Bucketization

Classifies into:

- idor
- auth
- access_control
- xss, sqli, ssrf, lfi, redirect, debug, upload, cors, graphql

Outputs are ID-based lists.

---

### 5. Scanning

- Lightweight scanning per bucket
- Uses heuristics instead of heavy fuzzing

Detects:

- response anomalies
- JSON/data-heavy endpoints
- potential auth inconsistencies

Outputs:

- `output/findings/`
- `output/manual_review.txt`
- `evidence/`

---

### 6. Prioritization

- Scores endpoints
- Outputs top 50–100 targets

Output: `output/priority.txt`

---

## Usage

### 1. Add scope

```
config/scope.txt
```

Example:

```
example.com
example.org
```

---

### 2. Configure settings

```
config/settings.conf
```

### Format

Standard bash variable format:

```
KEY=value
```

### Example

```
# Rate limits
SUBFINDER_RATE=50
HTTPX_RATE=50

# Resolvers
SHUFFLEDNS_RESOLVERS=/path/to/resolvers.txt

# Optional toggles
USE_GAU=true

# Threads
THREADS=50
```

---

### 3. Run pipeline

Full run:

```
./run.sh
```

Interactive mode:

```
./run.sh --interactive
```

Run specific stage:

```
./run.sh --stage 03_filtering.sh
```

---

## Key Concepts

### ID-based tracking

Every URL gets a unique ID stored in `master_urls.tsv`.
All processing uses IDs for traceability.

---

### API vs Web separation

Endpoints are split early into:

- API
- Web

This improves clarity and prioritization.

---

### High-signal filtering

The framework avoids scanning everything and instead:

- reduces noise
- focuses on meaningful endpoints

---

### Logic-first approach

Automation highlights where bugs are likely.
Manual testing finds high-impact issues.

---

## Output Files

- `priority.txt` → top targets
- `manual_review.txt` → logic testing candidates
- `findings/` → scanner outputs
- `evidence/` → request/response snapshots

---

## Improvements

- 01 - add .conf options
- 02 - js file crawling using katana
- 02 - improve gau usage, make it more configurable (add option to skip gau)
- 02 - set a gau blacklist for png, svg, etc.
    - better to do this through gau toml config?
- 02 - improve katana usage to exclude repeated, non-helpful pages
- 02 - verbose output
- add option to continue from a step in a stage in case of failure.
- 01 - alterx is removed because it creates large files.
    - add a flag to optionally enable it,
    - subfinder > shuffledns > alterx > shuffledns
- 01 - subfinder and shuffledns do not run in verbose
- 01 - runs httpx twice. can it not be done once? extract live_hosts from json?
- 03 - filtering.sh - only outputs ids? (check output/{api,web})
- 02 then 03 is a bit inefficient. use the automated recon to search for apis only, and filter during katana stage
