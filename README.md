# Travel Time Matrices Great Britain Pipeline

![Snakemake](https://img.shields.io/badge/Snakemake-≥7.0-brightgreen)
![R](https://img.shields.io/badge/R-%3E%3D4.2-blue)
![Python](https://img.shields.io/badge/python-3.10-blue)
[![License: CC0-1.0](https://img.shields.io/badge/License-CC0_1.0-lightgrey.svg)](http://creativecommons.org/publicdomain/zero/1.0/)
![Reproducible](https://img.shields.io/badge/reproducible-yes-brightgreen)

---

## Table of Contents

- [1. Overview](#1-overview)
- [2. System Requirements](#2-system-requirements)
- [3. Quick Start](#3-quick-start)
  - [1. Environment Setup](#1-environment-setup)
  - [2. Dependency Management](#2-dependency-management)
  - [3. Pipeline Execution](#3-pipeline-execution)
- [4. Pipeline Architecture](#4-pipeline-architecture)
- [5. Execution & Observability](#5-execution--observability)
- [6. Project Structure](#6-project-structure)
- [7. Pipeline Outputs](#7-pipeline-outputs)
- [8. Configuration & Testing](#8-configuration--testing)
  - [Configuration Files](#configuration-files)
  - [Developer Testing](#developer-testing)
- [9. Troubleshooting](#9-troubleshooting)
- [10. Acknowledgements & Reproducibility](#10-acknowledgements--reproducibility)
- [11. License](#11-license)

---

## 1. Overview
This project provides a production-grade, automated pipeline for estimating all-to-all travel time matrices (TTM) for Great Britain. It optimizes and orchestrates the foundational methodology of [ttm_greatbritain](https://github.com/urbanbigdatacentre/ttm_greatbritain) into a modern, reproducible data engineering workflow.

### Key Features
* **Automated Orchestration:** Full Directed Acyclic Graph (DAG) execution via Snakemake.
* **Industry Validation:** Automated GTFS semantic auditing using MobilityData's industry-standard validator (v6.0.0).
* **Scalable Processing:** Lazy-loading of spatial data and optimized OpenStreetMap filtering via Osmosis.
* **Full Observability:** Integrated HTML execution reports, visual DAG generation, and rule-specific logging.
* **Environment Pinning:** Deterministic environments via `renv` (R) and `pipx` (Python).

---

## 2. System Requirements
Estimating GB-wide transit matrices is computationally intensive. Ensure your environment meets these hardware specifications to avoid out-of-memory (OOM) errors.

| Resource | Minimum | Recommended |
| :--- | :--- | :--- |
| **OS** | Ubuntu 22.04+ / Debian | Ubuntu 24.04+ |
| **RAM** | 32 GB | 64 GB+ (Required for full GB transit runs) |
| **CPU** | 4 Cores | 16 Cores+ |
| **Java** | OpenJDK 11 | OpenJDK 21 |
| **Storage** | 50 GB Free | 200 GB+ (SSD preferred for high-speed Parquet I/O) |

---

## 3. Quick Start

### 1. Environment Setup
```bash
# Clone the repository
git clone git@github.com:urbanbigdatacentre/multimodal-ttm-pipeline.git
cd multimodal-ttm-pipeline

# Install System Dependencies
sudo apt update && sudo apt install osmosis unzip graphviz jq openjdk-21-jdk -y

# Setup Python Tools (pipx is recommended for Snakemake isolation)
python3 -m pip install --user pipx
pipx install snakemake pygments
pipx inject snakemake pygments  # Required for HTML reports
```

### 2. Dependency Management
```bash
# Restore R environment (installs r5r, sf, and dependencies)
Rscript -e "renv::restore()"

# Install GTFS Validator
# Download 'gtfs-validator-v6.0.0.jar' from MobilityData GitHub
# Place in: tools/gtfs-validator/
```

### 3. Pipeline Execution
```bash
# Dry-run: Preview the execution plan
snakemake -n

# Full Execution: Using 1 core is recommended for GB-wide runs to manage RAM
snakemake --cores 1 --rerun-incomplete
```

---

## 4. Pipeline Architecture
The workflow manages data dependencies automatically. If a source GTFS or centroid file changes, only the affected downstream matrices are recomputed.

```mermaid
graph TD
    %% Input Nodes
    RawOSM[Raw OSM .pbf] --> OSM[Filtered OSM]
    RawBODS[Raw BODS .zip] --> BODS_GTFS[Converted BODS GTFS]
    RawATOC[Raw ATOC .zip] --> ATOC_GTFS[Converted ATOC GTFS]

    %% Processing
    OSM --> Router[R5 Router Build]
    BODS_GTFS --> Router
    ATOC_GTFS --> Router

    %% TTM Generation
    Router --> TTM_Active[Active TTMs: Walk/Bike]
    Router --> TTM_Transit[Transit TTMs: Multiple TODs]

    %% Validation
    TTM_Active --> Val_A[Validation: Active]
    TTM_Transit --> Val_T[Validation: Transit]

    %% Output
    Val_A --> Summary[Pipeline Summary CSV]
    Val_T --> Summary

    %% Styling
    style RawOSM fill:#f9f9f9,stroke:#333
    style RawBODS fill:#f9f9f9,stroke:#333
    style RawATOC fill:#f9f9f9,stroke:#333
    style Summary fill:#fff4dd,stroke:#d4a017,stroke-width:2px,color:#000
    classDef processing fill:#e1f5fe,stroke:#01579b
    class Router,TTM_Active,TTM_Transit,OSM,BODS_GTFS,ATOC_GTFS processing
```

---

## 5. Execution & Observability

### Standard Commands
| Command | Result |
| :--- | :--- |
| `snakemake --cores 1` | Standard execution (atomic writes ensures data integrity). |
| `snakemake --cores 1 --rerun-incomplete` | Standard execution. Resumes safely if a previous run was interrupted. |
| `snakemake --until convert_atoc_to_gtfs convert_bods_to_gtfs --cores 4` | Intermediate Stop: Runs only Step 0. Use this to manually verify GTFS coverage before committing to heavy TTM runs. |
| `snakemake -p` | Prints the exact shell commands (useful for path debugging). |
| `snakemake --report r.html` | Generates a professional HTML report with stats and code snippets. |
| `snakemake --dag \| dot -Tpng > dag.png` | Generates the visual dependency graph for the current config. |
| `snakemake --unlock` | Removes the directory lock if a run was hard-interrupted. |

---

## 6. Project Structure
This project integrates [Cookiecutter Data Science](https://cookiecutter-data-science.drivendata.org/) and standard R project conventions.

```text
.
├── Snakefile           # Pipeline orchestration logic
├── config/             # YAML configurations (pipeline, bike/walk, transit)
├── R/                  # Core R scripts (01_atoc_to_gtfs.R, etc.)
│   ├── dev/            # Sandbox for individual script testing
│   └── lib/            # Shared validation logic and helper functions
├── data/
│   ├── raw/            # Source centroids, GTFS, and manual inputs
│   ├── interim/        # Temporary routing files (.dat, .osm.pbf)
│   └── processed/      # Final Parquet matrices and summaries
├── logs/               # Rule-specific logs (Osmosis, R, Snakemake)
├── tools/              # Bash utilities and GTFS validator JAR
└── renv.lock           # R dependency lockfile
```

---

## 7. Pipeline Outputs
Successfully completed runs populate the `data/processed/` and `data/interim/` directories with the following primary artifacts:

* **Travel Time Matrices:** Multi-part Parquet files stored in `data/processed/ttm/{mode}/`. These contain all-to-all travel times between the specified centroids.
* **Pipeline Summary:** A `pipeline_summary.csv` file providing high-level metrics, including row counts and spatial coverage percentages for each mode.
* **GTFS Validation Reports:** Found in the `validation/` subdirectories. Includes `report.html` and `report.json` for structural auditing of transit feeds.
* **Router Network:** A compiled `network.dat` file in `data/interim/router/`, representing the integrated R5 road and transit network.
* **Execution Logs:** Detailed timestamps and error captures for every R and Bash process within the `logs/` directory.

---

## 8. Configuration & Testing

### Configuration Files
Edit the YAML files in `config/` to specify local data paths and routing parameters:
* `pipeline.yaml`: Global paths and tool versions.
* `ttm_bike_walk.yaml`: Parameters for active travel (speeds, max duration).
* `ttm_transit.yaml`: Parameters for public transport (departure date/times).

### Developer Testing
To test individual components outside the Snakemake DAG, use the scripts in `R/dev/`:
```bash
# Dry-run transit matrix logic
Rscript R/dev/test_transit_dry.R
```

---

## 9. Troubleshooting

| Issue | Potential Cause | Solution |
| :--- | :--- | :--- |
| **Java Out of Memory** | R5R heap size limit | Increase `-Xmx` memory allocation in `config/*.sh` wrappers. |
| **Directory Locked** | Failed run interruption | Run `snakemake --unlock`. |
| **Missing Validator** | Path mismatch | Verify JAR filename matches `config/pipeline.yaml`. |
| **Empty Matrices** | Service date mismatch | Check GTFS `calendar.txt` for services on the selected date. |

**GTFS Date Verification:**
Use this command to verify that services exist for your target date (e.g., 2024-03-05):
```bash
unzip -p your_gtfs.zip calendar.txt | awk -F, '$9 == 20240305 {print $0}' | wc -l
```

---

## 10. Acknowledgements & Reproducibility
* **Methodology:** Based on the [ttm_greatbritain](https://github.com/urbanbigdatacentre/ttm_greatbritain) methodology by Rafael Verdusco.
* **Standards:** Developed using CLI-first practices (`vim`, `lintr`, `shellcheck`) to ensure environment-agnostic execution.
* **Reproducibility:** Guaranteed via version-pinned `renv` (R), `pipx` (Python), and pinned external JAR binaries.

## 11. License
This project is dedicated to the public domain under the [CC0 1.0 Universal](./LICENSE) license.
